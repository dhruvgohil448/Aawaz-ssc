import AVFoundation
import Combine

final class LanguageSettings: ObservableObject {
    @Published var apiKey = ""
    @Published var useOnline = false
    @Published var selection = "auto"
    var online: OnlineLanguages? {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return useOnline && !key.isEmpty ? OnlineLanguages(key: key) : nil
    }
}

final class ReadAloud: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    @Published private(set) var status = ""
    @Published private(set) var active = false
    private let synth = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?
    private var player: AVAudioPlayer?
    private var job: Task<Void,Never>?

    override init() {
        super.init()
        synth.delegate = self
    }

    static func voice(_ code: String) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.split(separator:"-").first.map(String.init) == code }
            .max { a,b in
                func score(_ v: AVSpeechSynthesisVoice) -> Int {
                    (v.language.hasSuffix("-IN") ? 10 : 0) + v.quality.rawValue
                }
                return score(a) < score(b)
            }
    }

    func speak(_ text: String, code: String, online: OnlineLanguages?, slow: Bool = false) {
        stop()
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
        } catch { status = "Audio couldn’t start."; return }
        #endif
        active = true
        status = "Speaking · " + Languages.name(code)
        if let voice = Self.voice(code) {
            let line = AVSpeechUtterance(string: text)
            line.voice = voice
            line.rate = AVSpeechUtteranceDefaultSpeechRate * (slow ? 0.74 : 0.91)
            line.volume = 1
            current = line
            synth.speak(line)
        } else if let online, OnlineLanguages.voices.contains(code) {
            status = "Preparing online voice…"
            job = Task { @MainActor [weak self] in
                do {
                    let bytes = try await online.audio(text, code: code)
                    guard let self, !Task.isCancelled else { return }
                    let sound = try AVAudioPlayer(data: bytes)
                    sound.enableRate = true
                    sound.rate = slow ? 0.82 : 1
                    self.player = sound
                    sound.delegate = self
                    guard sound.play() else { throw LanguageProblem("Audio unavailable.") }
                    self.status = "Speaking · " + Languages.name(code)
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.stop()
                    self?.status = error.localizedDescription
                }
            }
        } else {
            stop()
            status = "No matching voice for " + Languages.name(code) + " on this device."
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            if self?.current === utterance { self?.stop() }
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if self.player === player { stop() }
    }

    func stop() {
        job?.cancel()
        job = nil
        player?.stop()
        player = nil
        current = nil
        synth.stopSpeaking(at: .immediate)
        #if os(iOS)
        if active { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        #endif
        active = false
        status = ""
    }
}
