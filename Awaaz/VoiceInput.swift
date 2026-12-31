import AVFoundation
import Speech
import Combine

/// The audio tap writes only to its own request. Every callback checks the
/// current utterance before changing UI, including delayed permission answers.
final class VoiceInput: ObservableObject {
    enum State: Equatable { case ready, authorizing, recording, finishing, completed, failed }
    @Published private(set) var state: State = .ready
    @Published private(set) var words = ""
    @Published private(set) var problem = ""
    private(set) var recognized: SpokenSentence?
    private var language = "auto"
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var engine: AVAudioEngine?
    private var tapInstalled = false
    private var token = UUID()
    private var applicationActive = false
    private var authorizedRun: UUID?
    private var interruptions = Set<AnyCancellable>()

    func sceneChanged(active: Bool, background: Bool) {
        applicationActive = active
        if active, let run = authorizedRun {
            beginCapture(run)
        } else if background {
            cancel()
        } else if !active && state == .recording {
            fail("Recording stopped when Awaaz became inactive. Try again or type.")
        }
    }

    // Probe installed local recognizers only. Multiple regions of one language
    // count as a single candidate, with the Indian locale preferred.
    private static func localChoices(for language: String) -> [(String, SFSpeechRecognizer)] {
        let locales = SFSpeechRecognizer.supportedLocales().sorted { $0.identifier < $1.identifier }
        let priorities = ["hi", "mr", "en"]
        let codes = Set(locales.compactMap { $0.language.languageCode?.identifier })
        let ordered = language == "auto" ? priorities + codes.subtracting(priorities).sorted() : [language]
        var choices = [(String, SFSpeechRecognizer)]()
        for code in ordered {
            let matches = locales.filter { $0.language.languageCode?.identifier == code }
            let preferred = matches.filter { $0.region?.identifier == "IN" }
            for locale in preferred + matches.filter({ $0.region?.identifier != "IN" }) {
                guard let local = SFSpeechRecognizer(locale: locale),
                      local.locale.language.languageCode?.identifier == code,
                      local.supportsOnDeviceRecognition, local.isAvailable else { continue }
                choices.append((code, local))
                break
            }
        }
        return choices
    }

    static var availableCodes: [String] { localChoices(for: "auto").map(\.0) }

    static var accessBlocked: Bool {
        let mic = AVCaptureDevice.authorizationStatus(for: .audio)
        let speech = SFSpeechRecognizer.authorizationStatus()
        return mic == .denied || mic == .restricted || speech == .denied || speech == .restricted
    }

    static func requestPermissions(_ completion: @escaping (String?) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { allowed in
            DispatchQueue.main.async {
                guard allowed else {
                    completion("Enable Microphone for Awaaz in Settings to speak. You can still type or use a demo.")
                    return
                }
                SFSpeechRecognizer.requestAuthorization { status in
                    DispatchQueue.main.async {
                        completion(status == .authorized ? nil :
                            "Enable Speech Recognition for Awaaz in Settings to speak. You can still type or use a demo.")
                    }
                }
            }
        }
    }

    func start(language: String) {
        cancel()
        let run = token
        state = .authorizing
        self.language = language
        Self.requestPermissions { [weak self] problem in
            guard let self, self.token == run else { return }
            if let problem { self.fail(problem); return }
            self.authorizedRun = run
            if self.applicationActive { self.beginCapture(run) }
        }
    }

    private func beginCapture(_ run: UUID) {
        guard token == run, applicationActive, state == .authorizing else { return }
        authorizedRun = nil
        choices = Self.localChoices(for: language)
        guard choices.count >= (language == "auto" ? 2 : 1) else {
            fail(language == "auto" ? "Auto needs two on-device speech languages. Choose one language or type." :
                    "No on-device speech for " + Languages.name(language) + ". Choose another language or type.")
            return
        }
        recognizer = choices.first?.1
        #if os(iOS)
        let center = NotificationCenter.default
        let stop: () -> Void = { [weak self] in
            guard let self, self.token == run, self.state == .recording else { return }
            self.fail("Recording interrupted. Check your microphone and try again.")
        }
        center.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main).sink { note in
                if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                    stop()
                }
            }.store(in: &interruptions)
        center.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main).sink { note in
                if note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    stop()
                }
            }.store(in: &interruptions)
        AudioRoute.activate(run, recording: true) { [weak self] ready in
            guard let self, self.token == run else { return }
            guard ready, self.applicationActive else { self.fail("Microphone unavailable. Try again."); return }
            self.startInput(run)
        }
        #else
        startInput(run)
        #endif
    }

    private func startInput(_ run: UUID) {
        if language == "auto" { record(run) } else { listen(run) }
    }

    private var recorder: AVAudioRecorder?
    private var recordingURL: URL?
    private var choices = [(String, SFSpeechRecognizer)]()
    private var candidates = [SpeechCandidate]()
    private var attempt = UUID()

    private func record(_ run: UUID) {
        do {
            let url = LocalAudio.temporaryFile(id: run, extension: "wav")
            recordingURL = url
            let input = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000,
                AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16
            ])
            recorder = input
            guard input.record(forDuration: 55) else { fail("Microphone unavailable."); return }
            state = .recording
            DispatchQueue.main.asyncAfter(deadline: .now() + 55) { [weak self] in
                if self?.token == run { self?.finish() }
            }
        } catch { fail("Microphone unavailable. Try typing.") }
    }

    private func decode(_ index: Int, _ run: UUID) {
        guard token == run, let file = recordingURL else { return }
        guard index < choices.count else {
            guard candidates.count >= 2, let winner = SpeechCandidate.select(candidates) else {
                words = ""
                fail("Couldn’t identify the language reliably. Choose a language and try again.")
                return
            }
            language = winner.code
            words = winner.text
            complete()
            return
        }
        let (code, local) = choices[index]
        guard local.supportsOnDeviceRecognition, local.isAvailable else {
            decode(index + 1, run)
            return
        }
        let id = UUID()
        attempt = id
        let input = SFSpeechURLRecognitionRequest(url: file)
        input.requiresOnDeviceRecognition = true
        input.shouldReportPartialResults = false
        let advance: () -> Void = { [weak self] in
            guard let self, self.attempt == id else { return }
            self.attempt = UUID()
            self.task?.cancel()
            self.decode(index + 1, run)
        }
        task = local.recognitionTask(with: input) { [weak self] result, error in
            guard error != nil || result?.isFinal == true else { return }
            DispatchQueue.main.async {
                guard let self, self.attempt == id else { return }
                if error == nil, result?.isFinal == true, let text = result?.bestTranscription, !text.segments.isEmpty {
                    let score = text.segments.reduce(0.0) { $0 + Double($1.confidence) } / Double(text.segments.count)
                    self.candidates.append(SpeechCandidate(code: code, text: text.formattedString, confidence: score))
                }
                advance()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { advance() }
    }

    private func listen(_ run: UUID) {
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            fail("Local speech recognition is unavailable.")
            return
        }
        do {
            let engine = AVAudioEngine()
            self.engine = engine
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                fail("No active microphone was found.")
                return
            }
            let buffer = SFSpeechAudioBufferRecognitionRequest()
            buffer.requiresOnDeviceRecognition = true
            buffer.shouldReportPartialResults = true
            request = buffer
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { data, _ in
                buffer.append(data)
            }
            tapInstalled = true
            task = recognizer.recognitionTask(with: buffer) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let final = result?.isFinal == true
                DispatchQueue.main.async {
                    guard let self, self.token == run else { return }
                    if let text, !text.isEmpty { self.words = text }
                    if error != nil {
                        self.fail("Transcription stopped. Try again or edit the words by choosing Type instead.")
                    } else if final {
                        self.words = text ?? ""
                        self.complete()
                    }
                }
            }
            engine.prepare()
            try engine.start()
            state = .recording
            DispatchQueue.main.asyncAfter(deadline: .now() + 55) { [weak self] in
                if self?.token == run { self?.finish() }
            }
        } catch {
            fail("The microphone couldn’t start. Please type or use the demo.")
        }
    }

    func finish() {
        guard state == .recording else { return }
        let run = token
        state = .finishing
        recorder?.stop()
        stopAudio()
        if recorder != nil {
            decode(0, run)
            return
        }
        request?.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            if self?.token == run { self?.fail("No final transcript arrived. Try again or choose Type instead.") }
        }
    }

    private func stopAudio() {
        interruptions.removeAll()
        engine?.stop()
        if tapInstalled {
            engine?.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        engine = nil
        #if os(iOS)
        AudioRoute.release(token)
        #endif
    }

    private func complete() {
        if !words.isEmpty && !Languages.acceptsSpeech(words, code: language) {
            words = ""
            fail("Unclear speech. Please try again.")
        } else if words.isEmpty { fail("I couldn’t hear a phrase. Try speaking again or choose a sample.") }
        else {
            let sentence = SpokenSentence(text: words, language: language)
            cancel()
            recognized = sentence
            state = .completed
        }
    }

    private func fail(_ reason: String) {
        let partial = language == "auto" ? "" : words
        cancel()
        words = partial
        problem = reason
        state = .failed
    }

    func cancel() {
        authorizedRun = nil
        attempt = UUID()
        recorder?.stop()
        if let file = recordingURL { try? FileManager.default.removeItem(at: file) }
        recordingURL = nil
        recorder = nil
        choices.removeAll()
        candidates.removeAll()
        stopAudio()
        token = UUID()
        task?.cancel()
        request = nil
        task = nil
        recognizer = nil
        words = ""
        recognized = nil
        problem = ""
        state = .ready
    }
}
