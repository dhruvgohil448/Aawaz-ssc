@preconcurrency import AVFoundation
import Combine
#if os(macOS)
import CoreAudio
#endif

final class LanguageSettings: ObservableObject {
    @Published var selection = "auto"
    @Published var speech = "en"
    @Published var listener = "en"
}

/// Both speech directions share a session. Serialize changes and release only
/// the requesting run so a late cancellation can't silence a newer run.
enum AudioRoute {
    // Keep blocking AVFoundation operations off the cooperative executor.
    // A single queue owns session transitions, player commands and teardown.
    private static let ordering = DispatchQueue(label: "Awaaz.AudioSession.order", qos: .userInitiated)

    static func enqueue(_ operation: @escaping @Sendable () -> Void) {
        ordering.async(execute: operation)
    }

    #if os(iOS)
    private static var owner: UUID?

    static func activate(_ run: UUID, recording: Bool) -> Bool {
        dispatchPrecondition(condition: .notOnQueue(.main))
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(recording ? .record : .playback,
                                    mode: recording ? .measurement : .spokenAudio)
            try session.setActive(true)
            owner = run
            return true
        } catch {
            return false
        }
    }

    static func release(_ run: UUID) {
        dispatchPrecondition(condition: .notOnQueue(.main))
        guard owner == run else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        owner = nil
    }


    #endif
}

/// Render first so the interpreter can use the actual audio clock, including
/// pauses and scrubs. The voice and sign clocks use the same speed factor.
final class ReadAloud: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var status = ""
    @Published private(set) var active = false
    @Published private(set) var preparing = false
    @Published private(set) var interrupted = false
    private var synth: AVSpeechSynthesizer?
    private var writer: AVAudioFile?
    private var rendering = false
    private var player: AVAudioPlayer?
    private var playerDuration = 0.0
    private var playerRate = 1.0
    private var pendingCommands = 0
    private var lastTime = 0.0

    // Never wait for AVAudioPlayer's internal lock during session changes.
    // While the queue owns the player, the UI uses the last clock sample.
    private var playbackTime: Double {
        if pendingCommands == 0, let player { lastTime = player.currentTime }
        return lastTime
    }
    private var token = UUID()
    private var url: URL?
    private var signDuration = 0.0
    private var requestedSpeed = 1.0
    private var audioStart = 0.0
    private var signStart = 0.0
    private var span = 0.0
    private var lastPosition = 0.0
    private var observations = Set<AnyCancellable>()

    func interruptPlayback() {
        guard active else { return }
        stop()
        interrupted = true
        status = "Voice paused. Check your audio output before continuing."
    }

    private func watchOutput(_ run: UUID) {
        // Ignore events queued for a previous utterance.
        let interrupt = { [weak self] in
            guard let self, self.token == run else { return }
            self.interruptPlayback()
        }
        #if os(iOS)
        let center = NotificationCenter.default
        center.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { note in
                if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                    interrupt()
                }
            }.store(in: &observations)
        center.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { note in
                if note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    interrupt()
                }
            }.store(in: &observations)
        center.publisher(for: AVAudioSession.mediaServicesWereResetNotification)
            .receive(on: DispatchQueue.main)
            .sink { _ in interrupt() }.store(in: &observations)
        #elseif os(macOS)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var output = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        func observe(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress) {
            var property = address
            let listener: AudioObjectPropertyListenerBlock = { _, _ in interrupt() }
            if AudioObjectAddPropertyListenerBlock(object, &property, .main, listener) == noErr {
                AnyCancellable {
                    AudioObjectRemovePropertyListenerBlock(object, &property, .main, listener)
                }.store(in: &observations)
            }
        }
        observe(system, output)
        // Some Macs switch between headphones and speakers on the same device.
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout.size(ofValue: device))
        if AudioObjectGetPropertyData(system, &output, 0, nil, &size, &device) == noErr {
            let source = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDataSource,
                                                     mScope: kAudioObjectPropertyScopeOutput,
                                                     mElement: kAudioObjectPropertyElementMain)
            observe(device, source)
        }
        #endif
    }

    static func voice(_ code: String) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { voice in
                voice.identifier.hasPrefix("com.apple.") &&
                !voice.voiceTraits.contains(.isPersonalVoice) && !voice.voiceTraits.contains(.isNoveltyVoice) &&
                Locale(identifier: voice.language).language.languageCode?.identifier == code
            }
            .max { a,b in
                func score(_ v: AVSpeechSynthesisVoice) -> Int {
                    (v.language.hasSuffix("-IN") ? 10 : 0) + v.quality.rawValue
                }
                return score(a) < score(b)
            }.flatMap { AVSpeechSynthesisVoice(identifier: $0.identifier) }
    }

    var progress: Double? {
        guard player != nil, playerDuration > audioStart else { return nil }
        let fraction = (playbackTime - audioStart) / (playerDuration - audioStart)
        // The player may rewind before the completion delegate runs. A seek
        // creates a new player, so positions within one run only go forward.
        lastPosition = max(lastPosition, signStart + span * min(1, max(0, fraction)))
        return lastPosition
    }

    var remaining: Double {
        guard player != nil, playerRate > 0 else { return 0 }
        return max(0, playerDuration - playbackTime) / playerRate
    }

    /// Only re-time the unplayed portion. Seeking into a new rendering at the
    /// old sign percentage can skip or repeat speech when the rate is bounded.
    func changeSpeed(_ speed: Double, at position: Double) {
        guard active, speed.isFinite, speed > 0 else { return }
        requestedSpeed = speed
        guard let current = progress else { return }
        let time = playbackTime
        guard time < playerDuration else { return }
        audioStart = time
        signStart = min(1, max(current, position))
        let timing = PlaybackTiming(audio: playerDuration - time, signs: signDuration * (1 - signStart), speed: speed)
        span = timing.span * (1 - signStart)
        playerRate = timing.rate
        command(.rate(Float(timing.rate)))
    }

    private enum Command { case start(UUID), play, pause, rate(Float) }

    // play() can implicitly activate the session even after setActive(true).
    // Keep initial play, resume, pause, rate changes and stop in FIFO order.
    private func command(_ action: Command, started: (() -> Void)? = nil) {
        guard let player else { return }
        if pendingCommands == 0 { lastTime = player.currentTime }
        pendingCommands += 1
        AudioRoute.enqueue { [weak self] in
            dispatchPrecondition(condition: .notOnQueue(.main))
            let success: Bool
            switch action {
            case .start(let run):
                #if os(iOS)
                let ready = AudioRoute.activate(run, recording: false)
                success = ready && player.play()
                #else
                success = player.play()
                #endif
            case .play: success = player.play()
            case .pause: player.pause(); success = true
            case .rate(let rate): player.rate = rate; success = true
            }
            DispatchQueue.main.async {
                guard let self, self.player === player else { return }
                self.pendingCommands -= 1
                guard success else { self.unavailable(); return }
                started?()
            }
        }
    }

    func pause() { command(.pause) }
    func resume() { command(.play) }

    private func unavailable() {
        stop()
        status = "Voice playback unavailable."
    }

    func speak(_ text: String, code: String, duration: Double = 0, speed: Double = 1, from: Double = 0) {
        stop()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, duration.isFinite, duration >= 0,
              speed.isFinite, speed > 0, (0..<1).contains(from) else { return }
        let run = token
        preparing = true
        active = true
        status = "Preparing voice…"
        requestedSpeed = speed
        // SwiftUI may call speak from a task. Resolve the local voice on a
        // dispatch queue, then return to the main queue for synthesis.
        Self.voices.async { [weak self] in
            let voice = Self.voice(code)
            DispatchQueue.main.async {
                guard let self, self.token == run else { return }
                guard let voice else {
                    self.stop()
                    self.status = "No installed voice for " + Languages.name(code)
                    return
                }
                self.render(text, voice: voice, code: code, duration: duration, from: from, run: run)
            }
        }
    }

    private static let voices = DispatchQueue(label: "Awaaz.localVoices", qos: .userInitiated)

    static func checkVoice(_ code: String, completion: @escaping (Bool) -> Void) {
        voices.async {
            let available = voice(code) != nil
            DispatchQueue.main.async { completion(available) }
        }
    }

    private func render(_ text: String, voice: AVSpeechSynthesisVoice, code: String,
                        duration: Double, from: Double, run: UUID) {
        signDuration = duration
        audioStart = 0
        signStart = 0
        lastPosition = from
        let line = AVSpeechUtterance(string: text)
        line.voice = voice
        line.rate = AVSpeechUtteranceDefaultSpeechRate
        let engine = AVSpeechSynthesizer()
        #if os(iOS)
        // Render buffers only. The queued audio player owns speaker routing.
        engine.usesApplicationAudioSession = false
        #endif
        synth = engine
        let file = LocalAudio.temporaryFile(id: run, extension: "caf")
        url = file
        rendering = true
        watchOutput(run)
        engine.write(line) { [weak self] buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            // The end marker has no audio payload. Do not read its sample data.
            let hasSamples = pcm.frameLength > 1
            DispatchQueue.main.async {
                guard let self, self.token == run, self.rendering else { return }
                do {
                    // Apple voices can terminate the stream with a single silent frame.
                    if hasSamples {
                        if self.writer == nil {
                            self.writer = try AVAudioFile(forWriting: file, settings: pcm.format.settings,
                                                          commonFormat: pcm.format.commonFormat, interleaved: pcm.format.isInterleaved)
                        }
                        try self.writer?.write(from: pcm)
                        return
                    }
                    // Some voices emit more than one end buffer. Only the first may
                    // schedule playback while asynchronous startup is still pending.
                    self.rendering = false
                    self.writer = nil
                    AudioRoute.enqueue { [weak self] in
                        dispatchPrecondition(condition: .notOnQueue(.main))
                        do {
                            let sound = try AVAudioPlayer(contentsOf: file)
                            DispatchQueue.main.async {
                                guard let self, self.token == run else { return }
                                guard sound.duration.isFinite, sound.duration > 0 else { self.unavailable(); return }
                                let timing = PlaybackTiming(audio: sound.duration, signs: duration, speed: self.requestedSpeed)
                                self.span = timing.span
                                guard from < timing.span else { self.stop(); return }
                                #if PLAYBACK_CHECK
                                sound.volume = 0
                                #endif
                                sound.enableRate = true
                                sound.rate = Float(timing.rate)
                                if from > 0 { sound.currentTime = sound.duration * from / timing.span }
                                self.player = sound
                                sound.delegate = self
                                self.playerDuration = sound.duration
                                self.playerRate = timing.rate
                                self.command(.start(run)) { [weak self] in
                                    self?.preparing = false
                                    self?.status = "Speaking · " + Languages.name(code)
                                }
                            }
                        } catch {
                            DispatchQueue.main.async {
                                guard let self, self.token == run else { return }
                                self.unavailable()
                            }
                        }
                    }
                } catch { self.unavailable() }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard self?.token == run, self?.preparing == true else { return }
            self?.stop()
            self?.status = "Voice unavailable."
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.player === player else { return }
            if flag { self.stop() } else { self.unavailable() }
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.player === player else { return }
            self.unavailable()
        }
    }

    func stop() {
        let ending = token
        token = UUID()
        observations.removeAll()
        synth?.stopSpeaking(at: .immediate)
        synth = nil
        rendering = false
        writer = nil
        Self.dispose(player, file: url, run: ending)
        player = nil
        pendingCommands = 0
        url = nil
        interrupted = false
        preparing = false
        active = false
        status = ""
    }

    private static func dispose(_ player: AVAudioPlayer?, file: URL?, run: UUID) {
        AudioRoute.enqueue {
            dispatchPrecondition(condition: .notOnQueue(.main))
            player?.delegate = nil
            player?.stop()
            if let file { try? FileManager.default.removeItem(at: file) }
            #if os(iOS)
            AudioRoute.release(run)
            #endif
        }
    }

    deinit {
        synth?.stopSpeaking(at: .immediate)
        Self.dispose(player, file: url, run: token)
    }
}
