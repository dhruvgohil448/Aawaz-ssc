import SwiftUI

// Draw both arms and hands directly from the dictionary joint coordinates.
struct SigningCharacter: View {
    let cue: Phrase.Cue
    let previous: Phrase.Cue?
    let elapsed: Double
    var playbackTime: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Canvas { context, size in
            let height = max(1, size.height)
            let scale = min(size.width / 704, height / 748)
            context.translateBy(x: (size.width - scale * 704) / 2, y: (height - scale * 748) / 2)
            context.scaleBy(x: scale, y: scale)
            let sampled = MotionTrack.sample(cue, at: elapsed, previous: previous)
            let pose = (sampled.isEmpty ? MotionTrack.sample(Phrase.greeting.cues[0], at: 0, previous: nil) : sampled).map {
                Joint(point: CGPoint(x: $0.x, y: $0.y), depth: $0.z)
            }
            var painter = Painter(context: context)
            let phase = playbackTime.truncatingRemainder(dividingBy: 3.9)
            let blinkTime = max(0, min(1, (phase - 2.0) / 0.085, (2.23 - phase) / 0.13))
            let blink = blinkTime * blinkTime * (3 - 2 * blinkTime)
            var tilt = 0.0
            if case .sign("how-are-you", _) = cue.motion {
                let frame = cue.frame(at: elapsed)
                let amount = max(0, min(1, (frame - 26) / 12, (64 - frame) / 12))
                tilt = 7 * amount * amount * (3 - 2 * amount)
            }
            painter.draw(pose, blink: reduced ? 0 : blink, tilt: tilt)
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
    private let skin = Color(rgb: 0xE99561)
    private let shade = Color(rgb: 0x70351F)
    private let sleeve = [0x063842, 0x086165, 0x09827B, 0x35A49A]
    private let cuff = [0x064049, 0x0B625E, 0x26887E]
    private let palm = [0xB85D32, 0xDF8148, 0xEF995C, 0xFFC18D]

    mutating func draw(_ joints: [Joint], blink: Double, tilt: Double) {
        guard joints.count == 44, let artwork = Artwork.image("Mira") else { return }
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
            Gradient(colors: [Color(rgb: 0x15998B), Color(rgb: 0x086F6A), Color(rgb: 0x06434B)]),
            center: CGPoint(x: 356, y: 455), startRadius: 12, endRadius: 364))

        let collar = CGRect(x: 283, y: 391, width: 138, height: 67)
        context.fill(Path(ellipseIn: collar), with: .color(Color(rgb: 0x064D51)))
        tube(CGPoint(x: 352, y: 335), CGPoint(x: 352, y: 399), width: 92,
             colors: [0x964A29, 0xDF8954, 0xB76238])
        var portrait = context
        portrait.translateBy(x: 352, y: 365)
        portrait.rotate(by: .degrees(tilt))
        portrait.draw(Image(decorative: artwork, scale: 1, orientation: .up),
                      in: CGRect(x: -187, y: -350, width: 374, height: 374))

        // Eyelids share the portrait coordinate space. Leave head position
        // fixed so hand-to-face contacts survive scrubbing and speed changes.
        if blink > 0 {
            for x: CGFloat in [-40, 40] {
                let eye = CGRect(x: x-31, y: -132, width: 62, height: 40)
                var lid = portrait
                lid.clip(to: Path(roundedRect: eye, cornerRadius: 14))
                let edge = eye.minY + (eye.height - 7) * blink
                var lash = Path()
                lash.move(to: CGPoint(x: eye.minX, y: edge - 2))
                lash.addQuadCurve(to: CGPoint(x: eye.maxX, y: edge - 2),
                                  control: CGPoint(x: x, y: edge + 10))
                var upper = lash
                upper.addLine(to: CGPoint(x: eye.maxX, y: eye.minY))
                upper.addLine(to: eye.origin)
                upper.closeSubpath()
                lid.opacity = min(1, blink * 4)
                lid.fill(upper, with: .radialGradient(Gradient(colors: [Color(rgb: 0xF2A16A), Color(rgb: 0xBF6D44)]),
                    center: CGPoint(x: x, y: eye.midY), startRadius: 6, endRadius: 34))
                lid.stroke(lash, with: .color(Color(rgb: 0x411F19)), lineWidth: 3)
            }
        }
        let ordered = arms.indices.sorted { arms[$0][1].depth > arms[$1][1].depth }
        for index in ordered {
            let arm = arms[index]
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
        for index in ordered { hand(Array(arms[index].dropFirst()), right: index == 0) }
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

    mutating func hand(_ hand: [Joint], right: Bool = true) {
        let wrist = hand[0]
        // Fade dorsal detail through edge-on views. A projected cross product
        // gives opposite signs for the two hands in the frontal coordinate space.
        let cross = (hand[5].x - wrist.x) * (hand[17].y - wrist.y)
            - (hand[5].y - wrist.y) * (hand[17].x - wrist.x)
        let dorsal = min(1, max(0, (cross * (right ? 1 : -1) - 320) / 1800))
        // Projected palm length shrinks when a finger points towards the viewer.
        // Include depth to keep the apparent width stable as the wrist turns.
        let projected = hypot(hand[9].x - wrist.x, hand[9].y - wrist.y)
        let size = min(1.18, max(0.92, hypot(projected, hand[9].depth - wrist.depth) / 77))
        // Group by depth so curled fingers can pass behind the palm.
        let depth = [5,9,13,17].map { hand[$0].depth }.reduce(0,+) / 4
        let order = [1,5,9,13,17].sorted { hand[$0+2].depth > hand[$1+2].depth }
        for base in order where hand[base+2].depth > depth + 8 {
            finger(hand, base: base, scale: size, dorsal: dorsal)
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
            Gradient(colors: [Color(rgb: 0xFFB980), skin, Color(rgb: 0xB96030)]),
            center: hand[0].toward(hand[9], 0.68).point, startRadius: 4, endRadius: 82 * size)
        context.stroke(shape, with: .color(shade.opacity(0.75)),
                       style: StrokeStyle(lineWidth: 28 * size, lineJoin: .round))
        context.fill(shape, with: light)
        context.fill(surface, with: light)
        for base in order where hand[base+2].depth <= depth + 8 {
            finger(hand, base: base, scale: size, dorsal: dorsal)
        }
    }

    private mutating func finger(_ hand: [Joint], base: Int, scale: CGFloat, dorsal: CGFloat) {
        let points = hand[base...base+3].map(\.point)
        let width: CGFloat = (base == 1 ? 21 : base == 17 ? 13 : 15.5) * scale
        line(points, width: width + 3.7, color: shade.opacity(0.93))
        line(points, width: width, color: skin)
        for j in 0..<3 {
            tube(points[j], points[j+1], width: width * (1 - 0.055 * CGFloat(j)), colors: palm)
        }
        // Light the last phalanx only on extended fingers. Leave curled and
        // foreshortened tips unobscured so their contact points remain clear.
        let dx = points[3].x - points[2].x, dy = points[3].y - points[2].y
        let length = hypot(dx, dy)
        guard base != 1, length > 3, dorsal > 0 else { return }
        let alignment = ((points[2].x - points[0].x) * dx + (points[2].y - points[0].y) * dy) / length
        let visibility = dorsal * min(1, max(0, alignment / 22)) * min(1, (length - 3) / 9)
        let nail = hand[base + 3].toward(hand[base + 2], min(0.6, 8 / length)).point
        line([nail, points[3]], width: width * 0.54, color: Color(rgb: 0xFFDFC2).opacity(visibility * 0.64))
    }
}


// A close-up from the same recorded greeting used in the interpreter.
struct HandDetail: View {
    var body: some View {
        Canvas { context, size in
            let cue = Phrase.greeting.cues[0]
            let pose = MotionTrack.sample(cue, at: cue.duration * 0.42, previous: nil)
            guard pose.count == 44 else { return }
            let scale = min(size.width, size.height) / 278
            context.translateBy(x: size.width/2, y: size.height * 0.73)
            context.scaleBy(x: scale, y: scale)
            let hand = pose[1...21].map { point in
                Joint(point: CGPoint(x: point.x - pose[1].x, y: point.y - pose[1].y), depth: point.z)
            }
            var sleeve = Path()
            sleeve.move(to: CGPoint(x: -24, y: 168))
            sleeve.addLine(to: CGPoint(x: -3, y: 23))
            context.stroke(sleeve, with: .linearGradient(Gradient(colors: [.mint, Palette.teal]),
                           startPoint: CGPoint(x: -56, y: 0), endPoint: CGPoint(x: 38, y: 0)),
                           style: StrokeStyle(lineWidth: 75, lineCap: .round))
            var painter = Painter(context: context)
            painter.hand(hand)
        }
    }
}
