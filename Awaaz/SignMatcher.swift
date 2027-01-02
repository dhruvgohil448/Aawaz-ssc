import Foundation
import simd

/// One dominant hand in the same shoulder-relative space as the dictionary.
/// Reject incomplete observations upstream. Distances are geometric, not probabilities.
struct SignFrame {
    typealias Point = SIMD2<Double>
    static let landmarks = [4,5,8,9,12,13,16,17,20]
    let wrist: Point
    let shape: [Point]
    init?(_ hand: [Point]) {
        guard hand.count == 21, hand.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
        let origin = hand[0]
        let reach = Self.landmarks.map { simd_distance(hand[$0], origin) }.max() ?? 0
        guard reach > 30, reach < 250 else { return nil }
        wrist = origin
        shape = Self.landmarks.map { (hand[$0] - origin) / reach }
    }

    func distance(_ other: Self) -> Double {
        var sum = 0.0
        for i in shape.indices { sum += simd_distance_squared(shape[i], other.shape[i]) }
        return simd_distance(wrist, other.wrist) / 180 + sqrt(sum / Double(shape.count))
    }
}

enum SignMatcher {
    static let vocabulary = ["Hello", "Thank you", "Yes", "No", "Water", "Food", "Tea"]
    static func translation(_ word: String, code: String) -> String? {
        guard let meanings = Languages.rows["en"],
              let index = meanings.firstIndex(where: { $0.lowercased() == word.lowercased() }),
              let row = Languages.rows[code], row.count == meanings.count else { return nil }
        return row[index].split(separator: "/").first.map(String.init)
    }

    static func reference(_ word: String) -> [SignFrame] {
        guard let cue = Phrase.dictionaryCue(word) else { return [] }
        return (0...36).compactMap { i in
            let pose = MotionTrack.sample(cue, at: cue.duration * Double(i) / 36, previous: nil)
            guard pose.count == 44, pose[1].y < 585 else { return nil }
            return SignFrame(pose[1...21].map { SIMD2($0.x, $0.y) })
        }
    }

    private static let templates = vocabulary.map { ($0, reference($0)) }

    // Extra dictionary signs remain distractors during live recognition.
    private static let sampleTemplates = ["I", "Need", "Help", "Hospital", "Where", "Medicine"].map { ($0, reference($0)) }
    private static let distractors: [[SignFrame]] = {
        let known = Set((vocabulary + sampleTemplates.map(\.0)).map { $0.lowercased() })
        return Phrase.dictionaryWords.filter { !known.contains($0) }.map(reference).filter { $0.count >= 6 }
    }()

    // Banded dynamic time warping allows a different signing speed without
    // matching a single frame to an entire sign.
    static func match(_ frames: [SignFrame]) -> String? {
        match(frames, guided: false)
    }

    private static let clauses = ["Hello!", "I need help.", "Where is the hospital?", "I need medicine.", "Thank you."]
    static let demoPhrase = Phrase.translate(clauses.joined(separator: " "))!

    // Compare isolated tracks, not a continuous camera utterance. Only speak
    // the phrasebook translation if the entire sequence was recognized.
    static func demoParts(code: String) -> [Phrase.SpeechPart]? {
        for cue in demoPhrase.cues {
            guard !Task.isCancelled, let word = match(reference(cue.label), guided: true),
                  word.lowercased() == cue.label.lowercased() else { return nil }
        }
        guard let greeting = translation("Hello", code: code),
              let need = translation("I need %", code: code),
              let help = translation("help", code: code),
              let question = translation("Where is the hospital", code: code),
              let medicine = translation("medicine", code: code),
              let thanks = translation("Thank you", code: code) else { return nil }
        let stop = code == "ur" ? "۔" : (["hi","mr","bn","as","ne","pa","or"].contains(code) ? "।" : ".")
        let spoken = [greeting + "!", need.replacingOccurrences(of: "%", with: help) + stop,
                      question + (code == "ur" ? "؟" : "?"),
                      need.replacingOccurrences(of: "%", with: medicine) + stop,
                      thanks + stop]
        // ISL and the listener's language may order words differently. Anchor
        // complete clauses to the actual sign timeline, including transitions.
        var parts = [Phrase.SpeechPart]()
        var index = 0
        let cues = demoPhrase.cues
        guard spoken.count == clauses.count else { return nil }
        for (clause, words) in zip(clauses, spoken) {
            guard let group = Phrase.translate(clause), index < cues.count else { return nil }
            let start = cues[index].start / demoPhrase.duration
            index += group.cues.count
            guard index <= cues.count else { return nil }
            let end = index == cues.count ? 1 : cues[index].start / demoPhrase.duration
            parts.append(.init(words: words, start: start, end: end))
        }
        return index == cues.count ? parts : nil
    }

    private static func match(_ frames: [SignFrame], guided: Bool) -> String? {
        // The guided tracks are already segmented. Only live capture requires
        // a vertical arm raise (the recorded Need sign moves horizontally).
        guard (6...60).contains(frames.count),
              let top = frames.map({ $0.wrist.y }).min(),
              let bottom = frames.map({ $0.wrist.y }).max(), guided || bottom - top > 40 else { return nil }
        func score(_ track: [SignFrame]) -> Double {
            guard track.count >= 6 else { return .infinity }
            var costs = Array(repeating: Double.infinity, count: track.count + 1)
            costs[0] = 0
            for (i, frame) in frames.enumerated() {
                var next = Array(repeating: Double.infinity, count: costs.count)
                for j in track.indices {
                    let delta = Double(i) / Double(frames.count) - Double(j) / Double(track.count)
                    guard abs(delta) < 0.31 else { continue }
                    let d = frame.distance(track[j])
                    next[j+1] = min(costs[j] + 2*d, min(costs[j+1], next[j]) + d)
                }
                costs = next
            }
            return costs[track.count] / Double(frames.count + track.count)
        }
        let candidates = guided ? templates + sampleTemplates : templates
        let scores = candidates.map { ($0.0, score($0.1)) }.sorted { $0.1 < $1.1 }
        guard scores.count >= 2, scores[0].1 < 0.43,
              scores[1].1 - scores[0].1 > 0.13, scores[0].1 < scores[1].1 * 0.75 else { return nil }
        // A good match among seven choices may be an even better match to
        // an unsupported sign. Shortlist by uniform samples before full DTW.
        func coarse(_ track: [SignFrame]) -> Double {
            var result = 0.0
            for i in 0...6 {
                result += frames[i * (frames.count-1) / 6].distance(track[i * (track.count-1) / 6])
            }
            return result
        }
        let other = guided ? distractors : distractors + sampleTemplates.map(\.1)
        let shortlist = other.map { ($0, coarse($0)) }.sorted { $0.1 < $1.1 }.prefix(12)
        guard shortlist.allSatisfy({ score($0.0) > scores[0].1 + 0.06 }) else { return nil }
        return scores[0].0
    }
}


/// A single noisy crossing must neither start nor finish a spoken sign.
/// Times are capture times, independent of main-thread scheduling.
struct SignCapture {
    static let maxGap: TimeInterval = 0.45
    enum Observation { case lost, reset, lowered, raised(SignFrame) }
    enum Event { case waiting, ready, tracking, evaluate([SignFrame]) }
    private var frames = [SignFrame]()
    private var lastSeen: TimeInterval?
    private var began: TimeInterval?
    private var lowCount = 0
    private var armed = false

    mutating func observe(_ sample: Observation, at time: TimeInterval) -> Event {
        if let lastSeen, time - lastSeen > Self.maxGap { self = Self() }
        if let began, time - began > 4 { self = Self() }
        switch sample {
        case .reset:
            self = Self()
            return .waiting
        case .lost:
            lowCount = 0
            return frames.isEmpty ? .waiting : .tracking
        case .lowered:
            lastSeen = time
            lowCount += 1
            guard lowCount >= 2 else { return frames.isEmpty ? .waiting : .tracking }
            armed = true
            guard !frames.isEmpty else { return .ready }
            let captured = frames
            self = Self()
            return .evaluate(captured)
        case .raised(let frame):
            lowCount = 0
            guard armed else { return .waiting }
            if frames.count >= 60 {
                self = Self()
                return .waiting
            }
            if began == nil { began = time }
            lastSeen = time
            frames.append(frame)
            return .tracking
        }
    }
}
