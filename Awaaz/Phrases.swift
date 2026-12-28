import Foundation

struct Phrase: Identifiable, Equatable {
    enum Motion: Equatable {
        case illustration(ClosedRange<Int>)
        case sign(String, Int)
        case letter(Character, Int, Int)
        case text

        var duration: Double {
            switch self {
            case .illustration(let range): return Double(range.count) / 22
            case .sign(_, let count): return Double(count) / 18
            case .letter(_, let position, let length): return position == length ? 1.02 : 0.74
            case .text: return 1.2
            }
        }
    }

    struct Cue: Equatable {
        let label: String
        let motion: Motion
        let start: Double
        let frames: ClosedRange<Int>
        let transition: Double
        let duration: Double
    }

    let text: String
    let suggestedReply: Int
    let cues: [Cue]
    let duration: Double
    let summary: String
    var id: String { text }

    private init(_ text: String, _ parts: [(String, Motion)], reply: Int = 3, breaks: Set<Int> = []) {
        self.text = text
        suggestedReply = reply
        var start = 0.0
        var signs = 0, letters = 0, other = 0
        let tracks = parts.map { MotionTrack.load($0.1) }
        cues = parts.indices.map { index in
            let (label, motion) = parts[index]
            switch motion {
            case .letter: letters += 1
            case .text: other += 1
            default: signs += 1
            }
            var frames = 0...0
            var transition = 0.0
            var length = motion.duration
            if let track = tracks[index] {
                let incoming = index > 0 && tracks[index-1] != nil && !breaks.contains(index)
                let outgoing = index+1 < parts.count && tracks[index+1] != nil && !breaks.contains(index+1)
                let first = incoming ? track.active.lowerBound : 0
                let last = outgoing ? track.active.upperBound : track.last
                frames = first...last
                if case .sign = motion { length = track.duration(frames) }
                if index > 0, let prior = tracks[index-1] {
                    let from = incoming ? prior.active.upperBound : prior.last
                    transition = track.transitionTime(from: prior, frame: from, to: first)
                    // Keep the full authored hold on a letter, including a short
                    // lead-in. Never consume a sign's opening stroke to blend it.
                    if case .letter = motion { length -= 0.14 }
                    length += transition
                }
            }
            defer { start += length }
            return Cue(label: label, motion: motion, start: start, frames: frames,
                       transition: transition, duration: length)
        }
        duration = start
        summary = [
            signs > 0 ? "\(signs) sign\(signs == 1 ? "" : "s")" : nil,
            letters > 0 ? "\(letters) fingerspelled letter\(letters == 1 ? "" : "s")" : nil,
            other > 0 ? "\(other) text only" : nil
        ].compactMap { $0 }.joined(separator: " · ")
    }

    func position(at progress: Double) -> (cue: Cue, frame: Int, previous: Cue?) {
        let time = min(1, max(0, progress)) * duration
        var low = 0, high = cues.count
        while low + 1 < high {
            let mid = (low + high) / 2
            if cues[mid].start <= time { low = mid } else { high = mid }
        }
        let cue = cues[low]
        let elapsed = time - cue.start
        let previous = low > 0 ? cues[low - 1] : nil
        switch cue.motion {
        case .illustration(let range):
            return (cue, min(range.upperBound, range.lowerBound + Int(elapsed * 22)), previous)
        case .sign:
            return (cue, Int(cue.frame(at: elapsed)), previous)
        default: return (cue, 0, previous)
        }
    }

    static let greeting: Phrase = {
        guard let clip = dictionary["hello"] else { return all[1] }
        return Phrase("Hello", [("hello", .sign(clip.name, clip.count))], reply: 2)
    }()

    static let all = [
        Phrase("Hello, how are you?", [("Hello, how are you?", .illustration(0...91))], reply: 0),
        Phrase("Hello!", [("Hello!", .illustration(0...32))], reply: 2),
        Phrase("How are you?", [("How are you?", .illustration(47...91))], reply: 0),
        Phrase("Thank you.", [("Thank you.", .illustration(91...137))], reply: 1)
    ]

    static let replies = [
        "I’m good, thank you.", "Thank you.", "Hello!",
        "Could you repeat that, please?", "Yes, please.", "No, thank you."
    ]

    private struct Clip: Decodable {
        let name: String
        let count: Int
    }

    private static let dictionary: [String: Clip] = {
        guard let url = Media.url("Signs/dictionary", "json"),
              let data = try? Data(contentsOf: url),
              let clips = try? JSONDecoder().decode([String: Clip].self, from: data) else { return [:] }
        return clips.filter { $0.value.count > 0 && Media.url("Signs/" + $0.value.name, "pose") != nil }
    }()

    private static let aliases = [
        "hi": "hello", "hey": "hello", "thanks": "thank you", "bye": "goodbye",
        "house": "home", "repeat": "again", "mom": "mother", "mum": "mother",
        "dad": "father", "ok": "okay", "isl": "indian sign language", "whom": "who",
        "going": "go", "goes": "go", "coming": "come", "comes": "come",
        "eating": "eat", "eats": "eat", "drinking": "drink", "drinks": "drink",
        "playing": "play", "walking": "walk", "studying": "study", "learning": "learn",
        "reading": "read", "writing": "write", "working": "work", "sleeping": "sleep",
        "loves": "love", "likes": "like", "wants": "want", "needs": "need",
        "asks": "ask", "asking": "ask", "speaking": "speak", "talking": "talk",
        "driving": "drive", "travelling": "travel", "traveling": "travel",
        "waiting": "wait", "running": "run", "visiting": "visit", "giving": "give",
        "taking": "take", "helping": "help", "singing": "sing",
        "friends": "friend", "books": "book", "children": "child", "students": "student"
    ]

    private static let contractions = [
        "i'm": "i am", "we're": "we are", "you're": "you are", "they're": "they are",
        "he's": "he is", "she's": "she is", "it's": "it is", "what's": "what is",
        "where's": "where is", "who's": "who is", "how's": "how is", "that's": "that is",
        "don't": "do not", "doesn't": "does not", "can't": "can not", "cannot": "can not",
        "isn't": "is not", "aren't": "are not", "won't": "will not", "i'll": "i will"
    ]
    private static let digits = ["zero","one","two","three","four","five","six","seven","eight","nine"]

    static func translate(_ value: String) -> Phrase? {
        let normalized = value.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
            .lowercased().replacingOccurrences(of: "’", with: "'")
        let clauses = normalized.split { ",.!?;:\n".contains($0) }.map { clause in
            clause.split { $0.isWhitespace || ($0.isPunctuation && $0 != "'" && !"&%#@".contains($0)) }
                .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: "'")) }
                .filter { !$0.isEmpty }
        }
        switch clauses.flatMap({ $0 }).joined(separator: " ") {
        case "hello how are you", "hi how are you": return all[0]
        case "hello", "hi", "hey": return all[1]
        case "how are you": return all[2]
        case "thank you", "thanks": return all[3]
        default: break
        }
        var parts: [(String, Motion)] = []
        var breaks = Set<Int>()
        for clause in clauses {
            if !parts.isEmpty { breaks.insert(parts.count) }
            for word in glosses(clause) {
                if let clip = dictionary[word == "me" ? "i" : word] {
                    parts.append((word, .sign(clip.name, clip.count)))
                } else if word == "how are you" {
                    parts.append((word, .illustration(47...91)))
                } else {
                    let spelling = word.map { ch -> String in
                        if let n = ch.wholeNumberValue, digits.indices.contains(n) { return digits[n] }
                        return ch == "'" ? "" : String(ch)
                    }.joined().uppercased()
                    let count = spelling.count
                    for (index, ch) in spelling.enumerated() {
                        if ch.isASCII && ch.isLetter {
                            parts.append((word, .letter(ch, index + 1, count)))
                        } else if !ch.isWhitespace {
                            parts.append((String(ch), .text))
                        }
                    }
                }
            }
        }
        return parts.isEmpty ? nil : Phrase(value, parts, breaks: breaks)
    }

    // Prefer complete dictionary expressions before applying any word-order rules.
    private static func glosses(_ clause: [String]) -> [String] {
        var tokens = clause.flatMap { (contractions[$0] ?? $0).components(separatedBy: " ") }[...]
        var words: [String] = []
        while let first = tokens.first {
            var size = min(4, tokens.count)
            while size > 1 {
                let group = tokens.prefix(size).joined(separator: " ")
                let key = group.replacingOccurrences(of: "i do not ", with: "i don't ")
                if dictionary[key] != nil || key == "how are you" {
                    words.append(key)
                    break
                }
                size -= 1
            }
            if size == 1 {
                words.append(words.last == "my name is" ? first : aliases[first] ?? first)
            }
            tokens = tokens.dropFirst(size)
        }
        guard words.count > 1, words.first != "my name is" else { return words }
        let modifiers: Set<String> = ["a", "an", "the", "am", "is", "are"]
        let content = words.filter { !modifiers.contains($0) }
        guard !content.isEmpty else { return words }
        words = content
        // Only reorder short, single-verb clauses. Keep complex clauses in input order.
        let verbs: Set<String> = ["want","need","like","love","hate","eat","drink","go","come","see",
                                  "give","take","meet","learn","read","write","play","visit","buy",
                                  "help","call","speak","understand","study","watch","bring","find"]
        let questions: Set<String> = ["what","where","who","why","when","how","which","how many"]
        let barriers: Set<String> = ["and","but","or","because","if","then","that","before","after"]
        guard words.count <= 8, barriers.isDisjoint(with: words),
              words.filter({ verbs.contains($0) }).count <= 1 else { return words }
        var ending: [String] = []
        if let first = words.first, questions.contains(first) { ending.append(words.removeFirst()) }
        let times: Set<String> = ["yesterday", "today", "tomorrow", "now", "next week", "last week"]
        if let last = words.last, times.contains(last), words.count > 1 {
            words.removeLast()
            words.insert(last, at: 0)
        }
        if words.contains(where: verbs.contains) {
            let subjectStart = words.first.map(times.contains) == true ? 1 : 0
            if ["do", "does"].contains(words[subjectStart]) { words.remove(at: subjectStart) }
            if let index = words.firstIndex(of: "not") {
                words.remove(at: index)
                if index > 0 && ["do","does"].contains(words[index - 1]) { words.remove(at: index - 1) }
                ending.insert("not", at: 0)
            }
            if let index = words.firstIndex(where: verbs.contains), index <= 3 {
                let verb = words.remove(at: index)
                if ["go","come"].contains(verb), index < words.count, words[index] == "to" {
                    words.remove(at: index)
                }
                ending.insert(verb, at: 0)
            }
        }
        return words + ending
    }

    static func audioIndex(for value: String) -> Int? {
        // Never read a different message after an edit, including numbers or symbols.
        func key(_ text: String) -> String {
            text.lowercased().replacingOccurrences(of: "’", with: "'")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return replies.firstIndex { key($0) == key(value) }
    }
}

enum Media {
    static func url(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Media")
    }
    static func frame(_ index: Int) -> String { String(format: "m%03d", index) }

    static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }
}
