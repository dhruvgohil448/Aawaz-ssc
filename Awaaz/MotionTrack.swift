import Foundation
import simd

extension Phrase.Cue {
    // A short acceleration ramp at each end joins a stationary handshape
    // without slowing the middle of the sign. The integral is exactly one.
    func frame(at elapsed: Double) -> Double {
        let span = duration - transition
        let t = min(1, max(0, (elapsed - transition) / span))
        let ramp = min(0.22, 0.13 / span)
        let edge = min(t, 1 - t)
        let distance = edge < ramp ? edge * edge / (2 * ramp) : edge - ramp / 2
        let fraction = distance / (1 - ramp)
        return Double(frames.lowerBound) + Double(frames.count - 1) * (t < 0.5 ? fraction : 1 - fraction)
    }
}

final class MotionTrack {
    typealias Point = SIMD3<Double>
    // The exported tracks include interpolated frames for fast hand travel.
    // Prefer a steady presentation cadence, keeping extra time for fast fingertips.
    static let rate = 21.0
    private static let cache: NSCache<NSString, MotionTrack> = {
        let cache = NSCache<NSString, MotionTrack>()
        cache.totalCostLimit = 12 * 1024 * 1024
        return cache
    }()

    private let poses: [[Point]]
    // Cumulative timing in source-frame units. Holds keep their duration,
    // while particularly fast moves receive extra display time.
    private let timing: [Double]
    var last: Int { poses.count - 1 }
    let active: ClosedRange<Int>

    static func load(_ motion: Phrase.Motion) -> MotionTrack? {
        let key: String
        let count: Int
        switch motion {
        case .sign(let name, let frames): key = "Signs/" + name; count = frames
        case .letter(let letter, _, _): key = "Letters/\(letter)"; count = 1
        default: return nil
        }
        if let hit = cache.object(forKey: key as NSString) { return hit }
        guard let url = Media.url(key, "pose"), let data = try? Data(contentsOf: url),
              count > 0, data.count == count * 44 * 6 else { return nil }
        let track = MotionTrack(data: data)
        cache.setObject(track, forKey: key as NSString, cost: 44 * count * MemoryLayout<Point>.stride)
        return track
    }

    private init(data: Data) {
        // Two arms, each with elbow, wrist and 20 finger joints. Coordinates
        // are signed little-endian quarter units. Smaller z is nearer the viewer.
        let raw: [[Point]] = data.withUnsafeBytes { buffer in
            func value(_ index: Int) -> Double {
                Double(Int16(littleEndian: buffer.loadUnaligned(fromByteOffset: index * 2, as: Int16.self))) / 4
            }
            return (0..<(data.count / 264)).map { frame in
                (0..<44).map { j in
                    let i = frame * 132 + j * 3
                    return Point(value(i), value(i + 1), value(i + 2))
                }
            }
        }
        var filtered = raw
        for i in raw.indices.dropFirst().dropLast() {
            for base in [0,22] {
                let wrist = base+1
                let a = raw[max(i-2,0)], b = raw[i-1], c = raw[i], d = raw[i+1], e = raw[min(i+2,raw.count-1)]
                // Filter the arm as a unit first. This preserves finger contacts
                // even when the whole tracked hand jitters for a few frames.
                func offset(_ j: Int) -> Point {
                    let neighbors = (a[j]+e[j]) + (b[j]+d[j])*4
                    return (neighbors - c[j]*10) / 16
                }
                func capped(_ v: Point, _ maxDistance: Double) -> Point {
                    v * min(1, maxDistance / max(0.0001,simd_length(v)))
                }
                filtered[i][base] += capped(offset(base), 7)
                let drift = offset(wrist)
                let correction = capped(drift, 6)
                for j in wrist...(base+21) {
                    filtered[i][j] += correction + capped(offset(j) - drift, 2.4)
                }
            }
        }
        poses = filtered
        var clock = [0.0]
        for i in filtered.indices.dropFirst() {
            var travel = 0.0
            for j in [1,5,9,13,17,21,23,27,31,35,39,43] {
                let change = filtered[i][j] - filtered[i-1][j]
                travel = max(travel, hypot(change.x,change.y))
            }
            clock.append(clock[i-1] + min(1.75, max(1, travel / 36)))
        }
        timing = clock
        // Only shorten the approach and release at a continuous word boundary.
        // Never search beyond the first/last third or remove a mid-sign hold.
        func approach(_ start: Int, direction: Int) -> Int {
            let limit = min(14, raw.count / 3)
            let displacement = (0...limit).map { step -> Double in
                let frame = raw[start + direction * step]
                return [1, 23].map { wrist in
                    let shift = frame[wrist] - raw[start][wrist]
                    return hypot(shift.x, shift.y)
                }.max() ?? 0
            }
            guard let peak = displacement.max(), peak > 42 else { return start }
            let extent = displacement.firstIndex { $0 >= 0.86 * peak } ?? 0
            return start + direction * extent
        }
        active = approach(0, direction: 1)...approach(raw.count - 1, direction: -1)
    }

    func duration(_ frames: ClosedRange<Int>) -> Double {
        (timing[frames.upperBound] - timing[frames.lowerBound] + 1) / Self.rate
    }

    private func sourceFrame(_ cue: Phrase.Cue, time: Double) -> Double {
        let range = cue.frames
        if range.count == 1 { return Double(range.lowerBound) }
        let unit = (cue.frame(at: time) - Double(range.lowerBound)) / Double(range.count-1)
        let begin = timing[range.lowerBound], end = timing[range.upperBound]
        let position = begin + unit * (end - begin)
        var lo = range.lowerBound, hi = range.upperBound
        while lo+1 < hi {
            let middle = (lo+hi)/2
            if timing[middle] <= position { lo = middle } else { hi = middle }
        }
        return Double(lo) + (position - timing[lo]) / (timing[hi] - timing[lo])
    }

    func transitionTime(from prior: MotionTrack, frame: Int, to next: Int) -> Double {
        let distance = [1,5,9,13,17,21,23,27,31,35,39,43].map { wrist -> Double in
            let shift = poses[next][wrist] - prior.poses[frame][wrist]
            return hypot(shift.x, shift.y)
        }.max() ?? 0
        return min(0.58, 0.15 + distance / 950)
    }

    // Monotone cubic interpolation eases through consecutive frames and
    // stops at direction changes without overshooting a fingertip target.
    private func pose(at frame: Double) -> [Point] {
        let i = max(0, min(last, Int(frame)))
        let t = frame - Double(i)
        guard t > 0, i < last else { return poses[i] }
        let a = poses[max(0, i-1)], b = poses[i], c = poses[i+1], d = poses[min(last, i+2)]
        let u = 1 - t
        func slope(_ x: Double, _ y: Double) -> Double {
            x * y > 0 ? 2 * x * y / (x + y) : 0
        }
        return b.indices.map { j in
            var point = b[j] + (c[j] - b[j]) * (t*t*(3 - 2*t))
            for k in 0..<3 {
                let middle = c[j][k] - b[j][k]
                point[k] += t*u*u * slope(b[j][k] - a[j][k], middle)
                point[k] -= t*t*u * slope(middle, d[j][k] - c[j][k])
            }
            return point
        }
    }

    static func sample(_ cue: Phrase.Cue, at time: Double, previous: Phrase.Cue?) -> [Point] {
        guard let current = load(cue.motion) else { return [] }
        let target = current.pose(at: current.sourceFrame(cue, time: time))
        guard cue.transition > 0, time < cue.transition,
              let previous, let prior = load(previous.motion) else { return target }
        let start = prior.poses[previous.frames.upperBound]
        let t = max(0, time / cue.transition)
        let blend = t*t*t*(10 + t*(-15 + 6*t))
        var result = start
        for arm in [0,22] {
            let wrist = arm + 1
            let shift = target[wrist] - start[wrist]
            let arc = min(24, hypot(shift.x, shift.y) * 0.09) * 4 * blend * (1 - blend)
            result[arm] += (target[arm] - start[arm]) * blend
            result[arm].y += arc * 0.35
            result[wrist] += shift * blend
            result[wrist].y -= arc
            // Rotate the bones in wrist-local space. Blending fingertip
            // positions directly can collapse fingers as the palm turns over.
            for joint in (wrist+1)...(arm+21) {
                let parent = (joint - wrist - 1) % 4 == 0 ? wrist : joint - 1
                let a = start[joint] - start[parent], b = target[joint] - target[parent]
                let from = simd_length(a), to = simd_length(b)
                if from < 0.1 || to < 0.1 {
                    result[joint] = result[parent] + a + (b - a) * blend
                } else {
                    let rotation = simd_quatd(from: a / from, to: b / to)
                    let turn = simd_slerp(simd_quatd(ix: 0, iy: 0, iz: 0, r: 1), rotation, blend)
                    let length = from + (to - from) * blend
                    result[joint] = result[parent] + turn.act(a / from) * length
                }
            }
        }
        return result
    }
}

struct PlaybackTiming {
    let rate: Double
    let span: Double
    init(audio: Double, signs: Double, speed: Double) {
        // Scale both clocks by the chosen factor. Short speech ends naturally
        // while the final movement continues. Never stretch a word over a sign.
        rate = speed
        span = signs > 0 ? min(1, audio / signs) : 1
    }
}
