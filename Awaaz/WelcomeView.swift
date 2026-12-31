import SwiftUI

struct WelcomeView: View {
    let finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    #if DEBUG
    @State private var page = min(2, max(0, UserDefaults.standard.integer(forKey: "PreviewPage")))
    #else
    @State private var page = 0
    #endif
    @State private var beat = 0
    private let titles = ["A hello gets lost", "Meet Mira", "A voice for your signs"]
    private let details = [
        "One person speaks. The other signs. Without a shared language, how do they understand each other?",
        "Speak or type a message. Mira signs it in Indian Sign Language while the words stay in view.",
        "Sign back with the camera or try a demo. Awaaz will ask for microphone and speech access for spoken messages. Recording starts when you tap the mic."
    ]
    @Environment(\.dynamicTypeSize) private var size
    @AccessibilityFocusState private var headingFocused: Bool

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 620 && geo.size.width > geo.size.height && !size.isAccessibilitySize
            let compact = geo.size.height < 700
            let divided = geo.hasActiveDivision
            if wide || divided {
                ConversationPanes(divided: divided) {
                    illustration
                        .frame(maxWidth: 540, maxHeight: 500)
                        .padding(16)
                } controls: {
                    GeometryReader { pane in
                        ScrollView {
                            VStack(spacing: compact ? 12 : 22) {
                                navigation
                                Spacer(minLength: 0)
                                message
                                Spacer(minLength: 0)
                                actions
                            }
                            .padding(.vertical, compact ? 8 : 28)
                            .padding(.horizontal, 16)
                            .frame(maxWidth: 470, minHeight: pane.size.height)
                            .frame(maxWidth: .infinity)
                        }.scrollBounceBehavior(.basedOnSize)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: compact ? 12 : 20) {
                        navigation
                        Spacer(minLength: 0)
                        illustration.frame(height: min(480, max(185, geo.size.height * (compact ? 0.4 : 0.45))))
                        message
                        Spacer(minLength: 4)
                        actions
                    }
                    .padding(.horizontal, geo.size.width < 355 ? 16 : 24)
                    .padding(.vertical, compact ? 8 : 16)
                    .frame(maxWidth: 600, minHeight: geo.size.height)
                    .frame(maxWidth: .infinity)
                }.scrollBounceBehavior(.basedOnSize)
            }
        }
        .background(Sky())
        .sensoryFeedback(.selection, trigger: page)
        .task(id: page) {
            if reduced { beat = 3; return }
            for i in 1...3 {
                do { try await Task.sleep(for: .milliseconds(i == 3 ? 650 : 320)) } catch { return }
                withAnimation(.spring(duration: 0.52, bounce: 0.28)) { beat = i }
            }
        }
    }

    private var navigation: some View {
        HStack {
            if page > 0 {
                CircleControl(icon: "chevron.left", name: "Back") { change(page - 1) }
            } else { Wordmark().dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
            Spacer(minLength: 0)
            if page < 2 {
                Button(action: finish) {
                    Text("Skip").font(.headline).foregroundStyle(Palette.teal)
                        .frame(minWidth: 48, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(PressureStyle())
            }
        }.frame(minHeight: 44)
    }

    private var illustration: some View {
        scene.dynamicTypeSize(...DynamicTypeSize.large)
            .id(page).transition(reduced ? .opacity : .scale(scale: 0.93).combined(with: .opacity))
            .accessibilityHidden(true)
    }

    private var message: some View {
        VStack(spacing: 12) {
            Text(titles[page]).font(.system(.largeTitle, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
            Text(details[page]).font(.body).lineSpacing(4).foregroundStyle(Palette.subtle)
        }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 410).id(page).transition(.opacity)
    }

    private var actions: some View {
        VStack(spacing: 18) {
            HStack(spacing: 6) {
                ForEach(0..<3) { index in
                    Capsule().fill(Palette.teal.opacity(index == page ? 1 : 0.24))
                        .frame(width: index == page ? 26 : 7, height: 7)
                }
            }.accessibilityElement().accessibilityLabel("Page \(page+1) of 3")
                .accessibilityIdentifier("welcome.page")
            Button {
                if page == 2 { finish() } else { change(page + 1) }
            } label: {
                HStack {
                    Text(page == 2 ? "Start a conversation" : "Continue")
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "arrow.right").accessibilityHidden(true)
                }
            }.buttonStyle(ActionStyle(height: 58)).frame(maxWidth: 400)
                .accessibilityIdentifier("welcome.next")
                .keyboardShortcut(.defaultAction)
        }
    }

    private func change(_ next: Int) {
        beat = reduced ? 3 : 0
        withAnimation(reduced ? nil : .smooth(duration: 0.38)) { page = next }
        headingFocused = true
    }

    private var scene: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Circle().fill(Palette.halo.opacity(0.48)).overlay(Circle().stroke(Palette.halo, lineWidth: 1.5))
                    .scaleEffect(beat > 0 ? 0.95 : 0.8)
                if page == 0 {
                    ArtworkView(name: "Pair").frame(maxHeight: h * 0.75)
                        .clipShape(RoundedRectangle(cornerRadius: 36)).offset(y: h * 0.08)
                    badge("waveform", "Hello?", 1).offset(x: -w * 0.22, y: -h * 0.36)
                    badge("hand.raised.fill", "?", 2).offset(x: w * 0.24, y: -h * 0.33)
                } else {
                    if page == 1 {
                        GreetingPreview()
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 46)
                                .fill(LinearGradient(colors: [Color(rgb: 0x133744), Palette.solid],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                            HandDetail().padding(.top, 24)
                            Image(systemName: "viewfinder").resizable().fontWeight(.ultraLight)
                                .foregroundStyle(.white.opacity(0.7)).padding(20)
                            if !reduced {
                                GeometryReader { bounds in
                                    Capsule().fill(.mint).frame(height: 2.5).padding(.horizontal, 30)
                                        .shadow(color: .mint, radius: 8)
                                        .offset(y: bounds.size.height * (beat < 2 ? 0.13 : 0.87))
                                        .animation(.easeInOut(duration: 0.62), value: beat >= 2)
                                        .opacity(beat == 2 ? 0.88 : 0)
                                        .animation(.easeOut(duration: 0.16), value: beat == 2)
                                }
                            }
                        }
                        .aspectRatio(0.86, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 46))
                        .shadow(color: Palette.teal.opacity(0.23), radius: 18, y: 12)
                        .rotationEffect(.degrees(reduced ? 0 : beat < 2 ? -7 : -3))
                        .padding(14)
                    }
                    badge(page == 1 ? "waveform" : "camera.fill", page == 1 ? "Hello!" : "ISL", 1)
                        .offset(x: -w * 0.32, y: -h * 0.32)
                    badge(page == 1 ? "hand.raised.fill" : "speaker.wave.2.fill", page == 1 ? "ISL" : "Hello!", 3)
                        .offset(x: w * 0.30, y: h * (page == 1 ? -0.22 : 0.34))
                }
            }.frame(width: w, height: h)
        }
    }

    private func badge(_ icon: String, _ label: String, _ threshold: Int) -> some View {
        Label(label, systemImage: icon).font(.headline).foregroundStyle(Palette.teal)
            .padding(.horizontal, 13).padding(.vertical, 11).background(Palette.surface, in: Capsule()).shadow(color: .black.opacity(0.07), radius: 10, y: 5)
            .opacity(beat >= threshold ? 1 : 0)
            .scaleEffect(reduced || beat >= threshold ? 1 : 0.5)
    }
}

struct GreetingPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var start = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1/60, paused: reduced)) { tick in
            let duration = Phrase.greeting.duration
            let t = max(0, tick.date.timeIntervalSince(start) - 0.45)
            let time = reduced ? duration * 0.42 : min(duration, t.truncatingRemainder(dividingBy: duration + 1.5))
            SigningCharacter(cue: Phrase.greeting.cues[0], previous: nil, elapsed: time, playbackTime: time)
        }.clipShape(RoundedRectangle(cornerRadius: 32))
    }
}
