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
    @Environment(\.isEnabled) private var enabled
    @State private var openSigning = false
    @StateObject private var languages = LanguageSettings()
    @StateObject private var audio = ReadAloud()
    @State private var language = "en"
    @AppStorage("readSentences") private var readSentences = true
    @State private var startAfterDismiss = false
    @State private var phrase = Phrase.introduction
    @State private var sentence = Phrase.introduction.text
    @State private var source = "English"
    @State private var progress = 0.0
    @State private var preview = true
    @State private var introduced = false
    @State private var example = true
    private struct Reply: Identifiable {
        let id: UUID
        let text: String
    }
    @State private var replies = [Reply]()
    @State private var history = [String]()
    @State private var speechParts = Phrase.introduction.speechParts(Phrase.introduction.text, language: "en")
    @State private var speechIndex = 0
    @State private var speed = 1.0
    @State private var playing = false
    @State private var expanded = false
    @State private var dialog: Dialog?
    @State private var returnToIntro = false
    @State private var confirmingClear = false

    @State private var detailsHeight: CGFloat = 260
    @State private var playerHeight: CGFloat = 108

    var body: some View {
        GeometryReader { geo in
            let divided = geo.hasActiveDivision
            let wide = geo.size.width >= 550 && geo.size.width > geo.size.height && !size.isAccessibilitySize
            if expanded && !divided {
                ScrollView {
                    VStack(spacing: 0) {
                        let available = geo.size.height - playerHeight
                        let extra = max(0, available - geo.size.width * 748 / 704)
                        stage(height: max(180, available - extra / 2), expandable: true)
                        player.padding(.horizontal, 20).frame(maxWidth: 680)
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { playerHeight = $0 }
                    }
                }.scrollBounceBehavior(.basedOnSize)
                    .background(alignment: .top) { topInset }
            } else if divided {
                ConversationPanes(divided: true) {
                    GeometryReader { pane in
                        stage(height: pane.size.height, expandable: false)
                    }
                } controls: {
                    column(showStage: false)
                }
            } else if wide {
                HStack(alignment: .top, spacing: 0) {
                    stage(height: geo.size.height + geo.safeAreaInsets.bottom, expandable: true)
                    column(showStage: false)
                }
                .frame(height: geo.size.height, alignment: .top)
            } else {
                column(showStage: true).background(alignment: .top) { topInset }
            }
        }
        .background(Palette.paper.ignoresSafeArea())
        .task(id: enabled && phase == .active) {
            guard enabled, phase == .active, !introduced else { return }
            introduced = true
            guard !reduced, example, preview, dialog == nil else { return }
            playFromStart()
        }
        .onDisappear { playing = false; audio.stop() }
        #if DEBUG
        .onAppear {
            if let mode = UserDefaults.standard.string(forKey: "PreviewSheet") { dialog = Dialog(rawValue: mode) }
        }
        #endif
        .sheet(item: $dialog, onDismiss: {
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
                              sign: { openSigning = true; dialog = nil }, submit: accept) {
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
        .onChange(of: reduced) { _, enabled in
            if enabled { playing = false; audio.stop() }
        }
        .onChange(of: audio.interrupted) { _, interrupted in
            if interrupted { playing = false }
        }
    }

    // The scrolling stage is clipped at the safe area. Continue its color under the status bar.
    private var topInset: some View {
        Palette.sky.frame(height: 1).background(Palette.sky.ignoresSafeArea(edges: .top))
    }

    // Keep the input controls within reach even as the transcript grows.
    // In accessibility sizes they join the scroll content to leave room for text.
    private func column(showStage: Bool) -> some View {
        GeometryReader { bounds in
            let compact = bounds.size.height < (showStage ? 680 : 470)
            let inset: CGFloat = bounds.size.width < 370 ? 16 : bounds.size.width > 600 ? 40 : 24
            let inlineActions = size.isAccessibilitySize || (!showStage && bounds.size.height > 540)
            VStack(spacing: 0) {
                GeometryReader { viewport in
                    ScrollViewReader { scroll in
                        ScrollView {
                            VStack(spacing: 0) {
                                if showStage {
                                    let available = viewport.size.height
                                    stage(height: max(min(available * 0.56, 320), available - detailsHeight),
                                          expandable: true)
                                        .id("stage")
                                }
                                VStack(spacing: 0) {
                                    player
                                    Divider()
                                    transcript
                                    if inlineActions { actions(compact: false) }
                                }
                                .padding(.horizontal, inset)
                                .frame(maxWidth: 660)
                                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { detailsHeight = $0 }
                            }
                            .frame(maxWidth: .infinity, minHeight: viewport.size.height,
                                   alignment: showStage ? .top : .center)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .onChange(of: sentence) { _, _ in
                            if showStage { scroll.scrollTo("stage", anchor: .top) }
                        }
                    }
                }
                if !inlineActions {
                    actions(compact: compact).padding(.horizontal, inset).frame(maxWidth: 520)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Wordmark()
            Spacer(minLength: 0)
            iconButton(readSentences ? "speaker.wave.2.fill" : "speaker.slash.fill",
                       readSentences ? "Mute playback" : "Enable voice playback") {
                readSentences.toggle()
                if !readSentences { audio.stop() }
                else if playing { readSentence() }
            }
            iconButton("info.circle", "About Awaaz and example phrases") { present(.info) }
        }
    }

    private func iconButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size.isAccessibilitySize ? 24 : 18, weight: .medium))
                .frame(width: 44, height: 44)
                .background(Palette.paper.opacity(0.82), in: Circle())
                .contentShape(Rectangle())
        }.buttonStyle(PressureStyle()).accessibilityLabel(label).help(label)
    }

    private var transcript: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !history.isEmpty {
                DisclosureGroup("Earlier messages") {
                    ForEach(history.indices, id: \.self) { i in
                        Text(history[i]).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    }
                }.font(.subheadline).frame(minHeight: 44)
            }
            HStack(spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        origin
                        Text("·").accessibilityHidden(true)
                        languageLabel
                    }.fixedSize()
                    VStack(alignment: .leading, spacing: 4) {
                        origin
                        languageLabel
                    }
                }.font(.subheadline.weight(.medium))
                Spacer(minLength: 0)
                if !example || !replies.isEmpty || !history.isEmpty {
                    iconButton("trash", "Clear conversation") {
                        playing = false
                        audio.stop()
                        confirmingClear = true
                    }
                    .alert("Clear this conversation?", isPresented: $confirmingClear) {
                        Button("Clear conversation", role: .destructive, action: clearConversation)
                            .accessibilityIdentifier("confirm.clear")
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("All messages and replies will be removed.")
                    }
                }
                iconButton("square.and.pencil", "Edit sentence") { present(.edit) }
            }.foregroundStyle(Palette.subtle)
            Text(sentence).font(.system(.title, design: .rounded, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                .accessibilityIdentifier("conversation.message")
            if language != "en" && language != "zxx" {
                Text(phrase.text).font(.title3).foregroundStyle(Palette.subtle)
                    .textSelection(.enabled).accessibilityIdentifier("conversation.translation")
            }
            if example && replies.isEmpty {
                sample
            } else {
                Text("Indian Sign Language · " + phrase.summary)
                    .font(.subheadline).foregroundStyle(Palette.subtle).padding(.top, 6)
            }
            if !audio.status.isEmpty && !audio.active {
                Text(audio.status).font(.subheadline).foregroundStyle(Palette.subtle)
            }
            ForEach(replies) { message in
                Divider().padding(.vertical, 10)
                Text(message.text).font(.title3.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .trailing).textSelection(.enabled)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
    }

    private var origin: some View {
        Text(example ? "Example" : source).foregroundStyle(Palette.teal)
    }

    private var languageLabel: some View {
        Text(Languages.name(language)).accessibilityIdentifier("conversation.language")
    }

    private var sample: some View {
        Button {
            guard let water = Phrase.translate("I need water") else { return }
            audio.stop()
            playing = false
            accept(water, water.text, "Offline example", "en")
            startAfterDismiss = false
            if !reduced { playFromStart() }
        } label: {
            HStack(spacing: 6) {
                Text("Try “I need water”")
                Image(systemName: "arrow.right.circle.fill").accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.teal)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressureStyle()).accessibilityIdentifier("home.sample")
    }

    private var motion: some View {
        let displayTime = preview ? 0.42 * phrase.cues[0].duration / phrase.duration : progress
        let (cue, _, previous) = phrase.position(at: displayTime)
        return SigningCharacter(cue: cue, previous: previous,
                                elapsed: displayTime * phrase.duration - cue.start,
                                playbackTime: progress * phrase.duration)
    }

    private func stage(height: CGFloat, expandable: Bool) -> some View {
        VStack(spacing: 8) {
            if !expanded || !expandable {
                header.padding(.horizontal, 20).padding(.top, 8)
            }
            // Match the signing canvas so the torso always meets the stage edge.
            motion
                .aspectRatio(704.0 / 748.0, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .background { SignBackdrop().ignoresSafeArea(edges: .horizontal) }
                .overlay(alignment: .bottomTrailing) {
                    if expandable {
                        iconButton(expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                                   expanded ? "Shrink player" : "Expand player") {
                            expanded.toggle()
                        }.padding(16)
                    }
                }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(Palette.sky.ignoresSafeArea())
    }

    private var player: some View {
        VStack(spacing: 8) {
            let cue = phrase.position(at: progress).cue
            caption(cue)
                .font(.headline).multilineTextAlignment(.center)
                .foregroundStyle(Palette.teal)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 34)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(cueDescription(cue))
                .accessibilityIdentifier("conversation.cue")
            playback
        }
        .padding(.vertical, 12)
    }

    private func cueDescription(_ cue: Phrase.Cue) -> String {
        switch cue.motion {
        case .letter(let letter, let index, let count):
            return "Fingerspelling \(cue.label), \(letter), letter \(index) of \(count)"
        case .text: return "\(cue.label), text only"
        case .sign: return "Mira signing \(cue.label)"
        }
    }

    private func cueTitle(_ cue: Phrase.Cue) -> String {
        cue.label.prefix(1).uppercased() + cue.label.dropFirst()
    }

    @ViewBuilder private func caption(_ cue: Phrase.Cue) -> some View {
        switch cue.motion {
        case .letter(let letter, let index, let count):
            HStack(spacing: 10) {
                Text(String(letter)).font(.title3.bold())
                Text(cue.label).lineLimit(2).truncationMode(.middle)
                Text("\(index)/\(count)").font(.caption.monospacedDigit()).foregroundStyle(Palette.subtle)
            }
        case .text: Text("\(cue.label) · Text only")
        case .sign:
            if (2...4).contains(phrase.cues.count), phrase.cues.allSatisfy({ if case .sign = $0.motion { return true }; return false }) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        ForEach(phrase.cues.indices, id: \.self) { index in
                            let item = phrase.cues[index]
                            let active = item.start == cue.start
                            Text(cueTitle(item))
                                .foregroundStyle(active ? Palette.teal : Palette.subtle)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(active ? Palette.mist : Color.clear, in: Capsule())
                        }
                    }
                    .fixedSize()
                    .animation(reduced ? nil : .easeOut(duration: 0.16), value: cue.start)
                    Text(cueTitle(cue))
                }
            } else {
                Text(cueTitle(cue))
            }
        }
    }

    private var playback: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            HStack(spacing: 8) {
                playButton
                seek
            }
            HStack(spacing: 8) {
                timeRemaining
                if size.isAccessibilitySize { Spacer(minLength: 0) }
                speedButton
            }
        }.foregroundStyle(Palette.teal)
    }

    private var playButton: some View {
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
                .font(.system(size: size.isAccessibilitySize ? 28 : 20, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .animation(reduced ? nil : .smooth(duration: 0.18), value: playing)
                .frame(width: 44, height: 44).contentShape(Circle())
        }.buttonStyle(PressureStyle()).keyboardShortcut(.space, modifiers: [])
        .accessibilityLabel(playing ? "Pause" : (progress >= 1 ? "Replay" : "Play"))
    }

    private var seek: some View {
        Slider(value: Binding(get: { progress }, set: { playing = false; preview = false; audio.stop(); progress = $0 }), in: 0...1)
            .frame(minHeight: 44)
            .accessibilityLabel("Playback position")
            .accessibilityValue("\(Int(progress * 100)) percent")
    }

    private var timeRemaining: some View {
        let remaining = Int(ceil(max(audio.remaining, phrase.duration * (1 - progress) / speed)))
        return Text(String(format: "%d:%02d", remaining / 60, remaining % 60))
            .font(.footnote.monospacedDigit()).foregroundStyle(Palette.subtle)
            .fixedSize().accessibilityLabel("\(remaining) seconds remaining")
    }

    private var speedButton: some View {
        Button {
            speed = speed == 1 ? 0.75 : (speed == 0.75 ? 0.5 : 1)
            audio.changeSpeed(speed, at: speechParts[speechIndex].local(progress))
        } label: {
            Text(speed == 1 ? "1×" : (speed == 0.5 ? "0.5×" : "0.75×"))
                .font(.subheadline.weight(.semibold)).fixedSize()
                .padding(.horizontal, 10).frame(minWidth: 52, minHeight: 44)
                .contentTransition(.numericText()).animation(reduced ? nil : .snappy, value: speed)
                .background(Palette.tint, in: Capsule())
        }
        .buttonStyle(PressureStyle())
        .sensoryFeedback(.selection, trigger: speed)
        .accessibilityHint("Cycles between normal, three-quarter and half speed.")
        .accessibilityLabel("Change speed")
        .accessibilityValue("\(speed.formatted()) times")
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

    private func actions(compact: Bool) -> some View {
        let stacked = size.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            action("Type", "keyboard", .type, compact)
            action("Speak", "mic.fill", .speak, compact)
            action("Sign", "hand.raised.fill", .reply, compact)
        }
        .padding(.top, compact ? 4 : 12)
        .padding(.bottom, compact ? 6 : 16)
    }

    private func action(_ title: String, _ icon: String, _ item: Dialog, _ compact: Bool) -> some View {
        let stacked = size.isAccessibilitySize
        let primary = item == .speak
        let diameter: CGFloat = compact ? 52 : 68
        let layout = stacked ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 8))
        return Button { present(item) } label: {
            layout {
                Image(systemName: icon)
                    .font(.system(size: compact ? 23 : 28, weight: .medium))
                    .foregroundStyle(primary ? Color.white : Palette.teal)
                    .frame(width: diameter, height: diameter)
                    .background(primary ? Palette.solid : Palette.tint, in: Circle())
                    .accessibilityHidden(true)
                Text(title).font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, alignment: stacked ? .leading : .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressureStyle())
        .accessibilityHint(item == .reply ? "Opens sign and text replies." :
                           item == .speak ? "Choose a spoken language or try the voice demo." : "Enter a sentence to sign.")
        .accessibilityIdentifier("home." + item.rawValue)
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
