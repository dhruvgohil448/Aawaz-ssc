import Foundation
import NaturalLanguage

/// One private directory per sandbox. Remove only the app's abandoned,
/// UUID-named audio files on a cold start, never another process's temp data.
enum LocalAudio {
    private static let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("Awaaz-LocalAudio", isDirectory: true)

    static func temporaryFile(id: UUID, extension ext: String) -> URL {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(id.uuidString).appendingPathExtension(ext)
    }

    static func removeAbandonedFiles() {
        let manager = FileManager.default
        guard let files = try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for file in files where ["wav", "caf"].contains(file.pathExtension)
            && UUID(uuidString: file.deletingPathExtension().lastPathComponent) != nil {
            try? manager.removeItem(at: file)
        }
    }
}

enum Languages {
    static let options: [(String,String)] = [
        ("auto","Detect automatically"), ("en","English"), ("as","Assamese"),
        ("bn","Bengali"), ("brx","Bodo"), ("doi","Dogri"),
        ("gu","Gujarati"), ("hi","Hindi"), ("kn","Kannada"),
        ("ks","Kashmiri"), ("kok","Konkani"), ("mai","Maithili"),
        ("ml","Malayalam"), ("mni","Manipuri"), ("mr","Marathi"),
        ("ne","Nepali"), ("or","Odia"), ("pa","Punjabi"),
        ("sa","Sanskrit"), ("sat","Santali"), ("sd","Sindhi"),
        ("ta","Tamil"), ("te","Telugu"), ("ur","Urdu")
    ]
    static func name(_ code: String) -> String {
        if code == "und" { return "Unknown language" }
        if code == "zxx" { return "Numbers" }
        return options.first { $0.0 == code }?.1
            ?? Locale(identifier: "en").localizedString(forLanguageCode: code)
            ?? code.uppercased()
    }

    static let rows: [String:[String]] = {
        guard let file = Media.url("Everyday", "txt"), let text = try? String(contentsOf: file, encoding: .utf8)
        else { return [:] }
        var rows = [String:[String]]()
        for row in text.split(separator: "\n") {
            let values = row.components(separatedBy: "|")
            rows[values[0]] = Array(values.dropFirst())
        }
        return rows
    }()

    static func examples(_ code: String) -> [String] {
        guard let row = rows[code] else { return [] }
        return [2,3,4,5].map { row[$0].components(separatedBy: "/")[0] }
    }

    // Match the entire expression. Unknown words (especially negatives) must
    // never be dropped just because part of a sentence matches the phrasebook.
    private static let names = [
        "hi": "मेरा नाम % है", "gu": "મારું નામ % છે", "mr": "माझे नाव % आहे",
        "bn": "আমার নাম %", "pa": "ਮੇਰਾ ਨਾਮ % ਹੈ", "ta": "என் பெயர் %",
        "te": "నా పేరు %", "kn": "ನನ್ನ ಹೆಸರು %", "ml": "എന്റെ പേര് %",
        "or": "ମୋ ନାମ %", "ne": "मेरो नाम % हो", "as": "মোৰ নাম %", "ur": "میرا نام % ہے"
    ]

    private static func personalName(_ phrase: String, code: String) -> String? {
        guard let template = names[code] else { return nil }
        let parts = template.components(separatedBy:"%")
        guard phrase.hasPrefix(parts[0]), phrase.hasSuffix(parts[1]),
              phrase.count > parts[0].count + parts[1].count else { return nil }
        let value = String(phrase.dropFirst(parts[0].count).dropLast(parts[1].count))
        guard value.split(separator:" ").count <= 3,
              let latin = value.applyingTransform(.toLatin, reverse:false) else { return nil }
        let clean = latin.folding(options:.diacriticInsensitive, locale:nil).capitalized
        guard clean.allSatisfy({ ($0.isASCII && $0.isLetter) || $0 == " " }) else { return nil }
        return "My name is " + clean
    }

    private static let roman = [
        "mujhe pani chahiye": ("hi","I need water"), "mujhe paani chahiye": ("hi","I need water"),
        "aap kaise hain": ("hi","How are you"), "namaste": ("hi","Hello"),
        "kem cho": ("gu","How are you"), "mane pani joie chhe": ("gu","I need water"),
        "vanakkam": ("ta","Hello"), "dhanyavaad": ("hi","Thank you")
    ]

    static func key(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.lowercased().split {
            $0.isWhitespace || ".,!?:;।॥؟،".contains($0)
        }.joined(separator: " ")
    }

    static let entries: [String:[String:String]] = {
        guard let meanings = rows["en"] else { return [:] }
        var result = [String:[String:String]]()
        for (code,row) in rows where code != "en" && row.count == meanings.count {
            var pairs = [String:String]()
            for (index,field) in row.enumerated() {
                for variant in field.components(separatedBy: "/") {
                    if variant.contains("%") {
                        for j in 11...20 {
                            for noun in row[j].components(separatedBy: "/") {
                                pairs[key(variant.replacingOccurrences(of: "%", with: noun))] =
                                    meanings[index].replacingOccurrences(of: "%", with: meanings[j])
                            }
                        }
                    } else { pairs[key(variant)] = meanings[index] }
                }
            }
            result[code] = pairs
        }
        return result
    }()

    static func detect(_ text: String) -> String {
        let phrase = key(text)
        if let entry = roman[phrase] { return entry.0 }
        if let code = names.keys.first(where: { personalName(phrase, code:$0) != nil }) { return code }
        let matches = entries.keys.filter { entries[$0]?[phrase] != nil }
        if matches.count == 1 { return matches[0] }
        guard !phrase.isEmpty else { return "und" }
        if !text.contains(where: \.isLetter) { return text.contains(where: \.isNumber) ? "zxx" : "und" }
        let codes = scriptLanguages(text)
        if codes == ["en"] || codes == nil {
            if codes == ["en"] {
                let words = phrase.replacingOccurrences(of: "’", with: "'").split(separator: " ")
                if words.allSatisfy({ Phrase.knowsEnglishWord(String($0)) }) { return "en" }
            }
            let recognizer = NLLanguageRecognizer()
            recognizer.processString(text)
            guard let best = recognizer.languageHypotheses(withMaximum: 2).max(by: { $0.value < $1.value }),
                  best.value >= 0.50,
                  let code = Locale(identifier: best.key.rawValue).language.languageCode?.identifier,
                  codes != nil || code != "en" else { return "und" }
            return code
        }
        guard let codes else { return "und" }
        if codes.count == 1 { return codes[0] }
        if codes.contains("as"), text.contains("ৰ") || text.contains("ৱ") { return "as" }
        let guess = NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue
        if let guess, codes.contains(guess) { return guess }
        return codes.first ?? "en"
    }

    // Only count letters. Vowel signs, punctuation and numbers shouldn't
    // outweigh words, and several languages share the same script.
    private static let scripts: [(ClosedRange<UInt32>, [String])] = [
        (0x0041...0x024F, ["en"]), (0x0600...0x06FF, ["ur","sd","ks"]),
        (0x0900...0x097F, ["hi","mr","ne","sa","brx","doi","kok","mai"]),
        (0x0980...0x09FF, ["bn","as","mni"]), (0x0A00...0x0A7F, ["pa"]),
        (0x0A80...0x0AFF, ["gu"]), (0x0B00...0x0B7F, ["or"]),
        (0x0B80...0x0BFF, ["ta"]), (0x0C00...0x0C7F, ["te"]),
        (0x0C80...0x0CFF, ["kn"]), (0x0D00...0x0D7F, ["ml"]),
        (0x1C50...0x1C7F, ["sat"]), (0xABC0...0xABFF, ["mni"])
    ]

    private static func scriptLanguages(_ text: String) -> [String]? {
        var counts = Array(repeating: 0, count: scripts.count)
        var letters = 0
        for scalar in text.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .otherLetter, .lowercaseLetter, .uppercaseLetter, .titlecaseLetter, .modifierLetter: break
            default: continue
            }
            letters += 1
            if let i = scripts.firstIndex(where: { $0.0.contains(scalar.value) }) { counts[i] += 1 }
        }
        guard let i = counts.indices.max(by: { counts[$0] < counts[$1] }),
              counts[i] * 2 > letters else { return nil }
        return scripts[i].1
    }

    static func acceptsSpeech(_ text: String, code: String) -> Bool {
        let phrase = key(text)
        guard !phrase.isEmpty else { return false }
        // Compare graphemes so a repeating consonant + vowel is one unit.
        let units = Array(phrase.filter { !$0.isWhitespace })
        for width in 1...min(32, max(1, units.count / 4)) {
            var run = width
            for i in units.indices.dropFirst(width) {
                run = units[i] == units[i - width] ? run + 1 : width
                if run >= max(6, width * 4) { return false }
            }
        }
        if units.allSatisfy({ $0.isNumber }) { return true }
        if options.contains(where: { $0.0 == code }) {
            return scriptLanguages(text)?.contains(code) == true
        }
        return inferredLanguage(text) == code
    }

    static func local(_ text: String, code: String) -> String? {
        if code == "en" || code == "zxx" { return text }
        if let r = roman[key(text)], r.0 == code { return r.1 }
        guard let pairs = entries[code] else { return nil }
        var result = [String]()
        for chunk in text.split(whereSeparator: { ".,!?;।॥؟،\n".contains($0) }) {
            let part = key(String(chunk))
            if part.isEmpty { continue }
            guard let meaning = pairs[part] ?? personalName(part, code:code) else { return nil }
            result.append(meaning)
        }
        return result.isEmpty ? nil : result.joined(separator: ". ")
    }

    static func inferredLanguage(_ text: String) -> String? {
        guard let tag = NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue else { return nil }
        return Locale(identifier: tag).language.languageCode?.identifier
    }
}

struct SpokenSentence {
    let text: String
    let language: String
}

/// Compare results from distinct local recognizers. Confidence scores aren't
/// calibrated across languages, so require both script agreement and separation.
struct SpeechCandidate {
    let code: String
    let text: String
    let confidence: Double

    static func select(_ candidates: [Self]) -> Self? {
        let ranked = candidates.compactMap { value -> (Self, Double)? in
            guard value.confidence >= 0.42, value.text.contains(where: \.isLetter),
                  Languages.acceptsSpeech(value.text, code: value.code) else { return nil }
            let key = Languages.key(value.text)
            let known = Languages.entries[value.code]?[key] != nil ||
                (value.code == "en" && Languages.rows["en"]?.contains { Languages.key($0) == key } == true)
            // A shared expression such as धन्यवाद must remain in contention
            // for both Hindi and Marathi, even if the text guess prefers one.
            if !known && Languages.inferredLanguage(value.text) != value.code {
                guard value.code != "en", Languages.detect(value.text) == value.code else { return nil }
            }
            return (value, value.confidence + (known ? 0.22 : 0))
        }.sorted { $0.1 > $1.1 }
        guard let best = ranked.first, best.1 >= 0.68,
              ranked.count == 1 || best.1 - ranked[1].1 >= 0.15 else { return nil }
        return best.0
    }
}
