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
    @FocusState private var editing: Bool
    @State private var checkedLanguage: String?
    @State private var voiceAvailable = false
    @State private var step = Step.sign
    @State private var problem = ""
    @State private var demo = false
    @State private var demoParts = [Phrase.SpeechPart]()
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
                }
            case .demo:
                if demoParts.isEmpty || checkedLanguage != settings.listener {
                    ProgressView("Preparing demo…").frame(maxWidth: .infinity, minHeight: 240)
                } else {
                    SignPreview(phrase: SignMatcher.demoPhrase, parts: demoParts,
                                language: voiceAvailable ? settings.listener : nil) {
                        guard step == .demo, phase == .active else { return }
                        let text = demoParts.map(\.words).joined(separator: " ")
                        step = .result(sign: SignMatcher.demoPhrase.text, text: text, language: settings.listener)
                    }
                }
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
        // Each step starts at its heading, even when opened below the fold.
        .id(step.title)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: step)
        .onDisappear { cancelSample(); camera.clear(); audio.stop() }
        .onChange(of: voiceLanguage, initial: true) { _, code in
            checkedLanguage = nil
            guard code != "und" else { return }
            ReadAloud.checkVoice(code) { found in
                guard code == voiceLanguage else { return }
                voiceAvailable = found
                checkedLanguage = code
            }
        }
        .onChange(of: phase, initial: true) { _, value in
            camera.sceneChanged(value)
            if value != .active {
                audio.stop()
                if step == .demo && demoParts.isEmpty { cancelSample(); step = .sign }
            }
        }
    }

    private var voiceLanguage: String {
        switch step {
        case .type:
            return replyLanguage == "auto" ? Languages.detect(draft.trimmingCharacters(in: .whitespacesAndNewlines)) : replyLanguage
        case .result(_, _, let code): return code
        default: return settings.listener
        }
    }

    private func cancelSample() {
        matching?.cancel()
        matching = nil
        demoParts = []
    }

    private func startDemo() {
        cancelSample()
        camera.clear()
        audio.stop()
        problem = ""
        demo = true
        let language = settings.listener
        step = .demo
        let sample = Task.detached(priority: .userInitiated) {
            SignMatcher.demoParts(code: language)
        }
        matching = Task {
            let parts = await withTaskCancellationHandler {
                await sample.value
            } onCancel: {
                sample.cancel()
            }
            guard !Task.isCancelled, step == .demo else { return }
            matching = nil
            guard let parts else {
                problem = "The sample could not be matched."
                step = .sign
                return
            }
            demoParts = parts
        }
    }

    private var context: some View {
        Text("Replying to “\(sentence)”")
            .font(.subheadline).foregroundStyle(Palette.subtle)
            .lineLimit(2).accessibilityLabel("Replying to \(sentence)")
    }

    @ViewBuilder private var setup: some View {
        SelectionRow(title: "Listener", symbol: "speaker.wave.2") {
            Picker("Listener’s language", selection: $settings.listener) {
                ForEach(Languages.options.filter { Languages.rows[$0.0] != nil }, id: \.0) { code, name in
                    Text(name).tag(code)
                }
            }.pickerStyle(.menu).labelsHidden().accessibilityLabel("Listener’s language")
                .frame(minHeight: 44)
        }
        .sensoryFeedback(.selection, trigger: settings.listener)

        VStack(spacing: 14) {
            HandDetail()
                .frame(width: 132, height: 132)
                .background(Palette.tint).clipShape(Circle()).accessibilityHidden(true)
            Text(Media.isSimulator ? "Camera-free demo" : "Sign once with your right hand")
                .font(.system(.title3, design: .rounded, weight: .semibold))
            Text(Media.isSimulator ? "Watch ten signs with spoken narration." : "Lower your hand when you finish.")
                .font(.subheadline).foregroundStyle(Palette.subtle)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 8)

        if !camera.status.isEmpty || !problem.isEmpty {
            Label(problem.isEmpty ? camera.status : problem, systemImage: "exclamationmark.circle")
                .foregroundStyle(Palette.teal).fixedSize(horizontal: false, vertical: true)
        }
        if checkedLanguage == settings.listener && !voiceAvailable {
            Label("Text only. No installed voice for " + Languages.name(settings.listener) + ".", systemImage: "speaker.slash")
                .font(.subheadline).foregroundStyle(Palette.subtle)
        }

        VStack(spacing: 12) {
            if Media.isSimulator { demoButton }
            Button(action: start) {
                Label("Start camera", systemImage: "camera.fill")
            }.buttonStyle(ActionStyle()).disabled(Media.isSimulator)
            if !Media.isSimulator { demoButton }
        }
        Pair {
            Button { step = .reference } label: {
                Label("Examples", systemImage: "hand.raised").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressureStyle()).foregroundStyle(Palette.teal)
            .accessibilityIdentifier("reply.reference")
            .accessibilityHint("Opens seven examples with the camera off.")
        } second: {
            Button { step = .type } label: {
                Label("Type a reply", systemImage: "keyboard").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressureStyle()).foregroundStyle(Palette.teal)
            .accessibilityIdentifier("reply.type")
        }
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                Text("Keep your face and shoulders in view. Start and finish with your right hand lowered. Keep your other hand out of frame.")
                Text(SignMatcher.vocabulary.joined(separator: " · ")).fontWeight(.medium)
                Text("Recognition is experimental. Check each match. Camera frames stay on this device.")
                if Media.isSimulator { Text("Live signing needs a physical camera.") }
            }.font(.subheadline).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("Signing tips", systemImage: "info.circle")
                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
        }.foregroundStyle(Palette.subtle)
    }

    private var demoButton: some View {
        Button(action: startDemo) {
            Label("Try sign to voice demo", systemImage: "play.fill")
        }
        .buttonStyle(ActionStyle(filled: Media.isSimulator))
        .accessibilityIdentifier("reply.demo")
        .accessibilityHint("Watch and hear the message together with the camera off.")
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
        .overlay {
            if camera.image != nil && !camera.status.hasPrefix("Tracking") {
                VStack(spacing: 6) {
                    Ellipse().strokeBorder(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                        .frame(width: 72, height: 90)
                    Capsule().fill(.white.opacity(0.7)).frame(width: 158, height: 2)
                }
                .shadow(radius: 2).offset(y: -40)
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .ignore).accessibilityLabel("Camera preview")

        Text(camera.status).font(.headline).foregroundStyle(Palette.teal)
            .fixedSize(horizontal: false, vertical: true)
            .onChange(of: camera.status) { _, status in
                if status.hasPrefix("Unclear") || status.hasPrefix("Ready") {
                    AccessibilityNotification.Announcement(status).post()
                }
            }
        Pair {
            Button("Stop camera") { camera.clear() }.buttonStyle(ActionStyle())
        } second: {
            Button("Type instead") {
                camera.clear()
                replyID = UUID()
                step = .type
            }.buttonStyle(ActionStyle(filled: false))
        }
    }

    private var typeButton: some View {
        Button { step = .type } label: {
            Label("Type a reply", systemImage: "keyboard")
        }.buttonStyle(ActionStyle(filled: false)).accessibilityIdentifier("reply.type")
    }

    private var backButton: some View {
        Button { editing = false; cancelSample(); replyID = UUID(); step = .sign } label: {
            Text("Back to signing").font(.headline).foregroundStyle(Palette.teal)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
    }

    @ViewBuilder private var editor: some View {
        context
        MessageField(prompt: "Your reply", text: $draft, limit: 160, focused: $editing)
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        LanguagePicker(selection: $replyLanguage)
        let language = voiceLanguage
        let canSpeak = !text.isEmpty && checkedLanguage == language && voiceAvailable
        if !text.isEmpty && language == "und" {
            Text("Choose a language for speech or show your reply as text.").foregroundStyle(Palette.subtle)
        } else if !text.isEmpty && checkedLanguage == language && !canSpeak {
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
        PhraseList(choices: Phrase.replies) { draft = $0 }
    }

    private func send(sign: String?, text: String, language: String, speak: Bool) {
        editing = false
        demo = false
        step = .result(sign: sign, text: text, language: language)
        reply(replyID, sign ?? "", text)
        if speak { audio.speak(text, code: language) }
    }

    @ViewBuilder private func result(sign: String?, text: String, language: String) -> some View {
        if !demo { context }
        if let sign {
            Label(demo ? "Demo · \(SignMatcher.demoPhrase.cues.count) signs" : "Possible match · " + sign, systemImage: "hand.raised.fill")
                .font(.headline).foregroundStyle(Palette.teal)
        }
        Text(text).font(.system(.largeTitle, design: .rounded, weight: .bold)).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 16)
            .accessibilityIdentifier("reply.message")
        if demo {
            Button(action: startDemo) { Label("Replay demo", systemImage: "arrow.counterclockwise") }
                .buttonStyle(ActionStyle(filled: false)).accessibilityIdentifier("reply.replay")
        }

        if audio.active {
            Button { audio.stop() } label: {
                Label("Stop voice", systemImage: "stop.circle.fill")
            }.buttonStyle(ActionStyle(filled: false))
        } else {
            if !audio.status.isEmpty {
                Text(audio.status).font(.subheadline).foregroundStyle(Palette.subtle)
            }
            if checkedLanguage == language && voiceAvailable {
                Button { audio.speak(text, code: language) } label: {
                    Label("Speak again", systemImage: "speaker.wave.2.fill")
                }.buttonStyle(ActionStyle(filled: false))
            } else if checkedLanguage == language || language == "und" {
                Label("Text only · " + Languages.name(language), systemImage: "speaker.slash")
                    .font(.subheadline).foregroundStyle(Palette.subtle)
            }
        }
        if sign != nil && !demo {
            Button("Type instead") {
                audio.stop()
                replyID = UUID()
                draft = ""
                step = .type
            }.buttonStyle(ActionStyle(filled: false))
        }
        Pair {
            Button(demo ? "Back to signing" : (sign == nil ? "Edit reply" : "Sign again")) {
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
        if let phrase = Phrase.translate(word) {
            SignPreview(phrase: phrase).id(word)
        } else {
            Text("This example is unavailable. Try a different sign.")
        }
        Label("ISL example · Camera off", systemImage: "video.slash")
            .font(.subheadline).foregroundStyle(Palette.subtle)
    }
}

private struct SignPreview: View {
    let phrase: Phrase
    var parts: [Phrase.SpeechPart] = []
    var language: String? = nil
    var finished: (() -> Void)? = nil
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var horizontal
    @Environment(\.dynamicTypeSize) private var size
    @StateObject private var narration = ReadAloud()
    @State private var playing = false
    @State private var progress = 0.0
    @State private var speed = 1.0
    @State private var partIndex = 0

    var body: some View {
        let time = progress * phrase.duration
        let state = phrase.position(at: progress)
        let index = phrase.cues.firstIndex(of: state.cue) ?? 0
        let title = state.cue.label.prefix(1).uppercased() + state.cue.label.dropFirst()
        VStack(spacing: 12) {
            if !parts.isEmpty {
                Label(parts[partIndex].words, systemImage: language == nil || (!narration.active && !narration.status.isEmpty)
                      ? "speaker.slash" : "speaker.wave.2")
                    .font(.headline).foregroundStyle(Palette.teal)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("reply.narration")
            }
            SigningCharacter(cue: state.cue, previous: state.previous,
                             elapsed: time - state.cue.start, playbackTime: time)
                .aspectRatio(704.0 / 748.0, contentMode: .fit)
                .frame(maxWidth: .infinity, alignment: .bottom)
                .containerRelativeFrame(.vertical) { height, _ in
                    // Keep the hands, current cue and scrubber together in a short sheet.
                    let controls: CGFloat = parts.isEmpty ? 300 : 260
                    return min(horizontal == .regular ? 430 : 360, max(240, height - controls))
                }
                .background { SignBackdrop() }
                .padding(.horizontal, size.isAccessibilitySize ? -16 : -24)
            HStack(spacing: 12) {
                Text(title).font(.system(.title2, design: .rounded, weight: .semibold))
                if phrase.cues.count > 1 {
                    Text("\(index + 1) of \(phrase.cues.count)").font(.subheadline.monospacedDigit())
                        .foregroundStyle(Palette.subtle)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("reply.currentSign")
            HStack(spacing: 8) {
                Button {
                    if playing { pause() } else { play() }
                } label: {
                    Image(systemName: playing ? "pause.fill" : (progress >= 1 ? "arrow.counterclockwise" : "play.fill"))
                        .font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(playing ? "Pause" : (progress >= 1 ? "Replay" : "Play sign"))
                .accessibilityIdentifier("reply.reference.play")
                Slider(value: Binding(get: { progress }, set: { value in
                    playing = false
                    narration.stop()
                    progress = min(value, 1 - 0.01 / phrase.duration)
                    partIndex = parts.firstIndex { progress < $0.end } ?? 0
                }), in: 0...1)
                .frame(minHeight: 44)
                .accessibilityLabel("Sign position")
                .accessibilityValue("Sign \(index + 1) of \(phrase.cues.count)")
                Button {
                    speed = speed == 1 ? 0.75 : (speed == 0.75 ? 0.5 : 1)
                    if !parts.isEmpty {
                        narration.changeSpeed(speed, at: parts[partIndex].local(progress))
                    }
                } label: {
                    Text(speed == 1 ? "1×" : speed == 0.75 ? "0.75×" : "0.5×")
                        .font(.subheadline.bold()).fixedSize().padding(.horizontal, 10)
                        .frame(minWidth: 52, minHeight: 44).background(Palette.tint, in: Capsule())
                }
                .accessibilityLabel("Change sign speed").accessibilityValue("\(speed.formatted()) times")
            }.foregroundStyle(Palette.teal).buttonStyle(PressureStyle())
        }
        .background {
            if playing { PlaybackClock(advance: advance) }
        }
        .onAppear { if !parts.isEmpty && phase == .active { play() } }
        .onDisappear { playing = false; narration.stop() }
        .onChange(of: phase) { _, value in
            if value != .active { playing = false; narration.stop() }
        }
        .onChange(of: narration.interrupted) { _, value in
            if value { playing = false }
        }
    }

    private func play() {
        if progress >= 1 { progress = 0; partIndex = 0 }
        playing = true
        if narration.active { narration.resume() } else { speakPart() }
    }

    private func speakPart() {
        guard let language, !parts.isEmpty else { return }
        let part = parts[partIndex]
        narration.speak(part.words, code: language, duration: phrase.duration * part.span,
                        speed: speed, from: part.local(progress))
    }

    private func pause() {
        playing = false
        if narration.preparing { narration.stop() } else { narration.pause() }
    }

    private func advance(_ delta: Double) {
        guard playing, !narration.preparing, !narration.interrupted else { return }
        // Follow the voice while it plays. Finish any longer movement at the
        // selected speed before starting the next spoken clause.
        if !parts.isEmpty, let clock = narration.progress {
            let part = parts[partIndex]
            progress = min(part.end, part.start + clock * part.span)
            return
        }
        let end = parts.isEmpty ? 1 : parts[partIndex].end
        progress = min(end, progress + delta * speed / phrase.duration)
        guard progress >= end else { return }
        if partIndex + 1 < parts.count {
            partIndex += 1
            speakPart()
        } else {
            playing = false
            finished?()
        }
    }
}
