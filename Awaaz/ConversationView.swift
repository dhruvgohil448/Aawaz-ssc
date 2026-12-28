import SwiftUI

private enum Dialog: String, Identifiable {
    case type, speak, info, reply
    var id: String { rawValue }
}

struct ConversationView: View {
    let restart: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase
    @StateObject private var languages = LanguageSettings()
    @StateObject private var audio = ReadAloud()
    @State private var language = "en"
    @State private var hasVoice = true
    @AppStorage("readSentences") private var readSentences = true
    @State private var recording: Data?
    @State private var startAfterDismiss = false
    @State private var phrase = Phrase.all[0]
    @State private var sentence = Phrase.all[0].text
    @State private var source = "English"
    @State private var progress = 0.0
    @State private var speed = 1.0
    @State private var playing = false
    @State private var expanded = false
    @State private var dialog: Dialog?
    @State private var returnToIntro = false

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 730 && geo.size.width > geo.size.height && !size.isAccessibilitySize
            let margin: CGFloat = geo.size.width >= 650 ? 32 : 19
            // A portrait display can reserve a whole edge for status items
            // clustered at the top. Keep the camera clear in the header only.
            let side = geo.size.height > geo.size.width ? geo.safeAreaInsets.trailing : 0
            let pinHeader = side > 0 && !expanded
            let headerHeight: CGFloat = pinHeader ? 56 : 0
            let contentWidth = geo.size.width + side - 2 * margin
            ScrollView {
                VStack(spacing: 12) {
                    if !expanded && !pinHeader { header }
                    if expanded {
                        stage(height: max(185, geo.size.height - 82), controlInset: side)
                        playback
                    } else if wide {
                        HStack(spacing: 28) {
                            VStack(spacing: 8) {
                                stage(height: max(224, min(620, geo.size.height - 156)))
                                playback
                            }
                            VStack(spacing: 22) {
                                transcript
                                buttons
                            }
                            .frame(width: min(374, geo.size.width * 0.375))
                        }
                    } else {
                        transcript
                        VStack(spacing: 8) {
                            stage(height: max(190, min(geo.size.height - 405, contentWidth, 620)))
                            playback
                        }
                        buttons
                    }
                }
                .frame(maxWidth: expanded ? .infinity : (wide ? 1120 : 660))
                .padding(.horizontal, margin).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: geo.size.height - headerHeight, alignment: .center)
            }
            .scrollBounceBehavior(.basedOnSize)
            .padding(.top, headerHeight)
            .overlay(alignment: .top) {
                if pinHeader { header.padding(.horizontal, margin).padding(.top, 12).padding(.trailing, side) }
            }
            .ignoresSafeArea(.container, edges: side > 0 ? .trailing : [])
            #if os(iOS)
            .statusBarHidden(side > 0)
            #endif
        }
        .background(LinearGradient(colors: [Color(rgb: 0xF6F4FF), Palette.paper],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .sheet(item: $dialog, onDismiss: {
            if returnToIntro { restart() }
            else if startAfterDismiss {
                startAfterDismiss = false
                if phase == .active && !reduced { playFromStart() }
            }
        }) { item in
            Group {
                if item == .reply {
                    ReplyView(sentence: sentence, phrase: phrase)
                } else {
                    InputView(initial: item == .info ? .about : (item == .type ? .type : .speech),
                              sentence: sentence, submit: accept) {
                        returnToIntro = true
                        dialog = nil
                    }
                }
            }
            .environmentObject(languages)
            .tint(Palette.violet)
            .buttonStyle(.plain)
            .preferredColorScheme(.light)
        }
        .background {
            if playing {
                PlaybackClock { delta in
                    guard playing else { return }
                    progress = min(1, progress + delta * speed / phrase.duration)
                    if progress >= 1 { playing = false }
                }
            }
        }
        .onChange(of: phase) { _, value in
            if value != .active { playing = false; audio.stop() }
            else { hasVoice = ReadAloud.voice(language) != nil }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            BrandIcon(side: 38)
            Text("Awaaz").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            CircleControl(icon: "info.circle", name: "About Awaaz and example phrases") { present(.info) }
        }
    }

    private var transcript: some View {
        Button { present(.type) } label: {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Label(language == "en" ? source : Languages.name(language), systemImage: source == "Typed text" ? "textformat" : "waveform")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.violet)
                    Spacer()
                    Image(systemName: "square.and.pencil").foregroundStyle(Palette.subtle)
                }
                Text(sentence).font(.title2.weight(.semibold)).lineLimit(4)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if language != "en" {
                    Text(phrase.text).foregroundStyle(Palette.subtle).lineLimit(3).multilineTextAlignment(.leading)
                }
            }
            .padding(18).frame(maxWidth: .infinity, minHeight: 98, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: Palette.ink.opacity(0.045), radius: 6, y: 2)
        }
        .accessibilityLabel("Edit \(source), \(sentence)")
    }

    @ViewBuilder private var motion: some View {
        let (cue, frame, previous) = phrase.position(at: progress)
        switch cue.motion {
        case .illustration:
            ArtworkView(name: Media.frame(frame))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Illustrative gesture for \(cue.label)")
        default:
            SigningCharacter(cue: cue, previous: previous,
                             elapsed: progress * phrase.duration - cue.start,
                             playbackTime: progress * phrase.duration)
                .overlay(alignment: .bottom) {
                    caption(cue).font(.subheadline.bold()).lineLimit(1)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(.white.opacity(0.94), in: Capsule())
                        .padding(.horizontal, 16).padding(.bottom, 8)
                }
        }
    }

    @ViewBuilder private func caption(_ cue: Phrase.Cue) -> some View {
        switch cue.motion {
        case .letter(let letter, let index, let count):
            HStack(spacing: 9) {
                Text(String(letter)).foregroundStyle(Palette.violet)
                Text(cue.label).truncationMode(.middle)
                Text("\(index)/\(count)").font(.caption.monospacedDigit()).foregroundStyle(Palette.subtle)
            }.accessibilityElement(children: .combine)
        case .text: Text("\(cue.label) · Text only")
        default: Text(cue.label.uppercased()).minimumScaleFactor(0.65)
        }
    }

    private var stageTitle: String {
        switch phrase.position(at: progress).cue.motion {
        case .letter: return "Fingerspelling"
        case .text: return "Transcript"
        default: return "ISL animation"
        }
    }

    private func stage(height: CGFloat, controlInset: CGFloat = 0) -> some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(rgb: 0xE1D9FF), Color(rgb: 0xF0EBFF)],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(.white.opacity(0.24)).scaleEffect(0.96)
                .offset(y: height * 0.21)
            motion
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(alignment: .topLeading) {
            Text(stageTitle).font(.caption.bold()).padding(.horizontal, 11).padding(.vertical, 7)
                .background(.white.opacity(0.78), in: Capsule()).padding(14)
        }
        .overlay(alignment: .topTrailing) {
            CircleControl(icon: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                          name: expanded ? "Shrink player" : "Expand player") {
                withAnimation(reduced ? nil : .easeInOut(duration: 0.2)) { expanded.toggle() }
            }.padding(9).padding(.trailing, controlInset)
        }
    }

    private var playback: some View {
        HStack(spacing: 10) {
            Button {
                if playing {
                    playing = false
                    audio.pause()
                } else if progress == 0 || progress >= 1 {
                    playFromStart()
                } else {
                    playing = true
                    audio.resume()
                }
            } label: {
                Image(systemName: playing ? "pause.fill" : (progress >= 1 ? "arrow.counterclockwise" : "play.fill"))
                    .font(.headline).frame(width: 46, height: 46).background(Palette.lilac, in: Circle())
            }.accessibilityLabel(playing ? "Pause" : (progress >= 1 ? "Replay" : "Play"))
            Slider(value: Binding(get: { progress }, set: { playing = false; audio.stop(); progress = $0 }), in: 0...1)
                .accessibilityLabel("Playback position")
                .accessibilityValue("\(Int(progress * 100)) percent")
            let remaining = Int(ceil(phrase.duration * (1 - progress)))
            Text(String(format: "%d:%02d", remaining / 60, remaining % 60))
                .font(.system(size: 13, design: .monospaced)).foregroundStyle(Palette.subtle)
            Button {
                speed = speed == 1 ? 0.5 : (speed == 0.5 ? 0.75 : 1)
            } label: {
                Text(speed == 1 ? "1×" : (speed == 0.5 ? "0.5×" : "0.75×"))
                    .font(.system(size: 14, weight: .bold)).frame(width: 52, height: 44)
                    .background(Palette.lilac, in: RoundedRectangle(cornerRadius: 15))
            }
            .accessibilityLabel("Change speed")
            .accessibilityValue("\(speed.formatted()) times")
        }.foregroundStyle(Palette.violet)
    }

    private var canReadOriginal: Bool {
        recording != nil || hasVoice || (languages.online != nil && OnlineLanguages.voices.contains(language))
    }

    private func readSentence() {
        if canReadOriginal {
            audio.speak(sentence, code: language, online: languages.online, slow: speed < 1, recording: recording)
        } else {
            audio.speak(phrase.text, code: "en", online: nil, slow: speed < 1)
        }
    }

    private func playFromStart() {
        progress = 0
        playing = true
        if readSentences { readSentence() }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            Pair {
                Button { present(.type) } label: { Label("Type", systemImage: "keyboard") }
                    .buttonStyle(ActionStyle(filled: false))
            } second: {
                Button { present(.speak) } label: {
                    Label(Media.isSimulator ? "Voice demo" : "Speak", systemImage: "mic.fill")
                }.buttonStyle(ActionStyle())
            }
            HStack {
                Button {
                    if audio.active { audio.stop() }
                    else { readSentence() }
                } label: {
                    Label(audio.active ? "Stop" : (canReadOriginal ? "Listen" : "Listen in English"), systemImage: audio.active ? "stop.fill" : "speaker.wave.2")
                        .font(.headline).foregroundStyle(Palette.violet).frame(minHeight: 40)
                }
                Spacer()
                Toggle("Auto-read", isOn: $readSentences).toggleStyle(.switch).fixedSize()
                    .onChange(of: readSentences) { _, on in
                        if on && playing { readSentence() }
                        else if !on { audio.stop() }
                    }
            }
            if !canReadOriginal {
                Text("Using English because there’s no matching voice for " + Languages.name(language) + ".")
                    .font(.caption).foregroundStyle(Palette.subtle)
            }
            if !audio.status.isEmpty {
                Text(audio.status).font(.caption).foregroundStyle(Palette.subtle)
            }
            Button { present(.reply) } label: { Label("Reply in ISL", systemImage: "ellipsis.bubble") }
                .buttonStyle(ActionStyle(filled: false, height: 46))
            Text(phrase.summary + " · Approximate ISL")
                .font(.caption).foregroundStyle(Palette.subtle).multilineTextAlignment(.center)
        }
    }

    private func present(_ item: Dialog) {
        playing = false
        audio.stop()
        dialog = item
    }

    private func accept(_ phrase: Phrase, _ words: String, _ source: String, _ language: String, _ recording: Data?) {
        self.phrase = phrase
        self.sentence = words
        self.source = source
        self.language = language
        hasVoice = ReadAloud.voice(language) != nil
        self.recording = recording
        progress = 0
        startAfterDismiss = true
        dialog = nil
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
