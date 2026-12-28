import AVFoundation
import whisper

struct LanguageProblem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

// A single model shared by successive turns. The actor also serializes access
// to whisper.cpp's mutable inference state, away from the main thread.
actor LocalSpeech {
    static let shared = LocalSpeech()
    private var model: OpaquePointer?
    private var cleanup: Task<Void, Never>?

    private func unload() {
        if let model { whisper_free(model) }
        model = nil
    }

    static func supports(_ language: String) -> Bool {
        language == "auto" || whisper_lang_id(language) >= 0
    }

    func recognize(_ file: URL, language: String) throws -> SpokenSentence {
        try Task.checkCancellation()
        cleanup?.cancel()
        defer {
            cleanup = Task { [weak self] in
                do { try await Task.sleep(for:.seconds(60)) } catch { return }
                if !Task.isCancelled { await self?.unload() }
            }
        }
        let audio = try AVAudioFile(forReading: file)
        guard audio.length > 4800, audio.processingFormat.sampleRate == 16000,
              let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat,
                                            frameCapacity: AVAudioFrameCount(audio.length))
        else { throw LanguageProblem("Please speak a little longer.") }
        try audio.read(into: buffer)
        guard let samples = buffer.floatChannelData?[0] else { throw LanguageProblem("No audio found.") }
        let count = Int32(buffer.frameLength)
        let signal = UnsafeBufferPointer(start: samples, count: Int(count))
        let energy = signal.reduce(Float(0)) { $0 + $1 * $1 } / Float(count)
        guard energy > 0.000001 else { throw LanguageProblem("Too quiet. Move closer to the microphone.") }
        if model == nil, let url = Media.url("whisper-small", "bin") {
            var config = whisper_context_default_params()
            config.use_gpu = false
            model = whisper_init_from_file_with_params(url.path, config)
        }
        guard let model else { throw LanguageProblem("The offline speech model could not start.") }
        func decode(_ code: String, translating: Bool) throws -> String {
            try Task.checkCancellation()
            var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
            params.n_threads = Int32(min(4, max(1, ProcessInfo.processInfo.activeProcessorCount - 1)))
            params.no_context = true
            params.print_progress = false
            params.print_realtime = false
            params.print_timestamps = false
            params.suppress_nst = true
            params.translate = translating
            params.temperature_inc = 0
            let status = code.withCString { lang in
                params.language = lang
                return withExtendedLifetime(buffer) { whisper_full(model, params, samples, count) }
            }
            guard status == 0 else { throw LanguageProblem("Speech recognition failed. Try another language.") }
            var result = ""
            for i in 0..<whisper_full_n_segments(model) {
                if let line = whisper_full_get_segment_text(model, i) { result += String(cString: line) }
            }
            result = result.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !result.isEmpty else { throw LanguageProblem("No clear speech. Please try again.") }
            return result
        }
        let text = try decode(language, translating: false)
        guard let detected = whisper_lang_str(whisper_full_lang_id(model)) else {
            throw LanguageProblem("Select your language and try again.")
        }
        let code = language == "auto" ? String(cString: detected) : language
        guard Languages.options.contains(where: { $0.0 == code }) else {
            throw LanguageProblem("Couldn’t identify an Indian language or English. Choose a language and try again.")
        }
        let english = try Languages.local(text, code: code) ?? decode(code, translating: true)
        return SpokenSentence(text: text, language: code, english: english)
    }
}
