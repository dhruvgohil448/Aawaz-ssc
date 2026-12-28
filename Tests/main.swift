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
