import Foundation
import Speech

@main struct PlaybackCheck {
    @MainActor static func main() async throws {
        // Hold the first route operation briefly. Later requests must wait
        // and every route operation must stay off the main dispatch queue.
        let order = RouteOrder()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            for index in 0..<12 {
                AudioRoute.enqueue {
                    dispatchPrecondition(condition: .notOnQueue(.main))
                    if index == 0 { Thread.sleep(forTimeInterval: 0.05) }
                    order.record(index)
                    if index == 11 { done.resume() }
                }
            }
        }
        print("Passed off-main audio routing and ordered startup/teardown")
        for code in ["en", "hi", "mr"] {
            let local = SFSpeechRecognizer.supportedLocales().filter { $0.language.languageCode?.identifier == code }
                .compactMap { SFSpeechRecognizer(locale: $0) }.contains { $0.supportsOnDeviceRecognition && $0.isAvailable }
            print(code, "local recognizer", local, "voice", ReadAloud.voice(code) != nil)
        }
        guard let voice = ReadAloud.voice("en") else { print("Missing Apple English voice"); exit(1) }
        precondition(voice.identifier.hasPrefix("com.apple."))
        let audio = ReadAloud()
        // Verify the real local voice clock for each of the demo's five clauses.
        guard let parts = SignMatcher.demoParts(code: "en") else { fatalError("Unable to match demo") }
        for part in parts {
            let duration = part.span * SignMatcher.demoPhrase.duration
            audio.speak(part.words, code: "en", duration: duration)
            var last = 0.0
            for _ in 0..<750 where audio.active {
                try await Task.sleep(for: .milliseconds(20))
                guard !audio.preparing, let clock = audio.progress else { continue }
                precondition(clock >= last && clock <= 1)
                last = clock
            }
            precondition(last > 0 && !audio.active && audio.status.isEmpty, "No narration for \(part.words)")
            print("Narrated", part.words, "within sign interval", part.start, part.end)
        }
        audio.speak("I need water. My name is Mira.", code: "en", duration: 5)
        for _ in 0..<110 where audio.preparing { try await Task.sleep(for: .milliseconds(100)) }
        guard audio.active else { print("Playback failed", audio.status); exit(1) }
        try await Task.sleep(for: .milliseconds(250))
        audio.pause()
        let position = audio.progress ?? 0
        let remaining = audio.remaining
        precondition(remaining > 0)
        audio.changeSpeed(0.5, at: position)
        try await Task.sleep(for: .milliseconds(200))
        guard position > 0, abs((audio.progress ?? 0) - position) < 0.01,
              !audio.preparing, audio.remaining + 0.05 >= remaining else {
            print("Pause or in-place rate change failed")
            exit(1)
        }
        audio.resume()
        try await Task.sleep(for: .milliseconds(250))
        guard (audio.progress ?? 0) > position else { print("Resume failed"); exit(1) }
        for rate in [0.75, 1.0] {
            let before = audio.progress!
            audio.changeSpeed(rate, at: before)
            guard let after = audio.progress, after >= before, after - before < 0.02,
                  audio.active, !audio.preparing else { print("Rate change jumped or restarted"); exit(1) }
            try await Task.sleep(for: .milliseconds(100))
            precondition((audio.progress ?? 0) > after)
        }
        // Queue rapid commands without yielding to the main run loop. The
        // clock must remain readable and stale callbacks must not restart audio.
        for _ in 0..<5 {
            audio.pause()
            audio.resume()
        }
        precondition(audio.progress != nil && audio.remaining > 0)
        // Exercise the same interruption handler as device route notifications
        // without touching the user's headphones or audio settings.
        audio.interruptPlayback()
        precondition(audio.interrupted && !audio.active && audio.progress == nil && audio.remaining == 0)
        audio.speak("Hello", code: "en")
        precondition(!audio.interrupted && audio.preparing)
        audio.changeSpeed(0.75, at: 0)
        audio.stop()
        try await Task.sleep(for: .milliseconds(300))
        precondition(!audio.active && audio.progress == nil)
        audio.speak("I need water. My name is Mira.", code: "en", duration: 3, from: 0.3)
        for _ in 0..<110 where audio.preparing { try await Task.sleep(for: .milliseconds(100)) }
        guard let offset = audio.progress, (0.29...0.50).contains(offset) else { print("Seek failed"); exit(1) }
        audio.stop()
        audio.speak("Hello", code: "en", duration: 2)
        var previous = 0.0
        for _ in 0..<700 where audio.active {
            try await Task.sleep(for: .milliseconds(20))
            if let now = audio.progress {
                precondition(now >= previous && now <= 1)
                previous = now
            }
        }
        precondition(previous > 0 && !audio.active && audio.status.isEmpty)
        audio.speak("Hello", code: "en", duration: 30, from: 0.95)
        for _ in 0..<110 where audio.preparing { try await Task.sleep(for: .milliseconds(100)) }
        precondition(!audio.active && audio.status.isEmpty, "Silent spelling tail replayed speech")
        audio.speak(" ", code: "en")
        precondition(!audio.active && !audio.preparing)
        audio.speak("No such voice", code: "zz")
        for _ in 0..<110 where audio.preparing { try await Task.sleep(for: .milliseconds(100)) }
        precondition(!audio.active && !audio.status.isEmpty)
        for (code, text) in [("hi", "मुझे पानी चाहिए"), ("mr", "मला पाणी पाहिजे")] {
            let installed = ReadAloud.voice(code) != nil
            audio.speak(text, code: code, duration: 3)
            for _ in 0..<110 where audio.preparing { try await Task.sleep(for: .milliseconds(100)) }
            if installed {
                guard audio.active, audio.remaining > 0, audio.progress != nil else {
                    print("Installed voice did not render", code, audio.status)
                    exit(1)
                }
                print(code, "rendered with a local Apple voice")
            } else {
                precondition(!audio.active && !audio.status.isEmpty, "Used a different language for a missing voice")
                print(code, "missing voice reported without substitution")
            }
            audio.stop()
        }
        print("Passed muted synthesis, shared clock, speed, pause, resume, seek, replay, interruption handling, cancellation, silent tail and missing voice")
    }
}

// Accessed exclusively on the AudioRoute serial queue.
private final class RouteOrder: @unchecked Sendable {
    private var expected = 0
    func record(_ index: Int) {
        precondition(index == expected, "Audio session changes ran out of order")
        expected += 1
    }
}
