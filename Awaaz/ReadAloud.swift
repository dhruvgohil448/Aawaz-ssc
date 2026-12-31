import AVFoundation
import Combine
#if os(macOS)
import CoreAudio
#endif

final class LanguageSettings: ObservableObject {
    @Published var selection = "auto"
    @Published var speech = "en"
    @Published var listener = "en"
}

#if os(iOS)
/// Both speech directions share a session. Serialize changes and release only
/// the requesting run so a late cancellation can't silence a newer run.
enum AudioRoute {
    private static let queue = DispatchQueue(label: "Awaaz.AudioSession", qos: .userInitiated)
    private static var owner: UUID?

    static func activate(_ run: UUID, recording: Bool, completion: @escaping (Bool) -> Void) {
        queue.async {
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(recording ? .record : .playback,
                                        mode: recording ? .measurement : .spokenAudio)
                try session.setActive(true)
                owner = run
                DispatchQueue.main.async { completion(true) }
            } catch {
                DispatchQueue.main.async { completion(false) }
            }
        }
    }

    static func release(_ run: UUID) {
        queue.async {
            guard owner == run else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            owner = nil
        }
    }
}
#endif

/// Render first so the interpreter can use the actual audio clock, including
/// pauses and scrubs. A bounded rate keeps short speech intelligible during
/// long fingerspelling passages. Remaining signs run silently.
final class ReadAloud: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var status = ""
    @Published private(set) var active = false
    @Published private(set) var preparing = false
    @Published private(set) var interrupted = false
    private var synth: AVSpeechSynthesizer?
    private var writer: AVAudioFile?
    private var player: AVAudioPlayer?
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
        guard let player, player.duration > audioStart else { return nil }
        let fraction = (player.currentTime - audioStart) / (player.duration - audioStart)
        // The player may rewind before the completion delegate runs. A seek
        // creates a new player, so positions within one run only go forward.
        lastPosition = max(lastPosition, signStart + span * min(1, max(0, fraction)))
        return lastPosition
    }

    var remaining: Double {
        guard let player, player.rate > 0 else { return 0 }
        return max(0, player.duration - player.currentTime) / Double(player.rate)
    }

    /// Only re-time the unplayed portion. Seeking into a new rendering at the
    /// old sign percentage can skip or repeat speech when the rate is bounded.
    func changeSpeed(_ speed: Double, at position: Double) {
        guard active, speed.isFinite, speed > 0 else { return }
        requestedSpeed = speed
        guard let player, let current = progress else { return }
        let time = player.currentTime
        guard time < player.duration else { return }
        audioStart = time
        signStart = min(1, max(current, position))
        let timing = PlaybackTiming(audio: player.duration - time, signs: signDuration * (1 - signStart), speed: speed)
        span = timing.span * (1 - signStart)
        player.rate = Float(timing.rate)
    }

    func pause() { player?.pause() }
    func resume() {
        if let player, !player.play() { unavailable() }
    }

    private func unavailable() {
        stop()
        status = "Voice playback unavailable."
    }

    func speak(_ text: String, code: String, duration: Double = 0, speed: Double = 1, from: Double = 0) {
        stop()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, duration.isFinite, duration >= 0,
              speed.isFinite, speed > 0, (0..<1).contains(from) else { return }
        guard let voice = Self.voice(code) else { status = "No installed voice for " + Languages.name(code); return }
        signDuration = duration
        requestedSpeed = speed
        audioStart = 0
        signStart = 0
        lastPosition = from
        let run = token
        let line = AVSpeechUtterance(string: text)
        line.voice = voice
        line.rate = duration > 0 ? 0.42 : 0.47
        let engine = AVSpeechSynthesizer()
        synth = engine
        let file = LocalAudio.temporaryFile(id: run, extension: "caf")
        url = file
        preparing = true
        active = true
        status = "Preparing voice…"
        watchOutput(run)
        engine.write(line) { [weak self] buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            DispatchQueue.main.async {
                guard let self, self.token == run, self.preparing else { return }
                do {
                    if pcm.frameLength > 0 {
                        if self.writer == nil {
                            self.writer = try AVAudioFile(forWriting: file, settings: pcm.format.settings,
                                                          commonFormat: pcm.format.commonFormat, interleaved: pcm.format.isInterleaved)
                        }
                        try self.writer?.write(from: pcm)
                        return
                    }
                    self.writer = nil
                    let sound = try AVAudioPlayer(contentsOf: file)
                    guard sound.duration.isFinite, sound.duration > 0 else { self.unavailable(); return }
                    let timing = PlaybackTiming(audio: sound.duration, signs: duration, speed: self.requestedSpeed)
                    self.span = timing.span
                    guard from < timing.span else { self.stop(); return }
                    #if PLAYBACK_CHECK
                    sound.volume = 0
                    #endif
                    sound.enableRate = true
                    sound.rate = Float(timing.rate)
                    sound.currentTime = sound.duration * from / timing.span
                    let play: (Bool) -> Void = { [weak self] ready in
                        guard let self, self.token == run else { return }
                        guard ready else { self.unavailable(); return }
                        self.player = sound
                        sound.delegate = self
                        guard sound.play() else { self.unavailable(); return }
                        self.preparing = false
                        self.status = "Speaking · " + Languages.name(code)
                    }
                    #if os(iOS)
                    AudioRoute.activate(run, recording: false, completion: play)
                    #else
                    play(true)
                    #endif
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
        guard self.player === player else { return }
        if flag { stop() } else { unavailable() }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        if self.player === player { unavailable() }
    }

    func stop() {
        let ending = token
        token = UUID()
        observations.removeAll()
        synth?.stopSpeaking(at: .immediate)
        synth = nil
        writer = nil
        player?.delegate = nil
        player?.stop()
        player = nil
        #if os(iOS)
        AudioRoute.release(ending)
        #endif
        if let url { try? FileManager.default.removeItem(at: url) }
        url = nil
        interrupted = false
        preparing = false
        active = false
        status = ""
    }

    deinit {
        #if os(iOS)
        AudioRoute.release(token)
        #endif
        if let url { try? FileManager.default.removeItem(at: url) }
    }
}
