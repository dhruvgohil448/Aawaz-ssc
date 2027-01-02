import Foundation

func plan(_ text: String) -> Phrase {
    guard let phrase = Phrase.translate(text) else { fatalError("No playback for \(text)") }
    precondition(phrase.duration > 0)
    precondition(phrase.position(at: 0).cue == phrase.cues.first)
    precondition(phrase.position(at: 1).cue == phrase.cues.last)
    for cue in phrase.cues {
        let progress = (cue.start + cue.duration / 2) / phrase.duration
        precondition(phrase.position(at: progress).cue == cue)
    }
    return phrase
}

func check(_ text: String, _ labels: [String]) {
    let result = plan(text).cues.map(\.label)
    precondition(result == labels, "\(text) yielded \(result)")
}

precondition(Phrase.translate(" ... ") == nil)
for sample in Phrase.all { precondition(plan(sample.text) == sample) }
for greeting in ["Hello, how are you?", "hello ,how are you ?", "Hello how are you"] {
    check(greeting, ["hello", "how are you"])
    let phrase = plan(greeting)
    let parts = phrase.speechParts(greeting, language: "en")
    precondition(parts.count == 2 && parts[0].end == parts[1].start)
    precondition(parts[1].start == phrase.cues[1].start / phrase.duration)
    precondition(phrase.cues.allSatisfy { MotionTrack.load($0.motion) != nil })
}
precondition(plan("I need water").speechParts("I need water", language: "en").count == 1)
check("How are you?", ["how are you"])
check("I need water.", ["i", "water", "need"])
check("I love you", ["i", "you", "love"])
check("What’s your name?", ["what is your name"])
check("I don’t understand.", ["i don't understand"])
check("I don't like coffee!", ["i", "coffee", "like", "not"])
check("Good morning, I’m hungry.", ["good morning", "i", "hungry"])
check("Where is the school?", ["school", "where"])
check("I am going to school", ["i", "school", "go"])
check("I am learning Indian Sign Language", ["i", "indian sign language", "learn"])
check("Can you help me?", ["can", "you", "me", "help"])
check("I am going to school tomorrow.", ["tomorrow", "i", "school", "go"])
check("What do you want?", ["you", "want", "what"])
let mixed = plan("My name is Riya. 22")
let letters = mixed.cues.compactMap { cue -> Character? in
    if case .letter(let letter, _, _) = cue.motion { return letter }
    return nil
}
precondition(mixed.cues.first?.label == "my name is" && String(letters) == "RIYATWOTWO")
precondition(plan(String(repeating: "Zoë ", count: 60)).cues.count == 180)

func verify(_ name: String, _ count: Int) {
    guard let path = Media.url(name, "pose"),
          let data = try? Data(contentsOf: path),
          count > 0, data.count == count * 44 * 3 * 2
    else { fatalError("Missing or truncated motion track: \(name)") }
    let joints = data.withUnsafeBytes { bytes in
        bytes.bindMemory(to: Int16.self).map { Double(Int16(littleEndian: $0)) / 4 }
    }
    var moved = false
    for i in stride(from: 0, to: joints.count, by: 3) {
        let x = joints[i], y = joints[i+1]
        precondition((0...704).contains(x) && (0...748).contains(y), "Offstage joint in \(name)")
        if i >= 132 {
            let distance = hypot(x - joints[i-132], y - joints[i-131])
            precondition(distance <= 89, "Jump in \(name)")
            if distance > 2 { moved = true }
        }
    }
    precondition(count == 1 || moved, "Static sign: \(name)")
}
for letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ" { verify("Letters/\(letter)", 1) }
struct Clip: Decodable { let name: String; let count: Int }
let url = Media.url("Signs/dictionary", "json")!
let dictionary = try JSONDecoder().decode([String: Clip].self, from: Data(contentsOf: url))
for clip in dictionary.values {
    precondition(clip.count > 1)
    verify("Signs/" + clip.name, clip.count)
}
print("Passed translation, timeline and character motion checks, \(dictionary.count) signs, 26 letters")

precondition(Languages.rows.count == 14)
for code in Languages.rows.keys {
    for example in Languages.examples(code) {
        guard let english = Languages.local(example,code:code) else { fatalError("Missing example for \(code)") }
        let cues = plan(english).cues
        precondition(cues.allSatisfy { if case .sign = $0.motion { return true }; return false }, english)
    }
}
for (input, code) in [
    ("मुझे पानी चाहिए।","hi"), ("મને પાણી જોઈએ છે.","gu"), ("எனக்கு தண்ணீர் வேண்டும்","ta"),
    ("मला पाणी पाहिजे","mr"), ("আমার জল দরকার","bn"), ("ನನಗೆ ನೀರು ಬೇಕು","kn"),
    ("నాకు నీళ్లు కావాలి","te"), ("എനിക്ക് വെള്ളം വേണം","ml"), ("مجھے پانی چاہیے","ur"),
    ("ମୋତେ ପାଣି ଦରକାର","or"), ("ਮੈਨੂੰ ਪਾਣੀ ਚਾਹੀਦਾ ਹੈ","pa"), ("মোক পানী লাগে","as"),
    ("मलाई पानी चाहिन्छ","ne"), ("mujhe paani chahiye","hi")
] {
    precondition(Languages.detect(input) == code, input)
    precondition(Languages.local(input, code:code) == "I need water", input)
}
precondition(Languages.local("મને દવા જોઈએ છે",code:"gu") == "I need medicine")
precondition(Languages.local("मुझे पानी नहीं चाहिए",code:"hi") == nil)
precondition(Languages.local("मुझे पानी चाहिए। कुछ और भी",code:"hi") == nil)
for word in ["I need water", "Help me", "What is your name?", "Where is the school?", "My name is Riya."] {
    precondition(Languages.detect(word) == "en", word)
}
print("Passed offline phrasebook and language identification checks")

let sequence = plan("I need water. My name is Riya. I love you.")
var maxTravel = 0.0
var lastPose = [MotionTrack.Point]()
for tick in 0...Int(sequence.duration*60) {
    let time = Double(tick)/60
    let state = sequence.position(at: time/sequence.duration)
    let pose = MotionTrack.sample(state.cue, at: time-state.cue.start, previous:state.previous)
    precondition(pose.count == 44)
    for (a,b) in zip(pose,lastPose) {
        let travel = hypot(a.x-b.x,a.y-b.y)
        precondition(travel.isFinite && travel < 60)
        maxTravel = max(maxTravel, travel)
    }
    lastPose = pose
}
print("Continuous playback at 60 Hz. Largest joint step",maxTravel)
precondition(Languages.detect("મારું નામ રિયા છે") == "gu")
precondition(Languages.local("मेरा नाम रिया है",code:"hi")?.hasPrefix("My name is ") == true)

let repeated = String(repeating: "నిని", count: 25) + "న"
precondition(!Languages.acceptsSpeech(repeated, code: "gu"))
precondition(!Languages.acceptsSpeech(repeated, code: "te"))
precondition(!Languages.acceptsSpeech("મને પાણી જોઈએ છે", code: "te"))
precondition(!Languages.acceptsSpeech("I need water", code: "gu"))
precondition(!Languages.acceptsSpeech("thank you thank you thank you thank you", code: "en"))
precondition(!Languages.acceptsSpeech("...", code: "en"))
precondition(Languages.acceptsSpeech("No, no, please wait", code: "en"))
precondition(Languages.detect("મને પાણી જોઈએ છે ક") == "gu")
precondition(Languages.detect("మને પાણી જોઈએ છે") == "gu")
for code in Languages.rows.keys {
    for example in Languages.examples(code) {
        precondition(Languages.acceptsSpeech(example, code: code), example)
    }
}
print("Passed speech script and repetition checks")

for word in SignMatcher.vocabulary {
    let frames = SignMatcher.reference(word)
    let sampled = frames.enumerated().compactMap { $0.offset % 3 == 1 ? nil : $0.element }
    precondition(SignMatcher.match(sampled) == word, word)
    precondition(SignMatcher.match(Array(repeating: frames[0], count: 15)) == nil)
    for code in Languages.rows.keys {
        guard let output = SignMatcher.translation(word, code: code) else { fatalError(word) }
        precondition(!output.isEmpty)
    }
}
precondition(SignMatcher.match([]) == nil)
precondition(SignMatcher.match(SignMatcher.reference("Hospital")) == nil)
print("Passed resampled sign references, rejection and phrasebook output checks")
for speed in [0.5, 0.75, 1.0] {
    for audio in [1.0, 3, 8] {
        let timing = PlaybackTiming(audio: audio, signs: 3, speed: speed)
        precondition(timing.rate == speed)
        precondition(abs(timing.span - min(1, audio / timing.rate / (3 / speed))) < 0.00001)
    }
}
print("Passed shared playback timing checks")
let hindi = SpeechCandidate(code: "hi", text: "मुझे पानी चाहिए", confidence: 0.86)
let marathi = SpeechCandidate(code: "mr", text: "मला पाणी पाहिजे", confidence: 0.88)
let english = SpeechCandidate(code: "en", text: "I need water", confidence: 0.89)
for sample in [hindi, marathi, english] {
    let weak = SpeechCandidate(code: "en", text: "unclear", confidence: 0.3)
    precondition(SpeechCandidate.select([sample, weak])?.code == sample.code)
    check(Languages.local(sample.text, code: sample.code)!, ["i", "water", "need"])
}
precondition(SpeechCandidate.select([hindi, marathi]) == nil)
print("Passed Hindi, Marathi and English transcript ranking and ISL plans")
let excluded = Set(SignMatcher.vocabulary.map { $0.lowercased() })
let negatives = dictionary.keys.filter { !excluded.contains($0) }
let confused = negatives.compactMap { key -> String? in
    guard let label = SignMatcher.match(SignMatcher.reference(key)) else { return nil }
    return key + " -> " + label
}
print("Out-of-vocabulary matches", confused.count, confused.sorted().prefix(15))
precondition(confused.isEmpty)

var capture = SignCapture()
let raised = SignCapture.Observation.raised(SignMatcher.reference("Hello")[0])
func expectWaiting(_ result: SignCapture.Event) {
    if case .waiting = result { return }
    fatalError("Accepted an unarmed or interrupted sign")
}
expectWaiting(capture.observe(.lowered, at: 0))
expectWaiting(capture.observe(raised, at: 0.1))
_ = capture.observe(.lowered, at: 0.2)
_ = capture.observe(.lowered, at: 0.3)
_ = capture.observe(raised, at: 0.4)
if case .tracking = capture.observe(.lowered, at: 0.5) {} else { fatalError("Single frame triggered speech") }
_ = capture.observe(raised, at: 0.6)
expectWaiting(capture.observe(.lost, at: 1.2))
expectWaiting(capture.observe(raised, at: 1.3))
_ = capture.observe(.lowered, at: 1.4)
_ = capture.observe(.lowered, at: 1.5)
_ = capture.observe(raised, at: 1.6)
expectWaiting(capture.observe(.reset, at: 1.65))
expectWaiting(capture.observe(raised, at: 1.7))
for word in SignMatcher.vocabulary {
    let frames = SignMatcher.reference(word)
    _ = capture.observe(.lowered, at: 2)
    _ = capture.observe(.lowered, at: 2.1)
    for (index, frame) in frames.enumerated() {
        _ = capture.observe(.raised(frame), at: 2.2 + Double(index) / 15)
    }
    let end = 2.2 + Double(frames.count) / 15
    _ = capture.observe(.lowered, at: end)
    guard case .evaluate(let segment) = capture.observe(.lowered, at: end + 0.1),
          SignMatcher.match(segment) == word else { fatalError("Boundary failure for " + word) }
}
print("Passed sign boundaries, dropped frames, second-hand reset and jitter rejection")
let shared = ["hi", "mr"].map { SpeechCandidate(code: $0, text: "धन्यवाद", confidence: 0.92) }
precondition(SpeechCandidate.select(shared) == nil)
print("Passed ambiguous Hindi and Marathi transcript rejection")

var invalidJoints = Array(repeating: SIMD2<Double>(24, 32), count: 21)
invalidJoints[0] = .zero
precondition(SignFrame(invalidJoints) != nil)
invalidJoints[9].x = Double.nan
precondition(SignFrame(invalidJoints) == nil)
var tooLong = SignCapture()
_ = tooLong.observe(.lowered, at: 0)
_ = tooLong.observe(.lowered, at: 0.1)
for n in 0..<40 { _ = tooLong.observe(raised, at: 0.2 + Double(n)/10) }
_ = tooLong.observe(.lowered, at: 4.15)
expectWaiting(tooLong.observe(.lowered, at: 4.25))
expectWaiting(tooLong.observe(raised, at: 4.35))
print("Rejected nonfinite landmarks and a gesture exceeding four seconds during its release")

for literal in ["-5", "−5", "1.5", "1/2", "10:45", "3–5", "१२.५", "5%", "١٫٥", "٢٥٪"] {
    let cues = plan("Take " + literal + " now").cues
    precondition(cues.contains { $0.motion == .text && $0.label == literal }, literal)
}
for text in ["Bonjour, je voudrais un verre d’eau", "こんにちは", "我要喝水", "¿Dónde está el hospital?"] {
    precondition(Languages.detect(text) != "en", text)
}
print("Passed numeric preservation and non-English detection")
for text in ["Call me", "I’m fine", "Help me", "Yes", "No"] {
    precondition(Languages.detect(text) == "en", text)
}
precondition(Languages.detect("1.5") == "zxx")

precondition(SignMatcher.demoPhrase.cues.count == 10)
precondition(SignMatcher.demoParts(code: "en")?.map(\.words).joined(separator: " ") == SignMatcher.demoPhrase.text)
precondition(SignMatcher.demoParts(code: "hi")?.map(\.words).joined(separator: " ") == "नमस्ते! मुझे मदद चाहिए। अस्पताल कहाँ है? मुझे दवा चाहिए। धन्यवाद।")
for code in Languages.rows.keys {
    guard let parts = SignMatcher.demoParts(code: code) else { fatalError("Missing demo for \(code)") }
    let demo = SignMatcher.demoPhrase
    let starts = [0, 1, 4, 6, 9].map { demo.cues[$0].start / demo.duration }
    precondition(parts.map(\.start) == starts)
    precondition(parts.map(\.end) == Array(starts.dropFirst()) + [1])
}
precondition(SignMatcher.demoParts(code: "zz") == nil)
precondition(SignMatcher.match(SignMatcher.reference("Need")) == nil)
print("Passed ten-sign demo and live vocabulary isolation", SignMatcher.demoPhrase.duration)
