// Offline authoring tool. Input is an unmirrored, front-facing recording of one signer.
// Output stays outside the application until reviewed and explicitly adopted.
import Foundation
import Vision
import ImageIO
import AVFoundation
import simd

typealias Point = SIMD2<Double>
typealias Pose = [Point]
struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

let joints: [VNHumanHandPoseObservation.JointName] = [
    .wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip,
    .indexMCP, .indexPIP, .indexDIP, .indexTip,
    .middleMCP, .middlePIP, .middleDIP, .middleTip,
    .ringMCP, .ringPIP, .ringDIP, .ringTip,
    .littleMCP, .littlePIP, .littleDIP, .littleTip
]

struct Frame {
    var arms: [Pose?] = [nil, nil]
    var raised = [false, false]
}

func rest(_ index: Int) -> Pose {
    let side: Double = index == 0 ? -1 : 1
    let wrist = Point(352 + side * 143, 701)
    var points: Pose = [[0,0], [24,-12], [41,-25], [53,-35], [61,-44]]
    for (i, length) in [132.0,141,132,112].enumerated() {
        for t in [0.0, 0.46, 0.76, 1] {
            let y = Double(i * 15 - 15) + 19 * t - 5 * t * t
            points.append(Point(58 + (length - 58) * t, y))
        }
    }
    return [Point(352 + side * 222, 608)] + points.map { wrist + Point(-side * $0.x, $0.y) }
}

final class Tracker {
    private let body = VNDetectHumanBodyPoseRequest()
    private let hands = VNDetectHumanHandPoseRequest()
    init() { hands.maximumHandCount = 2 }

    func measure(_ image: CGImage, letter: Bool) throws -> Frame {
        let handler = VNImageRequestHandler(cgImage: image)
        try handler.perform(letter ? [hands] : [body, hands])
        func pixel(_ p: VNRecognizedPoint) -> Point {
            Point(p.location.x * Double(image.width), (1 - p.location.y) * Double(image.height))
        }
        let detections: [Pose] = try (hands.results ?? []).compactMap { observation in
            let hand = try joints.map { try observation.recognizedPoint($0) }
            guard hand[0].confidence > 0.35, hand.allSatisfy({ $0.confidence > 0.08 }) else { return nil }
            return hand.map(pixel)
        }
        var result = Frame()
        if letter {
            guard !detections.isEmpty else { throw Problem("No complete hand in letter photo") }
            let pts = detections.flatMap { $0 }
            let low = pts.reduce(pts[0], simd_min), high = pts.reduce(pts[0], simd_max)
            let center = (high + low) / 2
            let scale = 245 / max(1, (high - low).max())
            for (i, hand) in detections.sorted(by: { $0[0].x < $1[0].x }).enumerated() {
                let k = detections.count == 1 ? 1 : i
                result.arms[k] = [Point(k == 0 ? 133 : 571, 638)] + hand.map { ($0 - center) * scale + Point(352,546) }
            }
            return result
        }
        guard let skeleton = body.results?.first, body.results?.count == 1 else { return result }
        func anchor(_ name: VNHumanBodyPoseObservation.JointName) -> Point? {
            guard let p = try? skeleton.recognizedPoint(name), p.confidence > 0.2 else { return nil }
            return pixel(p)
        }
        guard let left = anchor(.leftShoulder), let right = anchor(.rightShoulder),
              let nose = anchor(.nose) else { return result }
        let center = (left + right) / 2
        let width = simd_distance(left, right)
        guard width > 20, center.y > nose.y + 8 else { return result }
        let scale = 265 / width
        func project(_ p: Point) -> Point {
            let offset = p - center
            let vertical = offset.y < 0 ? 158 / (center.y - nose.y) : 0.91 * scale
            return Point(352 + offset.x * scale, 452 + offset.y * vertical)
        }
        let wrists = [anchor(.rightWrist), anchor(.leftWrist)]
        let elbows = [anchor(.rightElbow), anchor(.leftElbow)]
        var candidates: [(distance: Double, arm: Int, hand: Int)] = []
        for k in 0..<2 {
            guard let wrist = wrists[k] else { continue }
            result.raised[k] = project(wrist).y < 600
            for (j, hand) in detections.enumerated() {
                let distance = simd_distance(hand[0], wrist) / width
                if distance < 0.42 { candidates.append((distance,k,j)) }
            }
        }
        var used = Set<Int>()
        for (_, k, j) in candidates.sorted(by: { $0.distance < $1.distance }) {
            guard result.arms[k] == nil, !used.contains(j), let joint = elbows[k] else { continue }
            let hand = detections[j]
            let palm = simd_distance(hand[0], hand[9])
            guard (0.06...0.55).contains(palm / width) else { continue }
            let size = min(1.48 * scale, max(0.93 * scale, 77 / palm))
            let wrist = project(hand[0])
            let fingers = hand.map { wrist + ($0 - hand[0]) * size }
            let low = fingers.reduce(fingers[0], simd_min), high = fingers.reduce(fingers[0], simd_max)
            let shift = simd_max(.zero, Point(23,23) - low) - simd_max(.zero, high - Point(681,742))
            let elbow = simd_clamp(project(joint) + shift * 0.32, Point(57,205), Point(647,697))
            let weight = min(1, max(0, (758 - wrist.y) / 90))
            let arm = [elbow] + fingers.map { $0 + shift }
            result.arms[k] = blend(rest(k), arm, weight)
            used.insert(j)
        }
        return result
    }
}

func blend(_ a: Pose, _ b: Pose, _ fraction: Double) -> Pose {
    zip(a,b).map { start, end in start + (end - start) * fraction }
}

func complete(_ input: [Frame], letter: Bool) throws -> [Pose] {
    guard !input.isEmpty else { throw Problem("No frames") }
    var poses = Array(repeating: Pose(), count: input.count)
    var tracked = false
    for k in 0..<2 {
        let valid = input.indices.filter { input[$0].arms[k] != nil }
        let raised = input.indices.filter { input[$0].raised[k] }
        let visible = raised.filter { input[$0].arms[k] != nil }
        print("Arm \(k + 1) tracked in \(valid.count)/\(input.count) frames, raised in \(raised.count)")
        if !letter && raised.count > 3 && visible.count * 2 < raised.count {
            throw Problem("Too many missing raised-hand observations for arm \(k + 1). Re-record with hands visible.")
        }
        tracked = tracked || (letter ? !valid.isEmpty : visible.count >= 3)
        let neutral = rest(k)
        var last = -1
        var previous = neutral
        for next in valid + [input.count] {
            let target = next == input.count ? neutral : input[next].arms[k]!
            let gap = (last+1)..<next
            // A long lead-in with one raised wrist is not a sustained occlusion.
            // Stay at rest through idle footage instead of stretching a lift across it.
            if gap.count > 6 {
                guard gap.filter({ input[$0].raised[k] }).count <= 2 else {
                    throw Problem("Long occlusion on arm \(k + 1). Re-record the sign.")
                }
                for i in gap {
                    if i - last <= 3 {
                        poses[i] += blend(previous, neutral, Double(i - last) / 3)
                    } else {
                        poses[i] += blend(neutral, target, max(0, 1 - Double(next - i) / 3))
                    }
                }
            } else {
                for i in gap {
                    poses[i] += blend(previous, target, Double(i - last) / Double(next - last))
                }
            }
            if next < input.count { poses[next] += target }
            last = next
            previous = target
        }
    }
    guard tracked else { throw Problem("No usable sign detected") }
    if letter { return poses }
    // Filter small jumps, then subdivide large reaches for playback.
    let neutral = rest(0) + rest(1)
    let active = poses.indices.filter { i in
        zip(poses[i], neutral).contains { simd_distance($0, $1) > 5 }
    }
    guard let first = active.first, let last = active.last else { throw Problem("No movement") }
    let range = max(0, first - 3)...min(poses.count - 1, last + 4)
    let smooth = range.map { i -> Pose in
        let neighbors = blend(poses[max(0, i-1)], poses[min(poses.count-1, i+1)], 0.5)
        return blend(poses[i], neighbors, 0.4)
    }
    var timed = [smooth[0]]
    for (a,b) in zip(smooth, smooth.dropFirst()) {
        let distance = zip(a,b).map { simd_distance($0,$1) }.max() ?? 0
        let count = max(1, Int(ceil(distance / 88)))
        for i in 1...count { timed.append(blend(a,b,Double(i)/Double(count))) }
    }
    return timed
}

func extract(_ url: URL, letter: Bool) async throws -> [Pose] {
    var frames = [Frame]()
    let tracker = Tracker()
    if ["mov","mp4","m4v"].contains(url.pathExtension.lowercased()) {
        guard !letter else { throw Problem("Use a still photo for a letter") }
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0, duration <= 30 else { throw Problem("Record a single sign up to 30 seconds long") }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1280, height: 1280)
        generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 42)
        generator.requestedTimeToleranceAfter = generator.requestedTimeToleranceBefore
        for i in 0..<Int(ceil(duration * 21)) {
            let frame = try await generator.image(at: CMTime(value: Int64(i), timescale: 21))
            frames.append(try tracker.measure(frame.image, letter: false))
        }
    } else {
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil) else { throw Problem("Unreadable source") }
        let count = CGImageSourceGetCount(source)
        guard letter ? count == 1 : (3...630).contains(count) else { throw Problem("Use a photo for letters or an animation for signs") }
        for i in 0..<count {
            try autoreleasepool {
                let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                                             kCGImageSourceCreateThumbnailWithTransform:true,
                                             kCGImageSourceThumbnailMaxPixelSize:1280]
                guard let image = CGImageSourceCreateThumbnailAtIndex(source,i,options as CFDictionary) else {
                    throw Problem("Cannot decode frame \(i)")
                }
                frames.append(try tracker.measure(image, letter: letter))
            }
        }
    }
    return try complete(frames, letter: letter)
}

func save(_ frames: [Pose], to url: URL) throws {
    var bytes = Data()
    for frame in frames {
        guard frame.count == 44 else { throw Problem("Expected two complete arms") }
        for point in frame {
            // Vision returns image-plane landmarks. Zero depth makes no 3D claim.
            for coordinate in [point.x, point.y, 0.0] {
                guard let value = Int16(exactly: (coordinate * 4).rounded()) else { throw Problem("Invalid coordinate") }
                var sample = value.littleEndian
                withUnsafeBytes(of: &sample) { bytes.append(contentsOf: $0) }
            }
        }
    }
    try bytes.write(to: url, options: .atomic)
}

let arguments = Array(CommandLine.arguments.dropFirst())
do {
    guard arguments.count >= 2, ["Signs","Letters"].contains(arguments[0]) else {
        throw Problem("Usage: swift Tools/PrepareMotion.swift Signs|Letters FILE ...")
    }
    let folder = arguments[0]
    let destination = URL(fileURLWithPath: ".build/Vision").appendingPathComponent(folder)
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
    var failures = 0
    for path in arguments.dropFirst() {
        let source = URL(fileURLWithPath: path)
        guard source.isFileURL, FileManager.default.isReadableFile(atPath: source.path) else { throw Problem("Cannot read \(path)") }
        let name = source.deletingPathExtension().lastPathComponent
        let target = destination.appendingPathComponent(name + ".pose")
        do {
            let frames = try await extract(source, letter: folder == "Letters")
            try save(frames, to: target)
            print("\(target.path) — \(frames.count) frames")
        } catch {
            print("Rejected \(name): \(error)")
            failures += 1
        }
    }
    if failures > 0 { throw Problem("\(failures) input(s) rejected") }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
