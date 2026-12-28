import SwiftUI

// The character uses the original illustrated head and collar. All arm and hand
// geometry is drawn from joint coordinates, with no reference footage at runtime.
struct SigningCharacter: View {
    let cue: Phrase.Cue
    let previous: Phrase.Cue?
    let elapsed: Double
    var playbackTime: Double = 0
    var captionSpace: CGFloat = 39
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Canvas { context, size in
            // Reserve space for the label even on the compact phone layout.
            let height = max(1, size.height - captionSpace)
            let scale = min(size.width / 704, height / 748)
            context.translateBy(x: (size.width - scale * 704) / 2, y: (height - scale * 748) / 2)
            context.scaleBy(x: scale, y: scale)
            let pose = MotionTrack.sample(cue, at: elapsed, previous: previous).map {
                Joint(point: CGPoint(x: $0.x, y: $0.y), depth: $0.z)
            }
            var painter = Painter(context: context)
            painter.draw(pose, blinkTime: reduced ? 0 : playbackTime.truncatingRemainder(dividingBy: 3.9))
        }
        .accessibilityHidden(true)
    }
}

private struct Joint {
    var point: CGPoint
    var depth: CGFloat
    var x: CGFloat { point.x }
    var y: CGFloat { point.y }

    func toward(_ next: Joint, _ t: CGFloat) -> Joint {
        Joint(point: CGPoint(x: x + (next.x - x) * t, y: y + (next.y - y) * t),
              depth: depth + (next.depth - depth) * t)
    }
}

private struct Painter {
    var context: GraphicsContext
    private let skin = Color(rgb: 0xEA9F7A)
    private let shade = Color(rgb: 0xA85840)
    private let sleeve = [0x5144A6, 0x796AD8, 0x958AE9, 0xB2A6F9]
    private let cuff = [0x7C6AC7, 0xA897F0, 0xCDC3FF]
    private let palm = [0xCC7753, 0xE4936D, 0xEFA881, 0xF9BD97]

    mutating func draw(_ joints: [Joint], blinkTime: Double) {
        guard let artwork = Artwork.image(Media.frame(91)) else { return }
        let image = Image(decorative: artwork, scale: 1, orientation: .up)
        let rect = CGRect(x: 0, y: 0, width: 704, height: 704)
        guard joints.count == 44 else {
            context.draw(image, in: rect.offsetBy(dx: 0, dy: 108))
            return
        }
        let arms = [Array(joints.prefix(22)), Array(joints.suffix(22))]
        for (index, arm) in arms.enumerated() {
            let shoulder = CGPoint(x: index == 0 ? 237 : 467, y: 466)
            tube(shoulder, arm[0].point, width: 91, colors: sleeve)
        }
        var sweater = Path()
        sweater.move(to: CGPoint(x: 216, y: 445))
        sweater.addQuadCurve(to: CGPoint(x: 251, y: 424), control: CGPoint(x: 217, y: 423))
        sweater.addQuadCurve(to: CGPoint(x: 453, y: 424), control: CGPoint(x: 352, y: 396))
        sweater.addQuadCurve(to: CGPoint(x: 488, y: 445), control: CGPoint(x: 487, y: 423))
        sweater.addCurve(to: CGPoint(x: 479, y: 1100), control1: CGPoint(x: 486, y: 519),
                         control2: CGPoint(x: 500, y: 670))
        sweater.addLine(to: CGPoint(x: 225, y: 1100))
        sweater.addCurve(to: CGPoint(x: 216, y: 445), control1: CGPoint(x: 204, y: 664),
                         control2: CGPoint(x: 220, y: 532))
        context.fill(sweater, with: .radialGradient(
            Gradient(colors: [Color(rgb: 0x968BEF), Color(rgb: 0x7668D2), Color(rgb: 0x5142AA)]),
            center: CGPoint(x: 356, y: 455), startRadius: 12, endRadius: 364))

        // The head and neckline end above the hands in the original neutral frame.
        var portrait = context
        var neckline = Path()
        neckline.addLines([CGPoint(x: 195, y: 0), CGPoint(x: 509, y: 0),
                           CGPoint(x: 509, y: 399), CGPoint(x: 423, y: 414)])
        neckline.addQuadCurve(to: CGPoint(x: 281, y: 414), control: CGPoint(x: 352, y: 454))
        neckline.addLine(to: CGPoint(x: 195, y: 399))
        neckline.closeSubpath()
        portrait.clip(to: neckline)
        portrait.draw(image, in: rect)

        // Blink with the original artist's eyelids, driven by playback time so
        // pausing and seeking always produce the same expression.
        if (2.9..<3.08).contains(blinkTime) {
            let frame = (2.95..<3.03).contains(blinkTime) ? 42 : 43
            if let blink = Artwork.image(Media.frame(frame)) {
                portrait.clip(to: Path(CGRect(x: 253, y: 229, width: 199, height: 72)))
                portrait.draw(Image(decorative: blink, scale: 1, orientation: .up), in: rect)
            }
        }

        let ordered = arms.sorted { $0[1].depth > $1[1].depth }
        for arm in ordered {
            let elbow = arm[0], wrist = arm[1]
            let distance = max(1, hypot(wrist.x - elbow.x, wrist.y - elbow.y))
            let end = wrist.toward(elbow, min(0.5, 30 / distance))
            tube(elbow.point, end.point, width: 87, colors: sleeve)
            tube(end.point, wrist.point, width: 68, colors: cuff)
            for n in 1...3 {
                let p = end.toward(wrist, CGFloat(n) / 4)
                let vx = (wrist.y - elbow.y) / distance * 30
                let vy = (elbow.x - wrist.x) / distance * 30
                line([CGPoint(x: p.x-vx, y: p.y-vy), CGPoint(x: p.x+vx, y: p.y+vy)],
                     width: 2, color: .white.opacity(0.16))
            }
        }
        for arm in ordered { hand(Array(arm.dropFirst())) }
    }

    // Shade across the limb rather than along it, so bent sleeves stay rounded.
    private mutating func tube(_ a: CGPoint, _ b: CGPoint, width: CGFloat, colors: [Int]) {
        let length = max(1, hypot(a.x - b.x, a.y - b.y))
        var dx = (b.y - a.y) * width / (2 * length)
        var dy = (a.x - b.x) * width / (2 * length)
        if dy > 0 { dx = -dx; dy = -dy }
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        let gradient = Gradient(colors: colors.map { Color(rgb: $0) })
        context.stroke(path, with: .linearGradient(gradient, startPoint: CGPoint(x: a.x-dx, y: a.y-dy),
                                                   endPoint: CGPoint(x: a.x+dx, y: a.y+dy)), style: style)
    }

    private mutating func line(_ points: [CGPoint], width: CGFloat, color: Color) {
        var path = Path()
        path.addLines(points)
        context.stroke(path, with: .color(color),
                       style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private mutating func hand(_ hand: [Joint]) {
        let wrist = hand[0]
        // Projected palm length shrinks when a finger points towards the viewer.
        // Include depth to keep the apparent width stable as the wrist turns.
        let projected = hypot(hand[9].x - wrist.x, hand[9].y - wrist.y)
        let size = min(1.18, max(0.92, hypot(projected, hand[9].depth - wrist.depth) / 77))
        // Group by depth so curled fingers can pass behind the palm.
        let depth = [5,9,13,17].map { hand[$0].depth }.reduce(0,+) / 4
        let order = [1,5,9,13,17].sorted { hand[$0+2].depth > hand[$1+2].depth }
        for base in order where hand[base+2].depth > depth + 8 {
            finger(hand, base: base, scale: size)
        }

        let middle = hand[9]
        let distance = max(1, hypot(middle.x - wrist.x, middle.y - wrist.y))
        var vx = (middle.y - wrist.y) / distance * 11 * size
        var vy = (wrist.x - middle.x) / distance * 11 * size
        if vx * (hand[1].x - wrist.x) + vy * (hand[1].y - wrist.y) < 0 {
            vx = -vx
            vy = -vy
        }
        var shape = Path()
        shape.addLines([CGPoint(x: wrist.x + vx, y: wrist.y + vy)]
                       + [1,5,9,13,17].map { hand[$0].point }
                       + [CGPoint(x: wrist.x - vx, y: wrist.y - vy)])
        shape.closeSubpath()
        let surface = shape.strokedPath(StrokeStyle(lineWidth: 24 * size, lineJoin: .round))
        let light = GraphicsContext.Shading.radialGradient(
            Gradient(colors: [Color(rgb: 0xF9BB97), skin, Color(rgb: 0xC67655)]),
            center: hand[0].toward(hand[9], 0.68).point, startRadius: 4, endRadius: 82 * size)
        context.stroke(shape, with: .color(shade.opacity(0.75)),
                       style: StrokeStyle(lineWidth: 27 * size, lineJoin: .round))
        context.fill(shape, with: light)
        context.fill(surface, with: light)
        for base in order where hand[base+2].depth <= depth + 8 {
            finger(hand, base: base, scale: size)
        }
    }

    private mutating func finger(_ hand: [Joint], base: Int, scale: CGFloat) {
        let points = hand[base...base+3].map(\.point)
        let width: CGFloat = (base == 1 ? 21 : base == 17 ? 13 : 15.5) * scale
        line(points, width: width + 2.7, color: shade.opacity(0.93))
        line(points, width: width, color: skin)
        for j in 0..<3 {
            tube(points[j], points[j+1], width: width * (1 - 0.055 * CGFloat(j)), colors: palm)
        }
    }
}
