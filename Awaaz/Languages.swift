import Foundation
import NaturalLanguage

enum Languages {
    static let options: [(String,String)] = [
        ("auto","Detect automatically"), ("en","English"), ("as","অসমীয়া · Assamese"),
        ("bn","বাংলা · Bengali"), ("brx","बड़ो · Bodo"), ("doi","डोगरी · Dogri"),
        ("gu","ગુજરાતી · Gujarati"), ("hi","हिन्दी · Hindi"), ("kn","ಕನ್ನಡ · Kannada"),
        ("ks","کٲشُر · Kashmiri"), ("kok","कोंकणी · Konkani"), ("mai","मैथिली · Maithili"),
        ("ml","മലയാളം · Malayalam"), ("mni","ꯃꯤꯇꯩꯂꯣꯟ · Manipuri"), ("mr","मराठी · Marathi"),
        ("ne","नेपाली · Nepali"), ("or","ଓଡ଼ିଆ · Odia"), ("pa","ਪੰਜਾਬੀ · Punjabi"),
        ("sa","संस्कृतम् · Sanskrit"), ("sat","ᱥᱟᱱᱛᱟᱲᱤ · Santali"), ("sd","سنڌي · Sindhi"),
        ("ta","தமிழ் · Tamil"), ("te","తెలుగు · Telugu"), ("ur","اردو · Urdu")
    ]
    static func name(_ code: String) -> String {
        options.first { $0.0 == code }?.1 ?? "Unknown language"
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
        guard let codes = scriptLanguages(text) else { return "en" }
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
        return scriptLanguages(text)?.contains(code) == true
    }

    static func local(_ text: String, code: String) -> String? {
        if code == "en" { return text }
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

    static func serviceCode(_ code: String) -> String { (code == "or" ? "od" : code) + "-IN" }
}

struct SpokenSentence {
    let text: String
    let language: String
    let english: String?
    var recording: Data?
}
