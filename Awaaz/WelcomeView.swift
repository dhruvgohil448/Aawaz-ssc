import SwiftUI

struct WelcomeView: View {
    let finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    #if DEBUG
    @State private var page = min(2, max(0, UserDefaults.standard.integer(forKey: "PreviewPage")))
    #else
    @State private var page = 0
    #endif
    private let titles = ["A shared conversation", "Meet Mira", "Reply with a sign"]
    private let details = [
        "Speak, type or sign on one device. Awaaz works offline, so your conversation stays with you.",
        "Mira signs your message in Indian Sign Language. Follow each sign, slow it down or play it again.",
        "Show a supported sign to the camera or try a demo. For speech, Awaaz asks for microphone and speech access when you start listening."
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
                } controls: {
                    GeometryReader { pane in
                        ScrollView {
                            VStack(spacing: compact ? 12 : 24) {
                                navigation
                                Spacer(minLength: 0)
                                message
                                Spacer(minLength: 0)
                                actions
                            }
                            .padding(.vertical, compact ? 8 : 32).padding(.horizontal, 20)
                            .frame(maxWidth: 520, minHeight: pane.size.height)
                            .frame(maxWidth: .infinity)
                        }.scrollBounceBehavior(.basedOnSize)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: compact ? 16 : 28) {
                        VStack(spacing: 8) {
                            navigation.padding(.horizontal, 24).padding(.top, 8)
                            illustration.frame(height: max(170, min(640, geo.size.height * (compact ? 0.36 : 0.47))))
                        }
                        .background(Palette.sky)
                        message.padding(.horizontal, 24)
                        Spacer(minLength: 0)
                        actions.padding(.horizontal, 24).padding(.bottom, 16)
                    }
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .background(alignment: .top) {
                    Palette.sky.frame(height: 1).background(Palette.sky.ignoresSafeArea(edges: .top))
                }
            }
        }
        .background(Palette.paper.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: page)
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
                }.buttonStyle(PressureStyle()).accessibilityIdentifier("Skip")
            }
        }.frame(minHeight: 44)
    }

    private var illustration: some View {
        scene.dynamicTypeSize(...DynamicTypeSize.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { SignBackdrop() }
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
        withAnimation(reduced ? nil : .smooth(duration: 0.24)) { page = next }
        headingFocused = true
    }

    private var scene: some View {
        GeometryReader { geo in
            let height = geo.size.height
            ZStack(alignment: .bottom) {
                switch page {
                case 0:
                    ArtworkView(name: "Pair")
                        .frame(maxHeight: height * 0.9)
                case 1:
                    GreetingPreview()
                        .aspectRatio(704.0 / 748.0, contentMode: .fit)
                default:
                    HandDetail()
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            Image(systemName: "viewfinder").resizable().fontWeight(.ultraLight)
                                .foregroundStyle(Palette.teal).padding(height * 0.08)
                        }
                }
            }
            .frame(width: geo.size.width, height: height, alignment: .bottom)
            .clipped()
        }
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
        }.clipped()
    }
}
