import SwiftUI
import Accessibility

struct ReplyView: View {
    let sentence: String
    let reply: (UUID, String, String) -> Void
    @State private var replyID = UUID()
    @State private var replyLanguage = "auto"
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject private var settings: LanguageSettings
    @StateObject private var camera = ReplyCamera()
    @StateObject private var audio = ReadAloud()
    @State private var draft = ""
    @State private var step = Step.sign
    @State private var problem = ""
    @State private var demo = false
    @State private var sample: Task<String?, Never>?
    @State private var matching: Task<Void, Never>?

    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSize
    private var compactHeight: Bool { verticalSize == .compact }
    #else
    private let compactHeight = false
    #endif

    private enum Step: Equatable {
        case sign, reference, type, demo
        case result(sign: String?, text: String, language: String)

        var title: String {
            switch self {
            case .sign: return "Sign to voice"
            case .demo: return "Sign to voice demo"
            case .reference: return "Sign examples"
            case .type: return "Type a reply"
            case .result: return "Your reply"
            }
        }
    }

    var body: some View {
        Panel(title: step.title) {
            switch step {
            case .sign:
                if camera.running {
                    viewfinder
                } else {
                    setup
                    typeButton
                }
            case .demo:
                Label("Sample motion · Camera off", systemImage: "video.slash")
                    .foregroundStyle(Palette.subtle)
                if let cue = Phrase.dictionaryCue("Hello") {
                    SignPreview(cue: cue, automatic: true) {
                        matching?.cancel()
                        matching = Task {
                            let match = await sample?.value
                            matching = nil
                            guard !Task.isCancelled, step == .demo, phase == .active else { return }
                            guard let match, let text = SignMatcher.translation(match, code: settings.listener) else {
                                problem = "The sample could not be matched."
                                step = .sign
                                return
                            }
                            step = .result(sign: match, text: text, language: settings.listener)
                            audio.speak(text, code: settings.listener)
                        }
                    }
                }
                if matching != nil { ProgressView("Matching sample…") }
                backButton
            case .reference:
                if compactHeight {
                    Pair { typeButton } second: { backButton }
                    SignExamples()
                } else {
                    SignExamples()
                    typeButton
                    backButton
                }
            case .type:
                editor
                backButton
            case let .result(sign, text, language):
                result(sign: sign, text: text, language: language)
            }
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: step)
        .onDisappear { matching?.cancel(); camera.clear(); audio.stop() }
        .onChange(of: phase, initial: true) { _, value in
            camera.sceneChanged(value)
            if value != .active { audio.stop() }
        }
    }

    private var context: some View {
        Text("Replying to “\(sentence)”")
            .font(.subheadline).foregroundStyle(Palette.subtle)
            .lineLimit(2).accessibilityLabel("Replying to \(sentence)")
    }

    @ViewBuilder private var setup: some View {
        context
        SelectionRow(title: "Listener", symbol: "speaker.wave.2") {
            Picker("Listener’s language", selection: $settings.listener) {
                ForEach(Languages.options.filter { Languages.rows[$0.0] != nil }, id: \.0) { code, name in
                    Text(name).tag(code)
                }
            }.pickerStyle(.menu).labelsHidden().accessibilityLabel("Listener’s language")
                .frame(minHeight: 44)
        }
        .sensoryFeedback(.selection, trigger: settings.listener)

        Button {
            camera.clear()
            problem = ""
            demo = true
            // Prepare templates while the sign plays, then reveal the match
            // only after the final frame, including pauses and replays.
            sample = Task.detached(priority: .userInitiated) {
                SignMatcher.match(SignMatcher.reference("Hello"))
            }
            step = .demo
        } label: {
            Label("Try sign to voice demo", systemImage: "play.circle.fill")
        }.buttonStyle(ActionStyle()).accessibilityIdentifier("reply.demo")
        Button {
            step = .reference
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Label("Watch the signs", systemImage: "play.circle.fill")
                    .font(.headline).foregroundStyle(Palette.teal)
                Text(SignMatcher.vocabulary.joined(separator: "  ·  "))
                    .font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .multilineTextAlignment(.leading).padding(16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("reply.reference")
        .accessibilityHint("Opens seven examples with the camera off.")

        Text("Keep your face and shoulders in view. Lower your right hand, sign once, then lower it again. Keep your other hand out of frame.")
            .fixedSize(horizontal: false, vertical: true)

        let hasVoice = ReadAloud.voice(settings.listener) != nil
        VStack(alignment: .leading, spacing: 8) {
            Text(hasVoice
                 ? "Matches play aloud automatically. Recognition is experimental and can be wrong."
                 : "No installed voice for " + Languages.name(settings.listener) + ". Matches appear as text only. Recognition can be wrong.")
            Label("Camera frames stay on this device.", systemImage: "lock.fill")
            if Media.isSimulator { Text("Live signing needs a physical camera.") }
        }.font(.subheadline).foregroundStyle(Palette.subtle)
            .fixedSize(horizontal: false, vertical: true)

        if !camera.status.isEmpty || !problem.isEmpty {
            Label(problem.isEmpty ? camera.status : problem, systemImage: "exclamationmark.circle")
                .foregroundStyle(Palette.teal).fixedSize(horizontal: false, vertical: true)
        }
        Button(action: start) {
            Label("Start camera", systemImage: "camera.fill")
        }.buttonStyle(ActionStyle()).disabled(Media.isSimulator)
    }

    private func start() {
        problem = ""
        let language = settings.listener
        camera.open { word in
            guard let text = SignMatcher.translation(word, code: language) else {
                problem = "No translation for that sign. Choose another language or type a reply."
                return
            }
            send(sign: word, text: text, language: language, speak: true)
        }
    }

    @ViewBuilder private var viewfinder: some View {
        ZStack {
            Color.black
            if let image = camera.image {
                Image(decorative: image, scale: 1).resizable().scaledToFit().scaleEffect(x: -1)
            } else { ProgressView().tint(.white) }
        }
        .frame(maxWidth: .infinity).frame(height: 270)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .ignore).accessibilityLabel("Camera preview")

        Text(camera.status).font(.headline).foregroundStyle(Palette.teal)
            .fixedSize(horizontal: false, vertical: true)
            .onChange(of: camera.status) { _, status in
                if status.hasPrefix("Unclear") || status.hasPrefix("Ready") {
                    AccessibilityNotification.Announcement(status).post()
                }
            }
        Button("Stop camera") { camera.clear() }.buttonStyle(ActionStyle())
    }

    private var typeButton: some View {
        Button { step = .type } label: {
            Label("Type a reply", systemImage: "keyboard")
        }.buttonStyle(ActionStyle(filled: false)).accessibilityIdentifier("reply.type")
    }

    private var backButton: some View {
        Button { matching?.cancel(); matching = nil; replyID = UUID(); step = .sign } label: {
            Text("Back to signing").font(.headline).foregroundStyle(Palette.teal)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
    }

    @ViewBuilder private var editor: some View {
        context
        MessageField(prompt: "Your reply", text: $draft, limit: 160)
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        LanguagePicker(selection: $replyLanguage)
        let language = replyLanguage == "auto" ? Languages.detect(text) : replyLanguage
        let canSpeak = !text.isEmpty && ReadAloud.voice(language) != nil
        if !text.isEmpty && language == "und" {
            Text("Choose a language for speech or show your reply as text.").foregroundStyle(Palette.subtle)
        } else if !text.isEmpty && !canSpeak {
            Text("No installed voice for " + Languages.name(language) + ". You can still show your reply.")
                .font(.subheadline).foregroundStyle(Palette.subtle)
        }
        Pair {
            Button("Show text") { send(sign: nil, text: text, language: language, speak: false) }
                .buttonStyle(ActionStyle(filled: false)).disabled(text.isEmpty)
        } second: {
            Button("Speak") { send(sign: nil, text: text, language: language, speak: true) }
                .buttonStyle(ActionStyle()).disabled(!canSpeak)
        }
        Text("Quick replies").font(.headline).accessibilityAddTraits(.isHeader)
        ChoiceGrid(choices: Phrase.replies) { draft = $0 }
    }

    private func send(sign: String?, text: String, language: String, speak: Bool) {
        demo = false
        step = .result(sign: sign, text: text, language: language)
        reply(replyID, sign ?? "", text)
        if speak && ReadAloud.voice(language) != nil { audio.speak(text, code: language) }
    }

    @ViewBuilder private func result(sign: String?, text: String, language: String) -> some View {
        if let sign {
            Label((demo ? "Demo · Camera off · " : "Possible match · ") + sign, systemImage: "hand.raised.fill")
                .font(.headline).foregroundStyle(Palette.teal)
        }
        Text(text).font(.largeTitle.bold()).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))

        if audio.active {
            Button { audio.stop() } label: {
                Label("Stop voice", systemImage: "stop.circle.fill")
            }.buttonStyle(ActionStyle(filled: false))
        } else {
            if !audio.status.isEmpty {
                Text(audio.status).font(.subheadline).foregroundStyle(Palette.subtle)
            }
            if ReadAloud.voice(language) != nil {
                Button { audio.speak(text, code: language) } label: {
                    Label("Speak", systemImage: "speaker.wave.2.fill")
                }.buttonStyle(ActionStyle(filled: false))
            } else {
                Label("Text only · " + Languages.name(language), systemImage: "speaker.slash")
                    .font(.subheadline).foregroundStyle(Palette.subtle)
            }
        }
        Pair {
            Button(sign == nil ? "Edit reply" : "Sign again") {
                audio.stop()
                if sign != nil { replyID = UUID() }
                step = sign == nil ? .type : .sign
            }.buttonStyle(ActionStyle(filled: false))
        } second: {
            Button("Done") { dismiss() }.buttonStyle(ActionStyle())
        }
    }
}

/// Dictionary playback is deliberately separate from the live capture pipeline.
private struct SignExamples: View {
    @State private var word = SignMatcher.vocabulary[0]

    var body: some View {
        SelectionRow(title: "Example", symbol: "hand.raised.fill") {
            Picker("Example sign", selection: $word) {
                ForEach(SignMatcher.vocabulary, id: \.self) { name in Text(name).tag(name) }
            }.pickerStyle(.menu).labelsHidden().frame(minHeight: 44).accessibilityLabel("Example sign")
        }.sensoryFeedback(.selection, trigger: word)
        if let cue = Phrase.dictionaryCue(word) {
            SignPreview(cue: cue).id(word)
        } else {
            Text("This example is unavailable. Try a different sign.")
        }
        Label("ISL example · Camera off", systemImage: "video.slash")
            .font(.subheadline).foregroundStyle(Palette.subtle)
    }
}

private struct SignPreview: View {
    let cue: Phrase.Cue
    var automatic = false
    var finished: (() -> Void)? = nil
    @Environment(\.scenePhase) private var phase
    @State private var start: Date?
    @State private var elapsed = 0.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: start == nil)) { tick in
            let time = position(at: tick.date)
            SigningCharacter(cue: cue, previous: nil, elapsed: time, playbackTime: time)
                .frame(maxWidth: .infinity).frame(height: 235)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24))
                .onChange(of: time) { _, value in
                    if value >= cue.duration, start != nil {
                        elapsed = cue.duration
                        start = nil
                        finished?()
                    }
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Indian Sign Language example for " + cue.label)
        .onAppear { if automatic { start = Date() } }

        Button {
            if start != nil {
                pause()
            } else {
                if elapsed >= cue.duration { elapsed = 0 }
                start = Date()
            }
        } label: {
            let finished = elapsed >= cue.duration
            Label(start != nil ? "Pause" : (finished ? "Replay" : "Play sign"),
                  systemImage: start != nil ? "pause.fill" : (finished ? "arrow.counterclockwise" : "play.fill"))
        }
        .buttonStyle(ActionStyle())
        .accessibilityIdentifier("reply.reference.play")
        .onChange(of: phase) { _, value in if value != .active { pause() } }
    }

    private func position(at now: Date) -> Double {
        min(cue.duration, elapsed + max(0, start.map { now.timeIntervalSince($0) } ?? 0))
    }

    private func pause() {
        elapsed = position(at: Date())
        start = nil
    }
}
