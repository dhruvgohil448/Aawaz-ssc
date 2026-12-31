import SwiftUI

private enum Dialog: String, Identifiable {
    case type, speak, info, reply, edit
    var id: String { rawValue }
}

struct ConversationView: View {
    let restart: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase
    @State private var entered = false
    @State private var quickStart = false
    @State private var openSigning = false
    @StateObject private var languages = LanguageSettings()
    @StateObject private var audio = ReadAloud()
    @State private var language = "en"
    @AppStorage("readSentences") private var readSentences = true
    @State private var startAfterDismiss = false
    @State private var phrase = Phrase.greeting
    @State private var sentence = Phrase.greeting.text
    @State private var source = "English"
    @State private var progress = 0.0
    @State private var preview = true
    @State private var example = true
    private struct Reply: Identifiable {
        let id: UUID
        let text: String
    }
    @State private var replies = [Reply]()
    @State private var history = [String]()
    @State private var speechParts = Phrase.greeting.speechParts(Phrase.greeting.text, language: "en")
    @State private var speechIndex = 0
    @State private var speed = 1.0
    @State private var playing = false
    @State private var expanded = false
    @State private var dialog: Dialog?
    @State private var returnToIntro = false
    @State private var confirmingClear = false

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let divided = geo.hasActiveDivision
            let wide = width >= 550 && width > height && !size.isAccessibilitySize
            let compact = height < 680
            let margin: CGFloat = width < 360 ? 14 : width >= 650 ? 28 : 19
            if !entered {
                Button {
                    entered = true
                    quickStart = true
                    present(.speak)
                } label: {
                    Image(systemName: "mic.fill").font(.system(size: 62, weight: .medium))
                        .foregroundStyle(.white).frame(width: 148, height: 148)
                        .background(Palette.solid, in: Circle())
                        .shadow(color: Palette.teal.opacity(0.22), radius: 18, y: 8)
                        .padding(19).background(Palette.halo.opacity(0.55), in: Circle())
                }
                .buttonStyle(PressureStyle())
                .accessibilityLabel("Start listening")
                .accessibilityHint("Opens speech input, typing and sign to voice.")
                .accessibilityIdentifier("home.mic")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if expanded && !divided {
                ScrollView {
                    VStack(spacing: 8) {
                        stage(height: max(160, height - 124))
                        playback.frame(maxWidth: 740)
                    }
                    .padding(.horizontal, margin).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: height)
                }.scrollBounceBehavior(.basedOnSize)
            } else if divided || wide {
                ConversationPanes(divided: divided) {
                    GeometryReader { pane in
                        let h = pane.size.height
                        VStack(spacing: 6) {
                            stage(height: max(115, min(710, h - (h < 460 || divided ? 67 : 122))),
                                  expandable: !divided)
                            if h >= 460 && !divided { playback }
                        }
                        .frame(maxWidth: .infinity, minHeight: h)
                    }
                } controls: {
                    GeometryReader { pane in
                        ScrollView {
                            VStack(spacing: compact ? 10 : 20) {
                                header
                                if !compact { Spacer(minLength: 0) }
                                transcript
                                if height < 460 || divided { playback }
                                buttons
                                if !compact { Spacer(minLength: 0) }
                            }
                            .padding(.vertical, compact ? 6 : 20)
                            .frame(maxWidth: 450, minHeight: pane.size.height)
                            .frame(maxWidth: .infinity)
                        }.scrollBounceBehavior(.basedOnSize)
                    }
                }
                .padding(.horizontal, compact ? 12 : margin)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Budget for the complete dock, transcript and seek controls
                // even on 667-point displays. Longer conversations can scroll.
                let controls: CGFloat = (compact ? 403 : 432) + (language == "en" ? 0 : 31)
                let stageHeight = min(680, max(151, height - controls), (width - 2 * margin) * 1.06)
                ScrollView {
                    VStack(spacing: height < 590 ? 4 : (compact ? 8 : 12)) {
                        header
                        stage(height: stageHeight)
                        playback
                        transcript
                        buttons
                    }
                    .padding(.horizontal, margin).padding(.vertical, height < 590 ? 3 : (compact ? 6 : 12))
                    .frame(maxWidth: 730, minHeight: height)
                    .frame(maxWidth: .infinity)
                }.scrollBounceBehavior(.basedOnSize)
            }
        }
        .background(Sky())
        .onDisappear { playing = false; audio.stop() }
        #if DEBUG
        .onAppear {
            if CommandLine.arguments.contains("--skip-welcome") { entered = true }
            if let mode = UserDefaults.standard.string(forKey: "PreviewSheet") { dialog = Dialog(rawValue: mode) }
        }
        #endif
        .sheet(item: $dialog, onDismiss: {
            quickStart = false
            if openSigning { openSigning = false; dialog = .reply }
            else if returnToIntro { returnToIntro = false; restart() }
            else if startAfterDismiss {
                startAfterDismiss = false
                if phase == .active && !reduced { playFromStart() }
            }
        }) { item in
            Group {
                if item == .reply {
                    ReplyView(sentence: sentence) { id, sign, text in
                        let reply = (sign.isEmpty ? "Reply" : "ISL · " + sign) + " — " + text
                        let message = Reply(id: id, text: reply)
                        if let index = replies.firstIndex(where: { $0.id == id }) {
                            replies[index] = message
                        } else {
                            replies.append(message)
                        }
                    }
                } else {
                    InputView(initial: item == .info ? .about : (item == .type || item == .edit ? .type : .speech),
                              sentence: item == .edit ? sentence : "",
                              language: item == .edit ? (language == "zxx" ? "auto" : language) : languages.selection,
                              autoStart: quickStart, sign: { openSigning = true; dialog = nil }, submit: accept) {
                        returnToIntro = true
                        dialog = nil
                    }
                }
            }
            .environmentObject(languages)
            .tint(Palette.teal)
            .buttonStyle(.plain)
        }
        .background {
            if playing {
                PlaybackClock { delta in
                    guard playing, !audio.preparing else { return }
                    let part = speechParts[speechIndex]
                    if let clock = audio.progress {
                        progress = min(part.end, part.start + clock * part.span)
                        return
                    }
                    progress = min(1, progress + delta * speed / phrase.duration)
                    if readSentences && progress >= part.end && speechIndex + 1 < speechParts.count {
                        progress = part.end
                        readSentence()
                    }
                    if progress >= 1 { playing = false }
                }
            }
        }
        .onChange(of: phase) { _, value in
            if value != .active { playing = false; audio.stop() }
        }
        .onChange(of: audio.interrupted) { _, interrupted in
            if interrupted { playing = false }
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Wordmark().dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Spacer(minLength: 0)
            CircleControl(icon: readSentences ? "speaker.wave.2.fill" : "speaker.slash.fill",
                          name: readSentences ? "Mute playback" : "Enable voice playback") {
                readSentences.toggle()
                if !readSentences { audio.stop() }
                else if playing { readSentence() }
            }
            CircleControl(icon: "info.circle", name: "About Awaaz and example phrases") { present(.info) }
        }
    }

    private var transcript: some View {
        let row = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 10) {
            row {
                Label(example ? "Example" : source, systemImage: source == "Typed text" ? "keyboard" : "waveform")
                    .font(.subheadline.bold()).foregroundStyle(Palette.teal)
                if !size.isAccessibilitySize { Spacer() }
                Text(Languages.name(language)).font(.caption).foregroundStyle(Palette.subtle)
                    .accessibilityIdentifier("conversation.language")
            }.accessibilityElement(children: .contain)
            if !history.isEmpty {
                DisclosureGroup("Earlier messages") {
                    ForEach(history.indices, id: \.self) { i in
                        Text(history[i]).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
                    }
                }.font(.subheadline)
            }
            row {
                Text(sentence).font(.system(.title2, design: .rounded, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                    .accessibilityIdentifier("conversation.message")
                HStack(spacing: 8) {
                    if !example || !replies.isEmpty || !history.isEmpty {
                        Button {
                            playing = false
                            audio.stop()
                            confirmingClear = true
                        } label: {
                            Image(systemName: "trash").foregroundStyle(Palette.teal).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Clear conversation")
                        .alert("Clear this conversation?", isPresented: $confirmingClear) {
                            Button("Clear conversation", role: .destructive, action: clearConversation)
                                .accessibilityIdentifier("confirm.clear")
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("All messages and replies will be removed.")
                        }
                    }
                    Button { present(.edit) } label: {
                        Image(systemName: "square.and.pencil").foregroundStyle(Palette.teal).frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel("Edit sentence")
                }
            }
            if language != "en" && language != "zxx" {
                Text(phrase.text).foregroundStyle(Palette.subtle).accessibilityIdentifier("conversation.translation")
            }
            ForEach(replies) { message in
                Divider()
                Text(message.text).frame(maxWidth: .infinity, alignment: .trailing).textSelection(.enabled)
            }
        }.accessibilityElement(children: .contain)
            .padding(16).background(Palette.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 25))
    }

    private var motion: some View {
        let displayTime = preview ? 0.42 : progress
        let (cue, _, previous) = phrase.position(at: displayTime)
        return SigningCharacter(cue: cue, previous: previous,
                                elapsed: displayTime * phrase.duration - cue.start,
                                playbackTime: progress * phrase.duration)
            .accessibilityElement().accessibilityLabel("Mira signing " + cue.label)
    }

    @ViewBuilder private func caption(_ cue: Phrase.Cue) -> some View {
        switch cue.motion {
        case .letter(let letter, let index, let count):
            HStack(spacing: 9) {
                Text(String(letter)).foregroundStyle(Palette.teal)
                Text(phrase.text).lineLimit(2).truncationMode(.middle)
                Text("\(index)/\(count)").font(.caption.monospacedDigit()).foregroundStyle(Palette.subtle)
            }.accessibilityElement(children: .combine)
        case .text: Text("\(cue.label) · Text only")
        default: Text(phrase.text).lineLimit(2).minimumScaleFactor(0.75).truncationMode(.tail)
        }
    }

    private func stage(height: CGFloat, expandable: Bool = true) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(Palette.halo.opacity(0.48)).overlay(Circle().stroke(Palette.halo.opacity(0.9)))
                    .padding(5)
                motion
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 32))
            .overlay(alignment: .topTrailing) {
                if expandable {
                    CircleControl(icon: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                              name: expanded ? "Shrink player" : "Expand player") {
                        expanded.toggle()
                    }
                }
            }
            caption(phrase.position(at: progress).cue)
                .font(.subheadline.bold()).foregroundStyle(Palette.teal)
                .padding(.horizontal, 16).padding(.vertical, 7)
                .background(Palette.surface.opacity(0.92), in: Capsule())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var playback: some View {
        HStack(spacing: 10) {
            Button {
                if playing {
                    playing = false
                    if audio.preparing { audio.stop() } else { audio.pause() }
                } else if preview || progress == 0 || progress >= 1 {
                    playFromStart()
                } else {
                    playing = true
                    if audio.active { audio.resume() } else if readSentences { readSentence() }
                }
            } label: {
                Image(systemName: playing ? "pause.fill" : (progress >= 1 ? "arrow.counterclockwise" : "play.fill"))
                    .font(.system(size: 18, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .animation(reduced ? nil : .smooth(duration: 0.18), value: playing)
                    .frame(width: 46, height: 46).crystal(Circle(), interactive: true)
            }.buttonStyle(PressureStyle()).keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(playing ? "Pause" : (progress >= 1 ? "Replay" : "Play"))
            Slider(value: Binding(get: { progress }, set: { playing = false; preview = false; audio.stop(); progress = $0 }), in: 0...1)
                .frame(minHeight: 44)
                .accessibilityLabel("Playback position")
                .accessibilityValue("\(Int(progress * 100)) percent")
            let remaining = Int(ceil(max(audio.remaining, phrase.duration * (1 - progress) / speed)))
            Text(String(format: "%d:%02d", remaining / 60, remaining % 60))
                .font(.system(size: 13, design: .monospaced)).foregroundStyle(Palette.subtle)
            Button {
                speed = speed == 1 ? 0.5 : (speed == 0.5 ? 0.75 : 1)
                audio.changeSpeed(speed, at: speechParts[speechIndex].local(progress))
            } label: {
                Text(speed == 1 ? "1×" : (speed == 0.5 ? "0.5×" : "0.75×"))
                    .font(.system(size: 14, weight: .bold)).frame(width: 52, height: 44)
                    .contentTransition(.numericText()).animation(reduced ? nil : .snappy, value: speed)
                    .crystal(Capsule(), interactive: true)
            }
            .buttonStyle(PressureStyle())
            .sensoryFeedback(.selection, trigger: speed)
            .accessibilityLabel("Change speed")
            .accessibilityValue("\(speed.formatted()) times")
        }.foregroundStyle(Palette.teal)
    }

    private func readSentence() {
        speechIndex = speechParts.firstIndex { progress < $0.end } ?? (speechParts.count - 1)
        let part = speechParts[speechIndex]
        audio.speak(part.words, code: language, duration: phrase.duration * part.span,
                    speed: speed, from: part.local(progress))
    }

    private func playFromStart() {
        preview = false
        progress = 0
        playing = true
        if readSentences { readSentence() }
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            Text("Indian Sign Language · " + phrase.summary).multilineTextAlignment(.center)
                .font(.caption).foregroundStyle(Palette.subtle)
            if !audio.status.isEmpty && !audio.active {
                Text(audio.status).font(.caption).foregroundStyle(Palette.subtle)
            }
            let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                action("Type", "keyboard", .type)
                action("Speak", "waveform", .speak)
                action("Sign", "hand.raised.fill", .reply)
            }.padding(7).crystal(RoundedRectangle(cornerRadius: 30))
        }
    }

    private func action(_ title: String, _ icon: String, _ item: Dialog) -> some View {
        Button { present(item) } label: {
            let layout = size.isAccessibilitySize
                ? AnyLayout(HStackLayout(spacing: 12))
                : AnyLayout(VStackLayout(spacing: 6))
            layout {
                Image(systemName: icon).font(.title2).imageScale(.medium)
                    .frame(minHeight: 27).accessibilityHidden(true)
                Text(title).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, size.isAccessibilitySize ? 12 : 0)
            .frame(maxWidth: .infinity, minHeight: 76)
                .foregroundStyle(item == .speak ? Color.white : Palette.teal)
                .background(item == .speak ? Palette.solid : Color.clear, in: RoundedRectangle(cornerRadius: 23))
                .contentShape(Rectangle())
        }.buttonStyle(PressureStyle()).accessibilityIdentifier("home." + item.rawValue)
    }

    private func present(_ item: Dialog) {
        playing = false
        audio.stop()
        dialog = item
    }

    private func accept(_ phrase: Phrase, _ words: String, _ source: String, _ language: String) {
        if dialog != .edit {
            if !example || !replies.isEmpty { history.append(sentence) }
            history.append(contentsOf: replies.map(\.text))
            replies.removeAll()
        }
        preview = false
        example = false
        speechIndex = 0
        speechParts = phrase.speechParts(words, language: language)
        self.phrase = phrase
        self.sentence = words
        self.source = source
        self.language = language
        progress = 0
        startAfterDismiss = true
        dialog = nil
    }

    private func clearConversation() {
        playing = false
        startAfterDismiss = false
        audio.stop()
        history.removeAll()
        replies.removeAll()
        entered = false
        speechIndex = 0
        speechParts = Phrase.greeting.speechParts(Phrase.greeting.text, language: "en")
        phrase = .greeting
        sentence = Phrase.greeting.text
        language = "en"
        source = "English"
        progress = 0
        preview = true
        example = true
    }
}


// Let SwiftUI pace the player with the display. Measure elapsed time so a
// missed refresh doesn't slow down the whole sentence.
private struct PlaybackClock: View {
    let advance: (Double) -> Void
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { tick in
            Color.clear.onChange(of: tick.date) { last, now in
                advance(max(0, now.timeIntervalSince(last)))
            }
        }
    }
}
