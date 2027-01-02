import XCTest

@MainActor
final class AwaazUITests: XCTestCase {
    func testOfflineConversation() {
        let app = launch(welcome: true)
        activate(app.buttons["Skip"])
        checkHome(app)
        XCTAssertTrue(app.buttons["Pause"].exists || app.buttons["Replay"].exists)
        snapshot(app, "Greeting")
        activate(app.buttons["home.sample"])
        XCTAssertTrue(app.staticTexts["I need water"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Indian Sign Language · 3 signs"].exists)
        snapshot(app, "Water")
    }
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        #if os(macOS)
        let images = [app.windows.firstMatch.screenshot()]
        #else
        // The Duo simulator can report both displays during a transition.
        // Asking XCTest to snapshot the inactive one aborts the whole test.
        #if targetEnvironment(simulator) && compiler(>=6.4)
        if #available(iOS 27.1, *), let hinge = XCUIDevice.shared.hinge {
            print("Duo capture", name, "angle", hinge.angle, "window", app.windows.firstMatch.frame)
            return
        }
        #endif
        let images = [XCUIScreen.main.screenshot()]
        #endif
        for (index, image) in images.enumerated() {
            let attachment = XCTAttachment(screenshot: image)
            attachment.name = index == 0 ? name : "\(name)-\(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    private func launch(welcome: Bool = false, largeText: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [welcome ? "--show-welcome" : "--skip-welcome",
                               "-readSentences", "NO", "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        #if os(macOS)
        app.activate()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 18), "Awaaz window did not appear")
        #endif
        return app
    }

    private func activate(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "Missing \(element)", file: file, line: line)
        // A disappearing welcome page can expose the next control before it is enabled.
        if !element.isEnabled {
            let ready = expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: element)
            wait(for: [ready], timeout: 5)
        }
        #if os(macOS)
        element.click()
        #else
        element.tap()
        // Allow sheet presentation and dismissal to settle before the next tap.
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        #endif
    }

    private func checkHome(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 8))
        print("Awaaz window", window.frame)
        for id in ["home.type", "home.speak", "home.reply"] {
            let button = app.buttons[id]
            XCTAssertTrue(button.waitForExistence(timeout: 8))
            XCTAssertTrue(button.isEnabled)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            XCTAssertGreaterThanOrEqual(button.frame.minX, window.frame.minX - 1)
            XCTAssertLessThanOrEqual(button.frame.maxX, window.frame.maxX + 1)
        }
    }

    func testThreeWelcomePagesLeadToHome() {
        let app = launch(welcome: true)
        for page in 1...3 {
            let pageIndicator = app.descendants(matching: .any)["Page \(page) of 3"]
            XCTAssertTrue(pageIndicator.waitForExistence(timeout: 8))
            snapshot(app, "Welcome-\(page)")
            activate(app.buttons["welcome.next"])
        }
        checkHome(app)
        XCTAssertFalse(app.buttons["welcome.next"].exists)
        snapshot(app, "Home")
        activate(app.buttons["Expand player"])
        snapshot(app, "Expanded")
        activate(app.buttons["Shrink player"])
        checkHome(app)
    }

    func testPrivacyAndMicEntry() {
        let app = launch(welcome: true)
        XCTAssertFalse(app.buttons["Participant picture"].exists)
        activate(app.buttons["welcome.next"])
        activate(app.buttons["Back"])
        activate(app.buttons["Skip"])
        checkHome(app)
        activate(app.buttons["About Awaaz and example phrases"])
        XCTAssertTrue(app.buttons["about.privacy"].waitForExistence(timeout: 8))
        snapshot(app, "About")
        activate(app.buttons["about.privacy"])
        XCTAssertTrue(app.staticTexts["Your conversation"].waitForExistence(timeout: 5))
        snapshot(app, "Privacy")
        activate(app.buttons["Close"])
    }

    private func focusMessage(_ input: XCUIElement, in app: XCUIApplication) {
        activate(input)
        #if os(iOS)
        // MessageField exposes Done only while focused. A sheet can appear in
        // the accessibility tree before it finishes accepting touches.
        if !app.buttons["Done"].waitForExistence(timeout: 2) {
            activate(input)
            XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        }
        #endif
    }

    func testMarathiAndClearingTheConversation() {
        let app = launch()
        activate(app.buttons["home.type"])
        let input = app.descendants(matching: .any)["message.input"]
        focusMessage(input, in: app)
        input.typeText("मला पाणी पाहिजे")
        activate(app.buttons["message.submit"])
        XCTAssertTrue(app.staticTexts["Marathi"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["I need water"].exists)
        activate(app.buttons["home.reply"])
        activate(app.buttons["reply.type"])
        focusMessage(input, in: app)
        input.typeText("Yes")
        activate(app.buttons["Show text"])
        XCTAssertTrue(app.buttons["Edit reply"].waitForExistence(timeout: 5))
        snapshot(app, "ReplyResult")
        activate(app.buttons["Close"])
        let reply = app.staticTexts["Reply — Yes"]
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        activate(app.buttons["Edit sentence"])
        XCTAssertTrue(app.buttons["message.submit"].waitForExistence(timeout: 5))
        snapshot(app, "Edit")
        activate(app.buttons["message.submit"])
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        activate(app.buttons["Clear conversation"])
        activate(app.buttons["Cancel"])
        XCTAssertTrue(reply.exists)
        activate(app.buttons["Clear conversation"])
        activate(app.buttons["confirm.clear"].firstMatch)
        XCTAssertTrue(app.staticTexts["Hello!"].waitForExistence(timeout: 5))
        checkHome(app)
        XCTAssertFalse(reply.exists)
        XCTAssertFalse(app.buttons["Clear conversation"].exists)
    }

    func testTypedHindiProducesSignsAndPlaybackControls() {
        let app = launch()
        activate(app.buttons["home.type"])
        let input = app.descendants(matching: .any)["message.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Try a sentence"].waitForExistence(timeout: 4))
        snapshot(app, "Type")
        focusMessage(input, in: app)
        let phrase = "मुझे पानी चाहिए"
        input.typeText(phrase)
        let submit = app.buttons["message.submit"]
        activate(submit)
        XCTAssertTrue(app.staticTexts["Hindi"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["I need water"].exists)
        XCTAssertTrue(app.staticTexts[phrase].exists)
        XCTAssertTrue(app.staticTexts["Indian Sign Language · 3 signs"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sliders["Playback position"].exists)
        snapshot(app, "HindiResult")
    }

    func testLongPlaybackAndExpansion() {
        let app = launch()
        activate(app.buttons["home.type"])
        let input = app.descendants(matching: .any)["message.input"]
        focusMessage(input, in: app)
        input.typeText("I need water. Where is the hospital? Please help me. Thank you.")
        activate(app.buttons["message.submit"])
        XCTAssertTrue(app.staticTexts["I need water. Where is the hospital? Please help me. Thank you."].waitForExistence(timeout: 8))
        if !app.buttons["Pause"].waitForExistence(timeout: 2) {
            activate(app.buttons["Play"])
        }
        activate(app.buttons["Pause"])
        let speed = app.buttons["Change speed"]
        let previous = speed.value as? String
        activate(speed)
        XCTAssertNotEqual(previous, speed.value as? String)
        activate(app.buttons["Play"])
        activate(app.buttons["Pause"])
        activate(app.buttons["Expand player"])
        XCTAssertTrue(app.buttons["Shrink player"].waitForExistence(timeout: 5))
        snapshot(app, "ExpandedSettled")
        activate(app.buttons["Shrink player"])
        checkHome(app)
    }

    #if os(macOS)
    func testCorrection() {
        let app = launch()
        activate(app.buttons["home.reply"])
        activate(app.buttons["reply.type"])
        let field = app.descendants(matching: .any)["message.input"]
        activate(field)
        field.typeText("Yes")
        activate(app.buttons["Show text"])
        activate(app.buttons["Edit reply"])
        activate(field)
        app.typeKey("a", modifierFlags: .command)
        field.typeText("No")
        activate(app.buttons["Show text"])
        activate(app.buttons["Done"])
        XCTAssertTrue(app.staticTexts["Reply — No"].waitForExistence(timeout: 5))
        snapshot(app, "Correction")
        XCTAssertFalse(app.staticTexts["Reply — Yes"].exists)
    }
    #endif

    #if targetEnvironment(simulator)
    func testMicToVoiceDemo() {
        let app = launch(welcome: true)
        activate(app.buttons["Skip"])
        activate(app.buttons["home.speak"])
        activate(app.buttons["Voice demo"])
        RunLoop.current.run(until: Date().addingTimeInterval(0.7))
        XCTAssertTrue(app.staticTexts["Sample speech · Microphone off"].exists)
        snapshot(app, "SpeechDemo")
        XCTAssertTrue(app.staticTexts["Indian Sign Language · 2 signs"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["conversation.message"].label == "Hello, how are you?")
        XCTAssertTrue(app.buttons["home.speak"].waitForExistence(timeout: 5))
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        snapshot(app, "Complete greeting")
    }
    #endif

    func testCameraFreeDemo() {
        let app = launch()
        activate(app.buttons["home.speak"])
        activate(app.buttons["speech.sign"])
        activate(app.buttons["reply.demo"])
        let play = app.buttons["reply.reference.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 8))
        let caption = app.descendants(matching: .any)["reply.narration"].firstMatch
        XCTAssertTrue(caption.exists)
        snapshot(app, "Demo")
        activate(play)
        let paused = expectation(for: NSPredicate(format: "label == %@", "Play sign"), evaluatedWith: play)
        wait(for: [paused], timeout: 4)
        XCTAssertFalse(app.staticTexts["reply.message"].exists)
        activate(play)
        let hospital = expectation(for: NSPredicate(format: "label CONTAINS %@", "Where is the hospital?"), evaluatedWith: caption)
        wait(for: [hospital], timeout: 25)
        snapshot(app, "Narrated")
        let result = app.staticTexts["reply.message"]
        XCTAssertTrue(result.waitForExistence(timeout: 35))
        XCTAssertEqual(result.label, "Hello! I need help. Where is the hospital? I need medicine. Thank you.")
        XCTAssertFalse(app.buttons["Stop voice"].exists)
        snapshot(app, "Spoken")
        activate(app.buttons["reply.replay"])
        XCTAssertTrue(play.waitForExistence(timeout: 8))
        activate(app.buttons["Back to signing"])
        XCTAssertTrue(app.buttons["reply.demo"].waitForExistence(timeout: 6))
    }

    func testVoiceAndSigningSheets() {
        let app = launch()
        activate(app.buttons["home.speak"])
        #if targetEnvironment(simulator)
        XCTAssertTrue(app.buttons["Start listening"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Start listening"].isEnabled)
        snapshot(app, "Speech")
        #endif
        activate(app.buttons["Close"])
        activate(app.buttons["home.reply"])
        #if targetEnvironment(simulator)
        XCTAssertTrue(app.buttons["Start camera"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Start camera"].isEnabled)
        #endif
        snapshot(app, "Signing")
        activate(app.buttons["reply.reference"])
        activate(app.buttons["reply.reference.play"])
        snapshot(app, "Examples")
        #if os(iOS)
        if !app.buttons["reply.type"].isHittable { app.swipeUp() }
        #endif
        activate(app.buttons["reply.type"])
        XCTAssertTrue(app.descendants(matching: .any)["message.input"].waitForExistence(timeout: 5))
        snapshot(app, "TypeReply")
        activate(app.buttons["Close"])
        checkHome(app)
    }

    #if os(iOS)
    func testConversationAccessibility() {
        let app = launch()
        checkHome(app)
        if app.buttons["Pause"].exists { activate(app.buttons["Pause"]) }
        let cue = app.descendants(matching: .any)["conversation.cue"]
        XCTAssertTrue(cue.label.hasPrefix("Mira signing"))
        XCTAssertEqual(app.buttons["home.type"].label, "Type")
        XCTAssertEqual(app.buttons["home.speak"].label, "Speak")
        XCTAssertEqual(app.buttons["home.reply"].label, "Sign")
        let position = app.sliders["Playback position"]
        XCTAssertTrue(position.isHittable)
        position.adjust(toNormalizedSliderPosition: 0.85)
        XCTAssertTrue(cue.label.contains("how are you"))
        XCTAssertTrue(app.buttons["Play"].exists)
        XCTAssertTrue(app.buttons["Change speed"].isHittable)
        XCTAssertTrue(app.buttons["Edit sentence"].isHittable)
        XCTAssertTrue(app.buttons["Expand player"].isHittable)
    }

    func testHomeFitsPortraitAndLandscape() {
        let device = XCUIDevice.shared
        let initial = device.orientation
        defer { device.orientation = initial }
        let app = launch()
        for orientation in [UIDeviceOrientation.portrait, .landscapeRight] {
            device.orientation = orientation
            checkHome(app)
            snapshot(app, orientation == .portrait ? "CompactPortrait" : "Landscape")
            let window = app.windows.firstMatch.frame
            for id in ["home.type", "home.speak", "home.reply"] {
                let button = app.buttons[id]
                XCTAssertTrue(button.isHittable)
                XCTAssertGreaterThanOrEqual(button.frame.minY, window.minY)
                XCTAssertLessThanOrEqual(button.frame.maxY, window.maxY + 1)
            }
        }
    }

    func testLargestDynamicTypeAndRotation() {
        let app = launch(largeText: true)
        checkHome(app)
        snapshot(app, "LargestType")
        let initial = XCUIDevice.shared.orientation
        defer { XCUIDevice.shared.orientation = initial }
        XCUIDevice.shared.orientation = .landscapeLeft
        checkHome(app)
        snapshot(app, "LargestTypeLandscape")
        if !app.buttons["home.type"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["home.type"].isHittable)
        activate(app.buttons["home.type"])
        XCTAssertTrue(app.descendants(matching: .any)["message.input"].waitForExistence(timeout: 8))
        activate(app.buttons["Close"])
        checkHome(app)
    }
    #if targetEnvironment(simulator) && compiler(>=6.4)
    func testDuoFoldTransitions() throws {
        guard #available(iOS 27.1, *), let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("Requires iPhone Duo Simulator")
        }
        let original = hinge.angle
        defer { hinge.angle = original }
        let app = launch(welcome: true)
        hinge.angle = .pi
        let window = app.windows.firstMatch
        let unfolded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { window.frame.width > 700 }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [unfolded], timeout: 20), .completed)
        XCTAssertTrue(app.buttons["welcome.next"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Skip"].isHittable)
        snapshot(app, "DuoOpenWelcome")
        activate(app.buttons["Skip"])
        XCTAssertTrue(app.buttons["home.type"].waitForExistence(timeout: 8))
        snapshot(app, "DuoOpenHome")
        checkHome(app)
        hinge.angle = .pi / 2
        checkHome(app)
        snapshot(app, "DuoBentHome")
        activate(app.buttons["home.type"])
        XCTAssertTrue(app.descendants(matching: .any)["message.input"].waitForExistence(timeout: 8))
        activate(app.buttons["Close"])
        hinge.angle = 0
        checkHome(app)
        snapshot(app, "DuoClosedHome")
    }
    #endif
    #endif
}
