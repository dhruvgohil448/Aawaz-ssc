import XCTest

@MainActor
final class AwaazUITests: XCTestCase {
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
        XCTAssertTrue(element.isEnabled, "Disabled \(element)", file: file, line: line)
        #if os(macOS)
        element.click()
        #else
        element.tap()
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
        XCTAssertFalse(app.buttons["home.type"].exists)
        activate(app.buttons["home.mic"])
        activate(app.buttons["Close"])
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
        activate(app.buttons["home.mic"])
        activate(app.buttons["Close"])
        activate(app.buttons["About Awaaz and example phrases"])
        activate(app.buttons["about.privacy"])
        XCTAssertTrue(app.staticTexts["Your conversation"].waitForExistence(timeout: 5))
        activate(app.buttons["Close"])
    }

    func testMarathiAndClearingTheConversation() {
        let app = launch()
        activate(app.buttons["home.type"])
        let input = app.descendants(matching: .any)["message.input"]
        activate(input)
        input.typeText("मला पाणी पाहिजे")
        activate(app.buttons["message.submit"])
        XCTAssertTrue(app.staticTexts["Marathi"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["I need water"].exists)
        activate(app.buttons["home.reply"])
        activate(app.buttons["reply.type"])
        activate(input)
        input.typeText("Yes")
        activate(app.buttons["Show text"])
        activate(app.buttons["Close"])
        let reply = app.staticTexts["Reply — Yes"]
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        activate(app.buttons["Edit sentence"])
        activate(app.buttons["message.submit"])
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        activate(app.buttons["Clear conversation"])
        activate(app.buttons["Cancel"])
        XCTAssertTrue(reply.exists)
        activate(app.buttons["Clear conversation"])
        activate(app.buttons["confirm.clear"].firstMatch)
        XCTAssertTrue(app.buttons["home.mic"].waitForExistence(timeout: 5))
        XCTAssertFalse(reply.exists)
        XCTAssertFalse(app.buttons["Clear conversation"].exists)
    }

    func testTypedHindiProducesSignsAndPlaybackControls() {
        let app = launch()
        activate(app.buttons["home.type"])
        let input = app.descendants(matching: .any)["message.input"]
        activate(input)
        let phrase = "मुझे पानी चाहिए"
        input.typeText(phrase)
        let submit = app.buttons["message.submit"]
        activate(submit)
        XCTAssertTrue(app.staticTexts["Hindi"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["I need water"].exists)
        XCTAssertTrue(app.staticTexts[phrase].exists)
        XCTAssertTrue(app.staticTexts["Indian Sign Language · 3 signs"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sliders["Playback position"].exists)
    }

    func testLongPlaybackAndExpansion() {
        let app = launch()
        activate(app.buttons["home.type"])
        let input = app.descendants(matching: .any)["message.input"]
        activate(input)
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
        activate(app.buttons["home.mic"])
        activate(app.buttons["Voice demo"])
        XCTAssertTrue(app.staticTexts["Indian Sign Language · 2 signs"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["conversation.message"].label == "Hello, how are you?")
        snapshot(app, "Complete greeting")
    }
    #endif

    func testCameraFreeDemo() {
        let app = launch()
        activate(app.buttons["home.speak"])
        activate(app.buttons["speech.sign"])
        activate(app.buttons["reply.demo"])
        XCTAssertTrue(app.staticTexts["Demo · Camera off · Hello"].waitForExistence(timeout: 12))
    }

    func testVoiceAndSigningSheets() {
        let app = launch()
        activate(app.buttons["home.speak"])
        #if targetEnvironment(simulator)
        XCTAssertTrue(app.buttons["Start listening"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Start listening"].isEnabled)
        #endif
        activate(app.buttons["Close"])
        activate(app.buttons["home.reply"])
        #if targetEnvironment(simulator)
        XCTAssertTrue(app.buttons["Start camera"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Start camera"].isEnabled)
        #endif
        activate(app.buttons["reply.reference"])
        activate(app.buttons["reply.reference.play"])
        #if os(iOS)
        if !app.buttons["reply.type"].isHittable { app.swipeUp() }
        #endif
        activate(app.buttons["reply.type"])
        XCTAssertTrue(app.descendants(matching: .any)["message.input"].waitForExistence(timeout: 5))
        activate(app.buttons["Close"])
        checkHome(app)
    }

    #if os(iOS)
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
        activate(app.buttons["home.mic"])
        activate(app.buttons["Close"])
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
