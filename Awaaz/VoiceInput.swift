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
    private var recorder: AVAudioRecorder?
    private var language = "auto"
    private var online: OnlineLanguages?
    private var decoding: Task<Void, Never>?
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var engine: AVAudioEngine?
    private var tapInstalled = false
    private var sessionActive = false
    private var token = UUID()

    func start(language: String, online: OnlineLanguages?) {
        cancel()
        words = ""
        problem = ""
        let run = token
        state = .authorizing
        self.language = language
        self.online = online
        recognized = nil
        if language != "en" || online != nil {
            guard online != nil || LocalSpeech.supports(language) else {
                fail("Offline speech is unavailable for this language. Try typing or enable online speech in About.")
                return
            }
            requestMicrophone(run)
            return
        }
        let candidates = ["en-IN", "en-US", "en-GB"].compactMap {
            SFSpeechRecognizer(locale: Locale(identifier: $0))
        }
        guard let local = candidates.first(where: { $0.supportsOnDeviceRecognition && $0.isAvailable }) else {
            requestMicrophone(run)
            return
        }
        recognizer = local
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self, self.token == run else { return }
                guard status == .authorized else {
                    self.fail("Speech access is off. You can still use the demo or type.")
                    return
                }
                self.requestMicrophone(run)
            }
        }
    }

    private func requestMicrophone(_ run: UUID) {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] allowed in
            DispatchQueue.main.async {
                guard let self, self.token == run else { return }
                guard allowed else { self.fail("Microphone access is off. You can still type."); return }
                if self.recognizer != nil { self.listen(run) } else { self.record(run) }
            }
        }
    }

    private func record(_ run: UUID) {
        do {
            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            sessionActive = true
            #endif
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Awaaz-\(run).wav")
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000,
                AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false
            ])
            self.recorder = recorder
            let limit: Double = online == nil ? 55 : 29
            guard recorder.record(forDuration: limit) else { fail("Couldn’t record. Check your microphone."); return }
            if online == nil { Task { await LocalSpeech.shared.prepare() } }
            state = .recording
            DispatchQueue.main.asyncAfter(deadline: .now() + limit) { [weak self] in
                if self?.token == run { self?.finish() }
            }
        } catch { fail("Microphone unavailable. Please try typing.") }
    }

    private func decode(_ recorder: AVAudioRecorder, run: UUID) {
        recorder.stop()
        self.recorder = nil
        stopAudio()
        let url = recorder.url
        decoding = Task { @MainActor [weak self, online, language] in
            defer { try? FileManager.default.removeItem(at: url) }
            do {
                try Task.checkCancellation()
                let sentence: SpokenSentence
                if let online {
                    sentence = try await online.transcribe(url, code: language)
                    guard Languages.acceptsSpeech(sentence.text, code: sentence.language) else {
                        throw LanguageProblem("Unclear speech. Choose a language or try again.")
                    }
                } else {
                    sentence = try await LocalSpeech.shared.recognize(url, language: language) { [weak self] text in
                        Task { @MainActor [weak self] in
                            guard let self, self.token == run else { return }
                            self.words = text
                        }
                    }
                }
                guard let self, self.token == run else { return }
                self.recognized = sentence
                self.words = sentence.text
                self.complete()
            } catch {
                guard let self, self.token == run else { return }
                self.fail(error.localizedDescription)
            }
        }
    }

    private func listen(_ run: UUID) {
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            fail("Local speech recognition is unavailable.")
            return
        }
        do {
            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            sessionActive = true
            #endif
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
                let complete = result?.isFinal == true || error != nil
                DispatchQueue.main.async {
                    guard let self, self.token == run else { return }
                    if let text, !text.isEmpty { self.words = text }
                    if complete { self.complete() }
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
        if let recorder { decode(recorder, run: run); return }
        stopAudio()
        request?.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
            if self?.token == run { self?.complete() }
        }
    }

    private func stopAudio() {
        engine?.stop()
        if tapInstalled {
            engine?.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        engine = nil
        #if os(iOS)
        if sessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sessionActive = false
        }
        #endif
    }

    private func complete() {
        if recognized == nil && !words.isEmpty && !Languages.acceptsSpeech(words, code: "en") {
            words = ""
            fail("Unclear speech. Please try again.")
        } else if words.isEmpty { fail("I couldn’t hear a phrase. Try speaking again or choose a sample.") }
        else {
            cancel()
            state = .completed
        }
    }

    private func fail(_ reason: String) {
        cancel()
        problem = reason
        state = .failed
    }

    func cancel() {
        token = UUID()
        decoding?.cancel()
        decoding = nil
        if let recorder {
            recorder.stop()
            recorder.deleteRecording()
            self.recorder = nil
        }
        online = nil
        stopAudio()
        task?.cancel()
        request = nil
        task = nil
        recognizer = nil
        state = .ready
    }
}
