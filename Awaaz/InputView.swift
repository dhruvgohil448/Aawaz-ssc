import SwiftUI

struct InputView: View {
    enum Mode: Equatable { case about, type, speech, demo }
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var settings: LanguageSettings
    @FocusState private var editing: Bool
    @State private var typedLanguage: String
    @State private var accessBlocked = false
    @State private var discovering = false
    @State private var discoveryID = UUID()
    @State private var localCodes = [String]()
    @State private var pending: TranslationRequest?
    @State private var problem = ""
    @StateObject private var voice = VoiceInput()
    @State private var mode: Mode
    @State private var draft: String
    @State private var example = ""
    @State private var recordingStart = Date()
    let sign: () -> Void
    let submit: (Phrase, String, String, String) -> Void
    let restart: () -> Void

    init(initial: Mode, sentence: String, language: String,
         sign: @escaping () -> Void, submit: @escaping (Phrase, String, String, String) -> Void, restart: @escaping () -> Void) {
        _mode = State(initialValue: initial)
        _draft = State(initialValue: sentence)
        _typedLanguage = State(initialValue: language)
        self.sign = sign
        self.submit = submit
        self.restart = restart
    }

    private var heading: String {
        if pending != nil { return "Translating" }
        if mode == .speech && voice.state == .finishing { return "Processing speech" }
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
                    } catch {
                        problem = (error as? LanguageProblem)?.errorDescription ??
                            "Apple Translation couldn’t translate this on device. Try a phrasebook example."
                    }
                }.id(pending.id)
                Button("Cancel") { self.pending = nil }.buttonStyle(ActionStyle(filled: false))
            } else {
                if !problem.isEmpty {
                    Label(problem, systemImage: "exclamationmark.circle")
                        .font(.subheadline).foregroundStyle(Palette.teal)
                        .fixedSize(horizontal: false, vertical: true)
                }
                switch mode {
                case .about: about
                case .type: editor
                case .speech: speech
                case .demo:
                    waveform
                    Text(example.isEmpty ? "…" : example).font(.title.bold())
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                        .contentTransition(.opacity)
                    Text("Sample speech · Microphone off").foregroundStyle(Palette.subtle)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .animation(reduced ? nil : .smooth(duration: 0.22), value: mode)
        .task(id: mode) {
            guard mode == .demo, let sample = Phrase.all.first else { return }
            if reduced { example = sample.text }
            else {
                for word in sample.text.split(separator: " ") {
                    do { try await Task.sleep(for: .milliseconds(330)) } catch { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        example += (example.isEmpty ? "" : " ") + String(word)
                    }
                }
            }
            do { try await Task.sleep(for: .milliseconds(840)) } catch { return }
            if !Task.isCancelled && phase == .active { submit(sample, sample.text, "Voice demo", "en") }
        }
        .sensoryFeedback(.start, trigger: voice.state == .recording) { _, started in started }
        .onChange(of: voice.state) { _, state in
            guard mode == .speech else { return }
            if state == .recording { recordingStart = Date() }
            if state == .failed {
                accessBlocked = VoiceInput.accessBlocked
                problem = voice.problem
                refreshSpeech()
            }
            guard state == .completed, let sentence = voice.recognized else { return }
            draft = sentence.text
            typedLanguage = sentence.language
            mode = .type
            translate(sentence.text, code: sentence.language, origin: "Detected speech")
        }
        .onChange(of: phase, initial: true) { _, value in
            voice.sceneChanged(active: value == .active, background: value == .background)
            if value == .background { pending = nil }
            if value != .active && mode == .demo {
                example = ""
                mode = .speech
            }
            if value == .active && mode == .speech && !Media.isSimulator && voice.state == .ready {
                accessBlocked = VoiceInput.accessBlocked
                if accessBlocked { return }
                refreshSpeech()
            }
        }
        .onDisappear { discoveryID = UUID(); pending = nil; voice.cancel() }
        .onChange(of: typedLanguage) { _,_ in problem = "" }
        .onChange(of: settings.speech) { _,_ in
            if voice.state == .failed { voice.cancel() }
            problem = ""
        }
        .onChange(of: draft) { _,_ in problem = "" }
    }

    @ViewBuilder private var about: some View {
        Text("Mira signs spoken and typed messages using Indian Sign Language dictionary recordings. She fingerspells unfamiliar English words and names.")
        VStack(alignment: .leading, spacing: 12) {
            LanguageSettingsView()
            PrivacyNotice()
            Divider()
            Label("Check important messages", systemImage: "person.2.fill").font(.headline)
            Text("Hand shapes, movement and word order can be inaccurate. Camera matching is experimental. Deaf ISL signers haven’t validated these results.")
                .font(.subheadline).foregroundStyle(Palette.subtle)
        }
        Divider()
        DisclosureGroup("Sign sources and usage") {
            if let url = Media.url("Credits", "txt"),
               let credits = try? String(contentsOf: url, encoding: .utf8) {
                Text(credits).font(.footnote).foregroundStyle(Palette.subtle).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
        }.frame(minHeight: 44)
        Text("Play a sample").font(.headline).accessibilityAddTraits(.isHeader)
        PhraseList(choices: Phrase.all.map(\.text)) { value in
            if let phrase = Phrase.translate(value) { submit(phrase, value, "English", "en") }
        }
        Pair {
            Button("Try voice demo") { mode = .demo }.buttonStyle(ActionStyle(filled: false))
        } second: {
            Button("View introduction", action: restart).buttonStyle(ActionStyle(filled: false))
        }
    }

    private func present(_ original: String, _ english: String, _ code: String, _ origin: String) {
        guard let phrase = Phrase.translate(english) else { problem = "Enter words to sign."; return }
        submit(phrase, original, origin, code)
    }

    private func translate(_ text: String, code: String, origin: String) {
        problem = ""
        guard code != "und" else {
            problem = "Choose the language of your message."
            return
        }
        if let meaning = Languages.local(text, code: code) {
            present(text, meaning, code, origin)
        } else {
            pending = TranslationRequest(text: text, code: code, origin: origin)
        }
    }

    @ViewBuilder private var editor: some View {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = typedLanguage == "auto" ? Languages.detect(trimmed) : typedLanguage
        let examples = Languages.examples(trimmed.isEmpty && typedLanguage == "auto" ? "en" : code)
        LanguagePicker(selection: $typedLanguage)
        MessageField(prompt: "Type a sentence", text: $draft, limit: nil, focused: $editing)
        if !trimmed.isEmpty && typedLanguage == "auto" {
            Label(code == "und" ? "Choose a language" : "Detected · " + Languages.name(code), systemImage: "globe")
                .font(.subheadline).foregroundStyle(Palette.subtle)
        }
        Button {
            editing = false
            settings.selection = typedLanguage
            translate(trimmed, code: code, origin: "Typed text")
        } label: { Label("Show signs", systemImage: "hand.raised.fill") }
            .buttonStyle(ActionStyle()).disabled(trimmed.isEmpty)
            .keyboardShortcut(.return, modifiers: .command)
            .accessibilityIdentifier("message.submit")
        if !examples.isEmpty {
            Text("Try a sentence").font(.headline).accessibilityAddTraits(.isHeader)
            PhraseList(choices: examples) { draft = $0 }
        } else if code != "und" {
            Label("This language needs an installed English translation.", systemImage: "character.bubble")
                .font(.subheadline).foregroundStyle(Palette.subtle)
        }
    }

    @ViewBuilder private var speech: some View {
        if voice.state == .failed || voice.state == .ready {
            if accessBlocked {
                Label("Allow Microphone and Speech Recognition for Awaaz in Privacy & Security to start listening.", systemImage: "mic.slash")
                    .fixedSize(horizontal: false, vertical: true)
                #if os(iOS)
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open Settings", destination: url).buttonStyle(ActionStyle())
                }
                #endif
            } else {
                LanguagePicker(selection: $settings.speech, speech: true, localCodes: localCodes)
                speechAvailability
            }
        } else {
            if voice.state == .recording {
                recording
                Button { voice.finish() } label: {
                    Label("Done", systemImage: "stop.fill")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(Palette.solid, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(PressureStyle())
                .keyboardShortcut(.return, modifiers: .command)
            } else {
                let status = voice.state == .authorizing ? "Waiting for permission…" :
                    voice.state == .starting ? "Starting microphone…" : "Recognizing speech on this device…"
                ProgressView(status)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity).padding(.vertical, 24)
            }
            Button { voice.cancel() } label: {
                Text("Cancel recording").font(.headline).foregroundStyle(Palette.teal)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
        }
        if voice.state == .ready || voice.state == .failed {
            alternatives
        } else {
            DisclosureGroup("Other options") { alternatives }
                .font(.headline).frame(minHeight: 44)
        }
    }

    @ViewBuilder private var alternatives: some View {
        Button {
            voice.cancel()
            sign()
        } label: {
            Label("Sign to voice · Camera or demo", systemImage: "hand.raised.fill")
        }.buttonStyle(ActionStyle(filled: false)).accessibilityIdentifier("speech.sign")
        Pair {
            Button("Voice demo") { problem = ""; voice.cancel(); mode = .demo }
                .buttonStyle(ActionStyle(filled: false))
        } second: {
            Button("Type instead") {
                if settings.speech != "auto" && !voice.words.isEmpty {
                    draft = voice.words
                    typedLanguage = settings.speech
                }
                problem = ""
                voice.cancel()
                mode = .type
            }.buttonStyle(ActionStyle(filled: false))
        }
    }

    private var recording: some View {
        VStack(spacing: 16) {
            TimelineView(.periodic(from: recordingStart, by: 1)) { tick in
                let left = max(0, 55 - Int(tick.date.timeIntervalSince(recordingStart)))
                VStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(Palette.mist, lineWidth: 5)
                        Circle().trim(from: 0, to: CGFloat(left) / 55)
                            .stroke(Palette.teal, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(reduced ? nil : .linear(duration: 0.25), value: left)
                        Image(systemName: "mic.fill").font(.system(size: 36))
                            .foregroundStyle(Color(light: 0xBB3141, dark: 0xFF858B))
                    }
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                    Text("\(left) seconds left").monospacedDigit()
                        .font(.subheadline.weight(.medium)).foregroundStyle(Palette.subtle)
                        .accessibilityLabel("Recording, \(left) seconds left")
                }
            }
            if settings.speech == "auto" {
                Text("Awaaz will check the language when you finish.")
            } else {
                Text(voice.words.isEmpty ? Languages.name(settings.speech) : voice.words)
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .lineLimit(4).truncationMode(.head)
                    .contentTransition(.opacity)
                    .animation(reduced ? nil : .easeOut(duration: 0.16), value: voice.words.isEmpty)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    private func refreshSpeech() {
        let id = UUID()
        discoveryID = id
        discovering = true
        VoiceInput.discover { codes in
            guard discoveryID == id else { return }
            localCodes = codes
            discovering = false
        }
    }

    @ViewBuilder private var speechAvailability: some View {
        let automatic = settings.speech == "auto"
        let pendingAccess = !Media.isSimulator && VoiceInput.needsPermission
        let available = !Media.isSimulator && (automatic ? localCodes.count > 1 : localCodes.contains(settings.speech))
        VStack(spacing: 10) {
            Image(systemName: "mic.fill").font(.largeTitle).foregroundStyle(Palette.teal)
                .frame(width: 84, height: 84).background(Palette.tint, in: Circle())
                .accessibilityHidden(true)
            if Media.isSimulator {
                Text("Speech needs a physical device. Try the voice demo or type a message.")
            } else if discovering {
                ProgressView("Checking on-device speech…")
            } else if pendingAccess && !available {
                Text("Allow microphone and speech access to check for local recognition. Audio stays on this device.")
            } else if localCodes.isEmpty {
                Text("No on-device speech languages are available. You can still type a message.")
            } else if !available {
                Text(automatic ? "Auto needs two speech languages. Choose the installed language to continue." :
                        "This speech language is unavailable. Choose another or type instead.")
            } else {
                Text("Speak for up to 55 seconds, then select Done.")
                if automatic {
                    Text("Auto checks " + localCodes.map(Languages.name).joined(separator: ", ") + " on this device.")
                        .font(.subheadline).foregroundStyle(Palette.subtle)
                }
            }
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        .padding(.vertical, 18).padding(.horizontal, 12)
        if !discovering, !available, let single = localCodes.first, localCodes.count == 1 {
            Button("Use " + Languages.name(single)) { settings.speech = single }
                .buttonStyle(ActionStyle())
        } else {
            Button { problem = ""; voice.start(language: settings.speech) } label: {
                Label(pendingAccess && !available ? "Allow access and start" : "Start listening", systemImage: "mic.fill")
            }.buttonStyle(ActionStyle()).disabled(discovering || (!available && !pendingAccess))
        }
    }

    private var waveform: some View {
        Image(systemName: "waveform").resizable().scaledToFit().frame(height: 68)
            .foregroundStyle(Palette.teal)
            .symbolEffect(.pulse, options: .repeating, isActive: !reduced)
            .frame(maxWidth: .infinity).padding(.vertical, 60)
            .background { SignBackdrop() }
            .padding(.horizontal, -24).accessibilityHidden(true)
    }
}

private struct PrivacyNotice: View {
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(reduced ? nil : .smooth(duration: 0.22)) { expanded.toggle() }
            } label: {
                HStack {
                    Text("Privacy policy").font(.headline)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.subheadline.bold())
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Palette.teal)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("about.privacy")
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .accessibilityHint(expanded ? "Hide the privacy policy." : "Read the policy on this device.")

            if expanded {
                VStack(alignment: .leading, spacing: 16) {
                    section("Your conversation", "Awaaz processes messages, speech and signs on this device. It doesn’t track you or share your conversation with the developer or third parties.")
                    section("Conversation history", "Messages and replies stay in memory while the conversation is open. Choose Clear conversation to remove them. Awaaz saves your voice playback preference.")
                    section("Microphone and speech", "Awaaz asks for microphone and speech recognition access to turn your words into text. Auto records up to 55 seconds to identify the language.")
                    section("Temporary audio", "Awaaz deletes the recording after processing or cancellation and the voice file when playback ends or stops. If the app quits unexpectedly, it checks for leftover audio and removes it at the next launch.")
                    section("Camera", "Sign uses live video to match hand movements. Awaaz never saves the video. A match can play aloud, so people nearby may hear your reply.")
                    section("Offline languages", "The everyday phrasebook works offline in 14 languages. Other translations, speech and voices depend on installed Apple resources. It doesn’t download language packs. You can type and use the phrasebook without granting any permissions.")
                    #if os(macOS)
                    section("Change permissions", "In System Settings, open Privacy & Security. Select Camera, Microphone or Speech Recognition and turn access for Awaaz on or off.")
                    #else
                    section("Change permissions", "In Settings, open Privacy & Security. Select Camera, Microphone or Speech Recognition and turn access for Awaaz on or off.")
                    #endif
                }
                .transition(.opacity)
            }
        }
    }

    private func section(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Text(detail).font(.body).foregroundStyle(Palette.subtle).textSelection(.enabled)
        }.fixedSize(horizontal: false, vertical: true)
    }
}

struct MessageField: View {
    let prompt: String
    @Binding var text: String
    let limit: Int?
    let focused: FocusState<Bool>.Binding
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(prompt, text: $text, axis: .vertical)
                .focused(focused)
                .textFieldStyle(.plain).font(.title3.weight(.medium))
                .lineLimit(3...5).accessibilityLabel(prompt)
                .accessibilityIdentifier("message.input")
                .onChange(of: text) { _, value in
                    if let limit, value.count > limit { text = String(value.prefix(limit)) }
                }
            HStack {
                #if os(iOS)
                if focused.wrappedValue {
                    Button("Done") { focused.wrappedValue = false }
                        .frame(minHeight: 44)
                }
                #endif
                if let limit {
                    Text("\(text.count)/\(limit)").font(.caption.monospacedDigit())
                        .foregroundStyle(Palette.subtle)
                        .accessibilityLabel("\(text.count) of \(limit) characters")
                }
                Spacer(minLength: 0)
                Button {
                    text = ""
                    focused.wrappedValue = true
                } label: {
                    Label("Clear", systemImage: "xmark.circle.fill")
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
                .foregroundStyle(Palette.teal).disabled(text.isEmpty)
                .opacity(text.isEmpty ? 0 : 1).accessibilityHidden(text.isEmpty)
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 5)
        .background(Palette.field, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Palette.teal.opacity(focused.wrappedValue ? 0.8 : 0.18), lineWidth: focused.wrappedValue ? 2 : 1)
                .allowsHitTesting(false)
        }
        .animation(reduced ? nil : .easeOut(duration: 0.16), value: focused.wrappedValue)
        .animation(reduced ? nil : .easeOut(duration: 0.16), value: text.isEmpty)
    }
}
