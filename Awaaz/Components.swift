import SwiftUI
import ImageIO

extension Color {
    init(rgb value: Int) {
        self.init(.sRGB, red: Double(value >> 16 & 255) / 255,
                  green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}

extension Color {
    init(light: Int, dark: Int) {
        #if os(macOS)
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(Color(rgb: isDark ? dark : light))
        })
        #else
        self.init(uiColor: UIColor { traits in
            UIColor(Color(rgb: traits.userInterfaceStyle == .dark ? dark : light))
        })
        #endif
    }
}

enum Palette {
    static let ink = Color(light: 0x112D36, dark: 0xF1FAF9)
    static let subtle = Color(light: 0x465F67, dark: 0xB9D0D3)
    static let teal = Color(light: 0x006D67, dark: 0x74E3D1)
    static let solid = Color(rgb: 0x006D67)
    static let mist = Color(light: 0xD8F1EC, dark: 0x1D4546)
    static let paper = Color(light: 0xF5FAFA, dark: 0x0D1B20)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1B3038)
    static let halo = Color(light: 0xFFFFFF, dark: 0x365860)
    static let primary = LinearGradient(colors: [Color(rgb: 0x00786F), Color(rgb: 0x00645F)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Only applies to controls, never to recorded motion or the seek position.
struct PressureStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.955 : 1)
            .opacity(configuration.isPressed ? 0.72 : 1)
            .animation(reduced ? nil : .snappy(duration: 0.18), value: configuration.isPressed)
    }
}

struct ActionStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    var filled = true
    var height: CGFloat = 54
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(filled ? Color.white : Palette.teal)
            .padding(.horizontal, 7).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: height)
            .background {
                if filled { Palette.primary } else { Palette.mist }
            }
            .clipShape(RoundedRectangle(cornerRadius: height / 2, style: .continuous))
            .shadow(color: Palette.teal.opacity(filled ? 0.18 : 0), radius: 7, y: 5)
            .opacity(!enabled ? 0.54 : configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.98 : 1)
            .animation(reduced ? nil : .smooth(duration: 0.18), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

struct CircleControl: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let icon: String
    let name: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 19, weight: .medium))
                .foregroundStyle(Palette.ink)
                .contentTransition(.symbolEffect(.replace))
                .animation(reduced ? nil : .smooth(duration: 0.18), value: icon)
                .frame(width: 40, height: 40).crystal(Circle(), interactive: true)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressureStyle()).accessibilityLabel(name).help(name)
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
                        .foregroundStyle(Palette.teal).padding(8)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.teal.opacity(0.16)))
                }.buttonStyle(PressureStyle())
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
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                HStack(spacing: 12) {
                    Text(title).font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    CircleControl(icon: "xmark", name: "Close") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                content
            }
            .frame(maxWidth: 530, alignment: .leading)
            .padding(.horizontal, size.isAccessibilitySize ? 14 : 20).padding(.top, 16).padding(.bottom, 26)
            .frame(maxWidth: .infinity)
        }

        .background(Palette.paper.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 530, maxWidth: 610, minHeight: 425, idealHeight: 560, maxHeight: 720)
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
        guard let url = Media.url(name, "png"),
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
                .foregroundStyle(Palette.teal).accessibilityLabel("Preview unavailable")
        }
    }
}


extension View {
    func crystal<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(ControlGlass(shape: shape, interactive: interactive))
    }
}

private struct ControlGlass<S: Shape>: ViewModifier {
    let shape: S
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.accessibilityReduceMotion) private var reduced

    @ViewBuilder func body(content: Content) -> some View {
        if solid {
            content.background(Palette.surface, in: shape)
                .overlay(shape.stroke(Palette.subtle.opacity(0.45)).allowsHitTesting(false))
        } else if #available(iOS 26, macOS 26, *) {
            content.glassEffect(interactive && !reduced ? .regular.interactive() : .regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}

struct Wordmark: View {
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "waveform.circle.fill").foregroundStyle(Palette.teal)
            Text("Awaaz")
        }.font(.system(.title2, design: .rounded, weight: .bold)).lineLimit(1).minimumScaleFactor(0.65)
    }
}

struct Sky: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(light: 0xD2F1EF, dark: 0x12383B), Color(light: 0xF6FBF8, dark: 0x0E2026), Palette.paper],
                           startPoint: .topLeading, endPoint: .bottom)
            RadialGradient(colors: [Color(light: 0xFFE3CB, dark: 0x382C32).opacity(0.85), .clear],
                           center: .trailing, startRadius: 0, endRadius: 390)
        }.ignoresSafeArea()
    }
}

extension GeometryProxy {
    var hasActiveDivision: Bool {
        #if os(iOS) && compiler(>=6.4)
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .division).contains { $0.isActive && $0.frame.intersects(CGRect(origin: .zero, size: size)) }
        }
        #endif
        return false
    }
}

/// Let the system place the two panes on opposite sides of an active fold.
/// Ordinary landscape windows use equal columns with a practical reading width.
struct ConversationPanes<Artwork: View, Controls: View>: View {
    let divided: Bool
    @ViewBuilder let artwork: () -> Artwork
    @ViewBuilder let controls: () -> Controls

    @ViewBuilder var body: some View {
        #if os(iOS) && compiler(>=6.4)
        if #available(iOS 27.1, *), divided {
            ArrangementView { artwork() } secondary: { controls() }
                .arrangementViewStyle(.split)
        } else { columns }
        #else
        columns
        #endif
    }

    private var columns: some View {
        HStack(spacing: 20) {
            artwork().frame(maxWidth: .infinity)
            controls().frame(maxWidth: .infinity)
        }.frame(maxWidth: 1180)
    }
}
