import SwiftUI
import ImageIO

extension Color {
    init(rgb value: Int) {
        self.init(.sRGB, red: Double(value >> 16 & 255) / 255,
                  green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}

enum Palette {
    static let ink = Color(rgb: 0x231C37)
    static let subtle = Color(rgb: 0x665D78)
    static let violet = Color(rgb: 0x6240D9)
    static let lilac = Color(rgb: 0xEEE9FF)
    static let paper = Color(rgb: 0xFBFAFF)
    static let primary = LinearGradient(colors: [Color(rgb: 0x7451EE), Color(rgb: 0x6135D9)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct ActionStyle: ButtonStyle {
    var filled = true
    var height: CGFloat = 54
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(filled ? Color.white : Palette.violet)
            .padding(.horizontal, 7).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: height)
            .background {
                if filled { Palette.primary } else { Palette.lilac }
            }
            .clipShape(RoundedRectangle(cornerRadius: min(height * 0.34, 20), style: .continuous))
            .shadow(color: Palette.violet.opacity(filled ? 0.18 : 0), radius: 7, y: 5)
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.74 : 1)
            .contentShape(Rectangle())
    }
}

struct CircleControl: View {
    let icon: String
    let name: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 19, weight: .medium))
                .foregroundStyle(Palette.ink)
                .frame(width: 40, height: 40).background(.white.opacity(0.85), in: Circle())
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(name)
    }
}

struct ChoiceGrid: View {
    let choices: [String]
    let select: (String) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: size.isAccessibilitySize ? 1 : 2), spacing: 8) {
            ForEach(choices, id: \.self) { choice in
                Button { select(choice) } label: {
                    Text(choice).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                        .foregroundStyle(Palette.violet).padding(8)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.violet.opacity(0.16)))
                }.buttonStyle(.plain)
            }
        }
    }
}

struct Panel<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                HStack(spacing: 12) {
                    Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    CircleControl(icon: "xmark", name: "Close") { dismiss() }
                }
                content
            }
            .frame(maxWidth: 530, alignment: .leading)
            .padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 26)
            .frame(maxWidth: .infinity)
        }

        .background(Palette.paper.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        #if os(macOS)
        .frame(width: 530, height: 535)
        #else
        .scrollDismissesKeyboard(.interactively)
        .presentationCornerRadius(30)
        .presentationDragIndicator(.visible)
        .presentationDetents([.large])
        #endif
    }
}

struct Pair<First: View, Second: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    let first: First
    let second: Second

    init(@ViewBuilder first: () -> First, @ViewBuilder second: () -> Second) {
        self.first = first()
        self.second = second()
    }
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            first
            second
        }
    }
}

// Keep just a short window of decoded frames in memory. All assets are local.
enum Artwork {
    static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 12
        cache.totalCostLimit = 26 * 1024 * 1024
        return cache
    }()
    static func image(_ name: String) -> CGImage? {
        if let hit = cache.object(forKey: name as NSString) { return hit }
        guard let url = Media.url(name, "webp"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        cache.setObject(image, forKey: name as NSString, cost: image.bytesPerRow * image.height)
        return image
    }
}

struct ArtworkView: View {
    let name: String
    var body: some View {
        if let picture = Artwork.image(name) {
            Image(decorative: picture, scale: 1, orientation: .up).resizable().scaledToFit()
        } else {
            Image(systemName: "hand.wave.fill").resizable().scaledToFit().padding(40)
                .foregroundStyle(Palette.violet).accessibilityLabel("Preview unavailable")
        }
    }
}

struct BrandIcon: View {
    let side: CGFloat
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(rgb: 0x9A7BFF), Color(rgb: 0x7952F4), Color(rgb: 0x5027D8)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            ArtworkView(name: "palm").padding(side * 0.02)
            Path { path in
                func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * side / 100, y: y * side / 100) }
                path.move(to: p(66, 19))
                path.addQuadCurve(to: p(80, 38), control: p(79, 25))
                path.move(to: p(73, 11))
                path.addQuadCurve(to: p(90, 33), control: p(88, 18))
                path.move(to: p(13, 62))
                path.addQuadCurve(to: p(32, 82), control: p(17, 77))
            }.stroke(.white, style: StrokeStyle(lineWidth: side * 0.034, lineCap: .round))
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.26, style: .continuous))
        .shadow(color: Palette.violet.opacity(0.23), radius: side * 0.09, y: side * 0.08)
        .accessibilityHidden(true)
    }
}
