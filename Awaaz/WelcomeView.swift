import SwiftUI

struct WelcomeView: View {
    let finish: () -> Void
    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var typeSize
    private let titles = ["Awaaz", "A missed greeting", "See what’s said"]
    private let descriptions = [
        "Type or speak in your language. Watch the character sign, or listen to your sentence.",
        "When one person speaks and the other uses sign language, even a simple hello can get lost.",
        "Pause or slow down a sign. Then pass the device for a reply in signs or text."
    ]

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height && geo.size.width > 650 && !typeSize.isAccessibilitySize
            let pad = geo.size.width >= 640 && geo.size.height >= 620
            let side = wide ? min(geo.size.width * 0.42, geo.size.height * 0.72, 470) :
                min(geo.size.width - 42, geo.size.height * 0.44, 540)
            ScrollView {
                VStack(spacing: 6) {
                    HStack {
                        if page > 0 {
                            Button { move(to: page - 1) } label: {
                                Image(systemName: "chevron.left").frame(width: 44, height: 44)
                            }.accessibilityLabel("Previous page").tint(Palette.ink)
                        }
                        Spacer()
                        if page < 2 {
                            Button("Skip", action: finish).font(.headline).foregroundStyle(Palette.violet).frame(minHeight: 44)
                        }
                    }.frame(minHeight: 44)
                    Spacer(minLength: 0)
                    if wide {
                        HStack(spacing: 24) {
                            WelcomeArt(page: page, side: side)
                            VStack(spacing: 20) {
                                copy(pad: pad)
                                footer
                            }
                        }.frame(maxWidth: 1040)
                    } else {
                        WelcomeArt(page: page, side: max(100, side))
                        copy(pad: pad).padding(.top, 13)
                        Spacer(minLength: 24)
                        footer
                    }
                    if wide { Spacer(minLength: 0) }
                }
                .padding(.horizontal, 22).padding(.top, pad ? 18 : 4).padding(.bottom, pad ? 34 : 14)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }.scrollBounceBehavior(.basedOnSize)
        }
        .background(LinearGradient(stops: [
            .init(color: Color(rgb: 0xEAE4FF), location: 0),
            .init(color: Color(rgb: 0xF4F0FF), location: 0.39),
            .init(color: .white, location: 0.75)
        ], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func move(to next: Int) {
        withAnimation(reduced ? nil : .easeInOut(duration: 0.25)) { page = next }
    }

    private func copy(pad: Bool) -> some View {
        VStack(spacing: 14) {
            Text(titles[page])
                .font(typeSize.isAccessibilitySize ? .largeTitle.bold() :
                        .system(size: page == 0 ? (pad ? 72 : 50) : (pad ? 44 : 32), weight: .bold))
                .tracking(-1.1).accessibilityAddTraits(.isHeader)
            Text(descriptions[page])
                .font(pad ? .title2 : .body).lineSpacing(4).foregroundStyle(Palette.subtle)
                .frame(maxWidth: pad ? 496 : 328)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .id(page)
    }

    private var footer: some View {
        VStack(spacing: 24) {
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(i == page ? Palette.violet : Color(rgb: 0xDCD6E8))
                        .frame(width: i == page ? 23 : 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Page \(page + 1) of 3")
            Button(page == 2 ? "Start translating" : "Continue") {
                if page == 2 { finish() } else { move(to: page + 1) }
            }.buttonStyle(ActionStyle(height: 58))
        }.frame(maxWidth: 430)
    }
}

private struct WelcomeArt: View {
    let page: Int
    let side: CGFloat
    @State private var start = Date()
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let width = side * (1.10 - 0.25 * CGFloat(i))
                Circle().fill(Palette.violet.opacity(i == 2 ? 0.05 : 0))
                    .overlay(Circle().stroke(Palette.violet.opacity(0.09)))
                    .frame(width: width, height: width)
                    .scaleEffect(!reduced && pulse ? 1.045 : 1)
            }
            if page == 0 {
                characters
                BrandIcon(side: side * 0.20)
                    .rotationEffect(.degrees(pulse && !reduced ? 6 : -6))
                    .offset(x: side * 0.32, y: -side * 0.32)
            } else {
                characters
                if page == 1 {
                    bubble(question: false).rotationEffect(.degrees(-9)).offset(x: -side * 0.25, y: -side * 0.38)
                    bubble(question: true).rotationEffect(.degrees(8)).offset(x: side * 0.24, y: -side * 0.40)
                } else {
                    bubble(question: false).rotationEffect(.degrees(8)).offset(x: side * 0.37, y: -side * 0.29)
                }
            }
            decoration(0.10, 0.32, 0.078, 0x9368F4)
            decoration(0.80, 0.17, 0.082, 0xFFA836).opacity(page == 0 ? 1 : 0)
            decoration(0.20, 0.78, 0.045, 0xFDAE38).opacity(page == 0 ? 1 : 0)
            decoration(0.86, 0.70, 0.058, page == 0 ? 0xA57AFB : 0xFFAD37)
            dot(0.07, 0.60, 0xF2A4BC)
            dot(0.35, 0.14, 0xBB9FFA)
            dot(0.92, 0.46, 0xA18BF6)
            dot(0.63, 0.87, 0xB198F9).opacity(page == 0 ? 1 : 0)
        }
        .frame(width: side, height: side).accessibilityHidden(true)
        .onAppear {
            guard !reduced else { return }
            withAnimation(.easeInOut(duration:1.55).repeatForever(autoreverses:true)) { pulse = true }
        }
        .onChange(of: page) { _,_ in start = Date() }
    }

    private var characters: some View {
        ZStack(alignment: .bottom) {
            Circle().fill(LinearGradient(colors: [Color(rgb: 0xE4DBFF), Color(rgb: 0xC8BCFF)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: side * 0.88, height: side * 0.88)
            if page == 0 {
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduced)) { tick in
                    let cue = Phrase.greeting.cues[0]
                    let time = max(0, tick.date.timeIntervalSince(start))
                    let cycle = time.truncatingRemainder(dividingBy: cue.duration + 1.3)
                    SigningCharacter(cue: cue, previous:nil,
                                     elapsed: reduced ? cue.duration * 0.52 : min(cycle, cue.duration),
                                     playbackTime:time, captionSpace:0)
                }.frame(width:side * 0.92, height:side * 0.96)
            } else if page == 1 {
                ArtworkView(name: "duo").frame(width: side * 1.05).offset(y: side * 0.03)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 22, paused: reduced)) { context in
                    let i = Int(context.date.timeIntervalSinceReferenceDate * 22) % 73
                    ArtworkView(name: Media.frame(reduced || i > 32 ? 0 : i))
                }.frame(width: side * 0.94, height: side * 0.94).offset(y: side * 0.07)
            }
        }
        .frame(width: side * 0.98, height: side * 0.98, alignment: .bottom).clipShape(Circle())
    }

    private func decoration(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: Int) -> some View {
        Image(systemName: "sparkle").resizable().scaledToFit().foregroundStyle(Color(rgb: color))
            .frame(width: size * side, height: size * side).offset(x: (x - 0.5) * side, y: (y - 0.5) * side)
    }
    private func dot(_ x: CGFloat, _ y: CGFloat, _ color: Int) -> some View {
        Circle().fill(Color(rgb: color)).frame(width: side * 0.023, height: side * 0.023)
            .offset(x: (x - 0.5) * side, y: (y - 0.5) * side)
    }

    private func bubble(question: Bool) -> some View {
        ZStack {
            Capsule().fill(.white)
            if question {
                Text("?").font(.system(size: side * 0.1, weight: .bold))
            } else {
                HStack(spacing: side * 0.01) {
                    ForEach([2, 4, 5, 8, 3, 1], id: \.self) { n in
                        Capsule().frame(width: side * 0.012, height: side * CGFloat(n) * 0.009)
                            .scaleEffect(y: reduced || !pulse ? 1 : (n > 4 ? 0.45 : 1.5))
                    }
                }
            }
        }.frame(width: side * 0.24, height: side * 0.17).foregroundStyle(Palette.violet)
            .shadow(color: Palette.violet.opacity(0.14), radius: 10, y: 6)
    }
}
