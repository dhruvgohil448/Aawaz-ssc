import SwiftUI

struct InputView: View {
    enum Mode: Equatable { case about, type, speech, demo }
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var settings: LanguageSettings
    @State private var pending: TranslationRequest?
    @State private var problem = ""
    @StateObject private var voice = VoiceInput()
    @State private var mode: Mode
    @State private var draft: String
    @State private var example = ""
    let submit: (Phrase, String, String, String, Data?) -> Void
    let restart: () -> Void

    init(initial: Mode, sentence: String,
         submit: @escaping (Phrase, String, String, String, Data?) -> Void, restart: @escaping () -> Void) {
        _mode = State(initialValue: initial == .speech && Media.isSimulator ? .demo : initial)
        _draft = State(initialValue: sentence)
        self.submit = submit
        self.restart = restart
    }

    private var heading: String {
        switch mode {
        case .about: return "About Awaaz"
        case .type: return "Type a sentence"
        case .speech: return voice.state == .recording ? "Listening" : "Speak a sentence"
        case .demo: return "Voice demo"
        }
    }

    var body: some View {
        Panel(title: heading) {
            if let pending {
                TranslationProgress(request: pending) { result in
                    guard self.pending?.id == pending.id else { return }
                    self.pending = nil
                    do {
                        let english = try result.get()
                        present(pending.text, english, pending.code, pending.origin)
                    } catch { problem = error.localizedDescription }
                }.id(pending.id)
                Button("Cancel") { self.pending = nil }.buttonStyle(ActionStyle(filled:false))
            } else {
                if !problem.isEmpty { Text(problem).foregroundStyle(Palette.violet) }
                switch mode {
                case .about: about
                case .type: editor
                case .speech: speech
                case .demo:
                    waveform
                    Text(example.isEmpty ? "…" : example).font(.title.bold())
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                    Text("Sample speech · Microphone off").foregroundStyle(Palette.subtle)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .task(id: mode) {
            if mode == .demo {
                let sample = Phrase.all[0]
                if reduced { example = sample.text }
                else {
                    for word in sample.text.split(separator: " ") {
                        do { try await Task.sleep(nanoseconds: 330_000_000) } catch { return }
                        example += (example.isEmpty ? "" : " ") + String(word)
                    }
                }
                do { try await Task.sleep(nanoseconds: 840_000_000) } catch { return }
                if !Task.isCancelled { submit(sample, sample.text, "Voice demo", "en", nil) }
            }
        }
        .onChange(of: voice.state) { _, state in
            guard state == .completed, mode == .speech else { return }
            let sentence = voice.recognized ?? SpokenSentence(text: voice.words, language: "en", english: voice.words)
            draft = sentence.text
            mode = .type
            translate(sentence.text, code: sentence.language, english: sentence.english, origin:"Detected speech")
        }
        .onChange(of: phase) { _, value in
            if value == .background { voice.cancel() }
        }
        .onDisappear { pending = nil; voice.cancel() }
        .onChange(of: settings.selection) { _,_ in problem = "" }
        .onChange(of: draft) { _,_ in problem = "" }
    }

    private var about: some View {
        Group {
            Text("Choose a language or use automatic detection. The character animates signs from an ISL dictionary and fingerspells unfamiliar words and numbers.")
            Text("Hand shapes, movement and word order can be inaccurate. This demo hasn’t been verified by Deaf ISL users. The camera lets you review your own clip and choose its meaning.")
                .foregroundStyle(Palette.subtle)
            LanguageSettingsView()
            DisclosureGroup("Sign sources and usage") {
                if let url = Media.url("Credits", "txt"),
                   let credits = try? String(contentsOf: url, encoding: .utf8) {
                    Text(credits).font(.footnote).foregroundStyle(Palette.subtle).textSelection(.enabled)
                }
            }
            Text("Play a sample").font(.headline)
            ChoiceGrid(choices: Phrase.all.map(\.text)) { value in
                if let phrase = Phrase.translate(value) { submit(phrase, value, "English", "en", nil) }
            }
            Button("Try voice demo") { mode = .demo }.buttonStyle(ActionStyle(filled: false))
            Button("View introduction", action: restart).buttonStyle(ActionStyle(filled: false))
        }
    }

    private func present(_ original: String, _ english: String, _ code: String, _ origin: String) {
        guard let phrase = Phrase.translate(english) else { problem = "Enter words to sign."; return }
        submit(phrase, original, origin, code, origin == "Detected speech" ? voice.recognized?.recording : nil)
    }

    private func translate(_ text: String, code: String, english: String? = nil, origin: String) {
        problem = ""
        if let meaning = english ?? Languages.local(text, code:code) {
            present(text, meaning, code, origin)
        } else {
            pending = TranslationRequest(text:text, code:code, origin:origin, online:settings.online)
        }
    }

    private var editor: some View {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = settings.selection == "auto" ? Languages.detect(trimmed) : settings.selection
        let examples = Languages.examples(code)
        return Group {
            LanguagePicker()
            MessageField(prompt: "Type a sentence", text: $draft, limit: nil)
            if !trimmed.isEmpty {
                Text((settings.selection == "auto" ? "Detected · " : "") + Languages.name(code))
                    .font(.subheadline).foregroundStyle(Palette.subtle)
            }
            Button("Show signs") {
                translate(trimmed, code:code, origin:"Typed text")
            }.buttonStyle(ActionStyle()).disabled(trimmed.isEmpty)
            if !examples.isEmpty {
                Text("Try a sentence").font(.headline)
                ChoiceGrid(choices: examples) { draft = $0 }
            }
        }
    }

    @ViewBuilder private var speech: some View {
        if voice.state == .failed || voice.state == .ready {
            LanguagePicker()
            Text(voice.problem.isEmpty ? "Speak clearly, then tap Done. Select a language if automatic detection is incorrect." : voice.problem)
            Button("Start listening") {
                voice.start(language: settings.selection, online: settings.online)
            }.buttonStyle(ActionStyle())
        } else {
            waveform
            Text(voice.words.isEmpty ? Languages.name(settings.selection) : voice.words)
                .font(.title2.bold()).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            Text(settings.online == nil ? "On device · Up to 55 seconds" : "Sarvam online · Up to 29 seconds")
                .foregroundStyle(Palette.subtle)
            Button(voice.state == .finishing ? "Processing…" : "Done") { voice.finish() }
                .buttonStyle(ActionStyle()).disabled(voice.state != .recording)
        }
        Pair {
            Button("Voice demo") { voice.cancel(); mode = .demo }.buttonStyle(ActionStyle(filled: false))
        } second: {
            Button("Type instead") {
                if !voice.words.isEmpty { draft = voice.words }
                voice.cancel()
                mode = .type
            }.buttonStyle(ActionStyle(filled: false))
        }
    }

    private var waveform: some View {
        Image(systemName: "waveform").resizable().scaledToFit().frame(height: 70)
            .foregroundStyle(Palette.violet)
            .symbolEffect(.pulse, options: .repeating, isActive: !reduced)
            .frame(maxWidth: .infinity).padding(.vertical, 22).accessibilityHidden(true)
    }
}

struct MessageField: View {
    let prompt: String
    @Binding var text: String
    let limit: Int?

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            TextField(prompt, text: $text, axis: .vertical)
                .textFieldStyle(.plain).font(.title3.weight(.medium))
                .lineLimit(2...5).accessibilityLabel(prompt)
                .padding(14).background(.white, in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(Palette.violet.opacity(0.3)))
                .onChange(of: text) { _, value in
                    if let limit, value.count > limit { text = String(value.prefix(limit)) }
                }
            HStack {
                Button("Clear") { text = "" }.foregroundStyle(Palette.violet).frame(minHeight: 34)
                Spacer()
                if let limit { Text("\(text.count)/\(limit)").font(.caption).foregroundStyle(Palette.subtle) }
            }
        }
    }
}
