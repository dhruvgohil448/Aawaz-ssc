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

    func prepare() {
        cleanup?.cancel()
        if model == nil, let url = Media.url("whisper-small", "bin") {
            var config = whisper_context_default_params()
            config.use_gpu = false
            model = whisper_init_from_file_with_params(url.path, config)
        }
        scheduleUnload()
    }

    private func scheduleUnload() {
        cleanup = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            if !Task.isCancelled { await self?.unload() }
        }
    }

    func recognize(_ file: URL, language: String, preview: @Sendable (String) -> Void = { _ in }) throws -> SpokenSentence {
        try Task.checkCancellation()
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
        prepare()
        try Task.checkCancellation()
        guard let model else { throw LanguageProblem("The offline speech model could not start.") }
        let threads = Int32(min(4, max(1, ProcessInfo.processInfo.activeProcessorCount - 1)))
        let unclear = LanguageProblem("Couldn’t confirm the language. Speak a full sentence or choose your language and try again.")
        let code: String
        // Compute the spectrogram once for detection, transcription and translation.
        guard withExtendedLifetime(buffer, { whisper_pcm_to_mel(model, samples, count, threads) }) == 0 else {
            throw unclear
        }
        if language == "auto" {
            var scores = [Float](repeating: 0, count: Int(whisper_lang_max_id()) + 1)
            let best = whisper_lang_auto_detect(model, 0, threads, &scores)
            guard best >= 0, let name = whisper_lang_str(best) else { throw unclear }
            code = String(cString: name)
            let confidence = scores.remove(at: Int(best))
            guard Languages.options.contains(where: { $0.0 == code }),
                  confidence >= 0.20, confidence > (scores.max() ?? 0) + 0.05 else { throw unclear }
        } else {
            code = language
        }
        func decode(_ code: String, translating: Bool) throws -> String {
            try Task.checkCancellation()
            var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
            params.n_threads = threads
            params.abort_callback = { _ in Task.isCancelled }
            params.no_context = true
            params.print_progress = false
            params.print_realtime = false
            params.print_timestamps = false
            params.suppress_nst = true
            params.translate = translating
            params.temperature_inc = 0
            let status = code.withCString { lang in
                params.language = lang
                return whisper_full(model, params, nil, 0)
            }
            guard status == 0 else { throw LanguageProblem("Speech recognition failed. Try another language.") }
            var result = ""
            for i in 0..<whisper_full_n_segments(model) {
                guard whisper_full_get_segment_no_speech_prob(model, i) < 0.75 else { throw unclear }
                if let line = whisper_full_get_segment_text(model, i) { result += String(cString: line) }
            }
            result = result.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Languages.acceptsSpeech(result, code: translating ? "en" : code) else { throw unclear }
            return result
        }
        let text = try decode(code, translating: false)
        try Task.checkCancellation()
        preview(text)
        // A failed translation must not discard a valid original transcript.
        let english = Languages.local(text, code: code) ?? (try? decode(code, translating: true))
        try Task.checkCancellation()
        return SpokenSentence(text: text, language: code, english: english, recording: try? Data(contentsOf: file))
    }
}
