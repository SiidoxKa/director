import AppIntents
import XCTest

final class DirectorUITests: XCTestCase {
    @MainActor private func launch() -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-director-ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }
    @MainActor private func waitForStableButton(_ button: XCUIElement) {
        var previous = CGRect.zero
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                guard button.exists, button.isHittable else { return false }
                let current = button.frame
                defer { previous = current }
                return current == previous && current.width > 0
            }, object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 8), .completed)
    }
    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        if element.waitForExistence(timeout: 1), element.isHittable { return }
        for _ in 0..<18 {
            if element.exists && element.isHittable { return }
            let lists = app.collectionViews.allElementsBoundByIndex
            if let list = lists.last {
                let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.75))
                let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.45))
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
            } else {
                app.swipeUp(velocity: .slow)
            }
        }
    }
    @MainActor func testTabsSettingsPaywallAndNightMode() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["home-viewfinder"].waitForExistence(timeout: 10))
        XCTAssertGreaterThan(app.frame.height, app.frame.width)
        attach(app, name: "Portrait Home")
        app.buttons["home-viewfinder"].tap()
        XCTAssertTrue(app.buttons["camera-setup"].waitForExistence(timeout: 5))
        // The landscape-only camera rotates on open; tap only once it has settled.
        let wide = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.frame.width > app.frame.height }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [wide], timeout: 8), .completed)
        waitForStableButton(app.buttons["camera-setup"])
        app.buttons["camera-setup"].tap()
        XCTAssertTrue(app.navigationBars["Camera setup"].waitForExistence(timeout: 5))
        let locked = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sony VENICE")).firstMatch
        reveal(locked, in: app)
        locked.tap()
        XCTAssertTrue(app.navigationBars["Director Pro"].waitForExistence(timeout: 5))
        app.navigationBars["Director Pro"].buttons["Done"].tap()
        app.navigationBars["Camera setup"].buttons["Done"].tap()
        app.buttons["tool-home"].tap()
        // Home returns to portrait after the landscape-only camera.
        if !isRegularWidth(app) {
            let upright = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in app.frame.height > app.frame.width }, object: app)
            XCTAssertEqual(XCTWaiter.wait(for: [upright], timeout: 8), .completed)
        }
        waitForStableButton(app.buttons["home-sun"])
        app.buttons["home-sun"].tap()
        XCTAssertTrue(app.buttons["Current GPS"].waitForExistence(timeout: 5))
        app.buttons["settings"].tap()
        let name = app.textFields["profile-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Integration director")
        app.buttons["Done"].tap()
        app.buttons["settings"].tap()
        XCTAssertEqual(app.textFields["profile-name"].value as? String, "Integration director")
        // Dark is the default; turning the switch off must stick across reopening Settings.
        setDarkMode(false, in: app)
        XCTAssertEqual(app.switches["dark-mode"].value as? String, "0")
        attach(app, name: "Light settings")
        app.buttons["Done"].tap()
        app.buttons["settings"].tap()
        XCTAssertTrue(app.switches["dark-mode"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["dark-mode"].value as? String, "0")
        // Appearance lives in UserDefaults; turn Dark back on, the default, so later runs and screenshots start dark.
        setDarkMode(true, in: app)
        XCTAssertEqual(app.switches["dark-mode"].value as? String, "1")
        let pro = app.buttons["explore-pro"]
        reveal(pro, in: app)
        pro.tap()
        XCTAssertTrue(app.buttons["pro.yearly"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["pro.lifetime"].exists)
        attach(app, name: "Paywall")
    }
    @MainActor func testFrenchLanguageUpdatesTheApp() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 10))
        app.buttons["settings"].tap()
        let language = app.buttons["language"]
        reveal(language, in: app)
        language.tap()
        app.buttons["Français"].tap()
        XCTAssertTrue(app.navigationBars["Réglages"].waitForExistence(timeout: 5))
        attach(app, name: "French settings")
        app.buttons["Terminé"].tap()
        XCTAssertTrue(app.buttons["home-scout"].label.contains("Repérage"))
        XCTAssertTrue(app.buttons["home-viewfinder"].label.contains("Viseur"))
        app.buttons["home-sun"].tap()
        XCTAssertTrue(app.buttons["Position GPS actuelle"].waitForExistence(timeout: 5))
    }
    @MainActor func testProjectLocationChecklistPersistenceAndFreeQuota() throws {
        let app = launch()
        app.buttons["home-scout"].tap()
        let create = app.buttons["new-project"]
        reveal(create, in: app)
        XCTAssertTrue(create.exists)
        create.tap()
        let title = app.textFields["project-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Integration shoot")
        app.buttons["save-project"].tap()
        app.staticTexts["Integration shoot"].tap()
        XCTAssertTrue(app.navigationBars["Integration shoot"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["new-location"].waitForExistence(timeout: 5))
        for name in ["Rooftop", "Street", "House"] {
            let add = app.buttons["new-location"]
            reveal(add, in: app)
            add.tap()
            let field = app.textFields["location-name"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(name)
            app.buttons["save-location"].tap()
            XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        }
        reveal(app.staticTexts["Rooftop"], in: app)
        app.staticTexts["Rooftop"].tap()
        let contact = app.textFields["Contact person"]
        reveal(contact, in: app)
        contact.tap()
        contact.typeText("Location manager")
        app.buttons["keyboard-dismiss"].tap()
        let power = app.switches["checklist-power"]
        reveal(power, in: app)
        power.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        reveal(power, in: app)
        XCTAssertEqual(power.value as? String, "1")
        goBack(app)
        let rooftop = app.staticTexts["Rooftop"]
        reveal(rooftop, in: app)
        rooftop.tap()
        let restored = app.textFields["Contact person"]
        reveal(restored, in: app)
        XCTAssertEqual(restored.value as? String, "Location manager")
        let restoredPower = app.switches["checklist-power"]
        reveal(restoredPower, in: app)
        XCTAssertEqual(restoredPower.value as? String, "1")
        attach(app, name: "Location checklist")
        goBack(app)
        let fourth = app.buttons["new-location"]
        reveal(fourth, in: app)
        fourth.tap()
        XCTAssertTrue(app.navigationBars["Director Pro"].waitForExistence(timeout: 5))
    }
    @MainActor func testArabicLocaleUsesRightToLeftLayout() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-director-ui-testing", "-AppleLanguages", "(ar)", "-AppleLocale", "ar_MA"]
        app.launch()
        let settings = app.buttons["settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        XCTAssertLessThan(settings.frame.midX, app.frame.width / 2)
        attach(app, name: "RTL layout")
    }
    @MainActor func testPortraitHomeLandscapeOnlyCameraAndLensAngles() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["home-viewfinder"].waitForExistence(timeout: 10))
        XCTAssertGreaterThan(app.frame.height, app.frame.width)
        XCTAssertTrue(app.buttons["home-sun"].isHittable)
        XCTAssertTrue(app.buttons["home-scout"].isHittable)
        app.buttons["home-viewfinder"].tap()
        XCTAssertTrue(app.buttons["camera-setup"].waitForExistence(timeout: 5))
        // The viewfinder turns the interface sideways on its own while the phone is upright,
        // except on screens that ignore orientation locks (iPhone Duo inner display, iPad).
        if !isRegularWidth(app) {
            let wide = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in app.frame.width > app.frame.height }, object: app)
            XCTAssertEqual(XCTWaiter.wait(for: [wide], timeout: 8), .completed)
        }
        waitForStableButton(app.buttons["tool-home"])
        XCTAssertTrue(app.buttons["capture"].isHittable)
        XCTAssertGreaterThan(app.otherElements["viewfinder-stage"].frame.height, app.frame.height * 0.95)
        XCTAssertGreaterThan(app.otherElements["viewfinder-stage"].frame.width, app.frame.width * 0.95)
        let canvas = app.otherElements["viewfinder-stage"].frame
        app.buttons["hide-camera-controls"].tap()
        XCTAssertFalse(app.buttons["camera-setup"].exists)
        XCTAssertEqual(app.otherElements["viewfinder-stage"].frame, canvas)
        app.buttons["show-camera-controls"].tap()
        let fifty = app.buttons["focal-50"]
        if fifty.isHittable {
            fifty.tap()
        } else {
            app.otherElements["viewfinder-stage"].swipeLeft()
            app.otherElements["viewfinder-stage"].swipeLeft()
        }
        XCTAssertEqual(app.staticTexts["selected-focal"].label, "50")
        XCTAssertEqual(app.staticTexts["target-fov"].label, "H 39.2°  V 22.6°")
        // Camera kits: save the current FX3 setup from the landscape camera.
        app.buttons["camera-kits"].tap()
        XCTAssertTrue(app.buttons["save-camera-kit"].waitForExistence(timeout: 5))
        app.buttons["save-camera-kit"].tap()
        let kitAlert = app.alerts["Save camera kit"]
        XCTAssertTrue(kitAlert.waitForExistence(timeout: 5))
        XCTAssertTrue(kitAlert.textFields.firstMatch.exists)
        kitAlert.buttons["Save"].firstMatch.tap()
        let savedKit = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sony FX3")).firstMatch
        XCTAssertTrue(savedKit.waitForExistence(timeout: 5))
        app.buttons["Close camera kits"].tap()
        XCTAssertFalse(app.buttons["capture"].isEnabled)
        attach(app, name: "Landscape director viewfinder")
        XCUIDevice.shared.orientation = .landscapeRight
        waitForStableButton(app.buttons["tool-home"])
        XCTAssertTrue(app.buttons["camera-setup"].isHittable)
        app.buttons["tool-home"].tap()
        XCTAssertFalse(app.buttons["camera-setup"].exists)
        XCTAssertTrue(app.buttons["home-viewfinder"].waitForExistence(timeout: 5))
        if !isRegularWidth(app) {
            let upright = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in app.frame.height > app.frame.width }, object: app)
            XCTAssertEqual(XCTWaiter.wait(for: [upright], timeout: 8), .completed)
        }
        app.buttons["home-viewfinder"].tap()
        XCTAssertTrue(app.buttons["camera-setup"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["selected-focal"].label, "50")
        app.buttons["tool-home"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["home-viewfinder"].waitForExistence(timeout: 10))
        XCTAssertGreaterThan(app.frame.height, app.frame.width)
        app.buttons["home-sun"].tap()
        XCTAssertTrue(app.buttons["Current GPS"].waitForExistence(timeout: 5))
        app.buttons["tool-home"].tap()
        app.buttons["home-scout"].tap()
        XCTAssertTrue(app.navigationBars["Scout"].waitForExistence(timeout: 5))
        app.buttons["tool-home"].tap()
        XCTAssertTrue(app.buttons["home-viewfinder"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .portrait
    }
    @MainActor func testScoutHeroActionsNavigateIndependently() throws {
        let app = launch()
        app.buttons["home-scout"].tap()
        let library = app.buttons["open-location-library"]
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        library.tap()
        XCTAssertTrue(app.navigationBars["Location Library"].waitForExistence(timeout: 5))
        goBack(app)
        app.buttons["start-scouting"].tap()
        XCTAssertTrue(app.navigationBars["Director Pro"].waitForExistence(timeout: 5))
    }
    // Store screenshots with real content entered through the UI (never shipped
    // data). Named "Store-…" so they can be exported from the result bundle.
    @MainActor func testStoreScreenshots() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["home-scout"].waitForExistence(timeout: 10))
        sleep(2)
        attach(app, name: "Store-1-Home")
        app.buttons["home-scout"].tap()
        let create = app.buttons["new-project"]
        reveal(create, in: app)
        create.tap()
        let title = app.textFields["project-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Desert western")
        app.buttons["save-project"].tap()
        app.staticTexts["Desert western"].tap()
        XCTAssertTrue(app.buttons["new-location"].waitForExistence(timeout: 5))
        let add = app.buttons["new-location"]
        reveal(add, in: app)
        add.tap()
        let field = app.textFields["location-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Dune ridge")
        app.buttons["save-location"].tap()
        XCTAssertTrue(app.staticTexts["Dune ridge"].waitForExistence(timeout: 5))
        app.staticTexts["Dune ridge"].firstMatch.tap()
        let shot = app.textFields["new-shot"]
        reveal(shot, in: app)
        for line in ["Wide: rider crests the ridge", "Mid: dust in backlight", "Close: eyes at golden hour"] {
            shot.tap()
            shot.typeText(line + "\n")
        }
        attach(app, name: "Store-2-Shot-list")
        // Scout home with content, for design review.
        goBack(app)
        goBack(app)
        XCTAssertTrue(app.navigationBars["Scout"].waitForExistence(timeout: 5))
        sleep(1)
        attach(app, name: "Tour-Scout-Filled")
    }

    // Design review captures: Home and Sun & Moon in light and dark appearance.
    @MainActor func testDesignTourLightAndDark() throws {
        let app = launch()
        for mode in ["Light", "Dark"] {
            app.buttons["settings"].tap()
            setDarkMode(mode == "Dark", in: app)
            app.buttons["Done"].tap()
            XCTAssertTrue(app.buttons["home-sun"].waitForExistence(timeout: 5))
            sleep(1)
            attach(app, name: "Tour-\(mode)-Home")
            app.buttons["home-sun"].tap()
            XCTAssertTrue(app.buttons["Current GPS"].waitForExistence(timeout: 5))
            sleep(2)
            attach(app, name: "Tour-\(mode)-Sun-1")
            app.swipeUp()
            sleep(1)
            attach(app, name: "Tour-\(mode)-Sun-2")
            app.swipeUp()
            sleep(1)
            attach(app, name: "Tour-\(mode)-Sun-3")
            app.buttons["tool-home"].tap()
            app.buttons["home-scout"].tap()
            XCTAssertTrue(app.navigationBars["Scout"].waitForExistence(timeout: 5))
            sleep(1)
            attach(app, name: "Tour-\(mode)-Scout")
            app.buttons["tool-home"].tap()
            app.buttons["settings"].tap()
            XCTAssertTrue(app.switches["dark-mode"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.switches["dark-mode"].value as? String, mode == "Dark" ? "1" : "0")
            attach(app, name: "Tour-\(mode)-Settings")
            app.buttons["Done"].tap()
        }
        // Leave the default (Dark) for later runs; the tour already ends there.
        app.buttons["settings"].tap()
        setDarkMode(true, in: app)
        app.buttons["Done"].tap()
    }

    // First run: choose the camera, see the offer, continue free, land in the viewfinder framed for it.
    @MainActor func testOnboardingCameraChoiceOpensFramedViewfinder() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = [
            "-director-ui-testing", "-director-onboarding-test", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        XCTAssertTrue(app.staticTexts["What do you shoot on?"].waitForExistence(timeout: 10))
        let red = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "ALEXA 35")).firstMatch
        XCTAssertTrue(red.waitForExistence(timeout: 5))
        red.tap()
        attach(app, name: "Store-3-Onboarding-camera")
        app.buttons["onboarding-next"].tap()
        app.buttons["onboarding-next"].tap()
        let free = app.buttons["continue-free"]
        XCTAssertTrue(free.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["purchase"].exists)
        attach(app, name: "Store-4-Offer")
        // The purchase button in view, for the subscription review screenshot.
        app.swipeUp()
        sleep(1)
        attach(app, name: "Review-Paywall")
        free.tap()
        let setup = app.buttons["camera-setup"]
        XCTAssertTrue(setup.waitForExistence(timeout: 15))
        XCTAssertTrue((setup.value as? String ?? "").contains("ALEXA 35"), setup.value as? String ?? "")
    }

    // A shared camera kit link asks to add the kit over whatever is open (Home, a tool,
    // Settings) without closing it, and every later link asks again.
    @MainActor func testKitLinkAsksOverOpenScreens() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["home-sun"].waitForExistence(timeout: 10))
        func ask(_ name: String, answer: String) {
            // Through the system, as a scanned QR code would; app.open(_:) relaunches the app.
            XCUIDevice.shared.system.open(kitURL(name))
            let alert = app.alerts["Add camera kit?"]
            XCTAssertTrue(alert.waitForExistence(timeout: 8), "No kit question for \(name)")
            XCTAssertTrue(alert.staticTexts[name].exists)
            alert.buttons[answer].tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        }
        ask("Home kit", answer: "Cancel")
        app.buttons["home-sun"].tap()
        let home = app.buttons["tool-home"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        ask("Tool kit", answer: "Cancel")
        XCTAssertTrue(home.exists, "The open tool must stay open")
        ask("Second kit", answer: "Add")
        app.buttons["settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        ask("Settings kit", answer: "Cancel")
        XCTAssertTrue(app.navigationBars["Settings"].exists, "Settings must stay open")
    }
    // director://kit with a minimal kit; missing fields fall back to the defaults.
    private func kitURL(_ name: String) -> URL {
        let json = try? JSONSerialization.data(withJSONObject: ["name": name])
        let encoded = (json ?? Data()).base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return URL(string: "director://kit?d=\(encoded)")!
    }
    // Back navigation that also works on iPhone Duo's inner screen, where iOS 27.1
    // moves toolbar buttons into vertical side bars instead of the top bar.
    @MainActor private func goBack(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        if back.exists && back.isHittable {
            back.tap()
        } else {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        }
    }
    // Settings' Dark mode switch. Form toggles do not always flip on a row-centre tap, so tap
    // the switch itself, then its trailing edge, and only when the value differs.
    @MainActor private func setDarkMode(_ on: Bool, in app: XCUIApplication) {
        let toggle = app.switches["dark-mode"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let target = on ? "1" : "0"
        func flipped(within timeout: TimeInterval) -> Bool {
            let expectation = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in toggle.value as? String == target }, object: toggle)
            return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
        }
        if toggle.value as? String == target { return }
        let inner = toggle.switches.firstMatch
        if inner.exists { inner.tap() } else { toggle.tap() }
        if flipped(within: 2) { return }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        XCTAssertTrue(flipped(within: 5), "Dark mode switch did not turn \(on ? "on" : "off")")
    }
    // iPhone Duo's inner screen and iPad are regular width and ignore orientation locks.
    @MainActor private func isRegularWidth(_ app: XCUIApplication) -> Bool { min(app.frame.width, app.frame.height) > 600 }
    @MainActor private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
