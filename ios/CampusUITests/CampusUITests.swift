import XCTest

final class CampusUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    func testDay() {
        launch(language: "en")
        let row = button(containing: "Software Engineering")
        XCTAssertTrue(row.waitForExistence(timeout: 35), app.debugDescription)
        capture("schedule")
        let weekday = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Mon'")).firstMatch
        XCTAssertGreaterThanOrEqual(
            weekday.frame.minY, app.buttons["Settings"].frame.maxY, "The weekdays start below the toolbar")
        onScreen("Software Engineering").tap()
        capture("class")
        tap(app.buttons["Done"])
        // Today only shows up away from the current week.
        let today = app.buttons["Today"]
        XCTAssertFalse(today.exists)
        app.swipeLeft()
        XCTAssertTrue(today.waitForExistence(timeout: 12), app.debugDescription)
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        capture("next-week")
        tap(today)
        XCTAssertTrue(today.waitForNonExistence(timeout: 12))
        XCTAssertTrue(row.waitForExistence(timeout: 12))
    }

    func testCanteen() {
        launch(language: "en")
        tap(app.tabBars.buttons["Canteen"])
        let meal = button(containing: "Kichererbsencurry")
        XCTAssertTrue(meal.waitForExistence(timeout: 12), app.debugDescription)
        capture("canteen")
        // Swiping the meals changes the day and skips the weekend, also
        // after it was open. On a weekend the app itself starts there.
        tap(onScreen("Sunday"))
        tap(onScreen("Friday"))
        app.swipeLeft()
        settle()
        XCTAssertTrue(onScreen("Monday").isSelected, app.debugDescription)
        XCTAssertTrue(meal.waitForExistence(timeout: 12))
        capture("canteen-monday")
        app.swipeRight()
        settle()
        XCTAssertTrue(onScreen("Friday").isSelected, app.debugDescription)
        onScreen("Kichererbsencurry").tap()
        capture("meal")
        tap(app.buttons["Done"])
        // The strip keeps up when the next swipe starts before the last one ends.
        app.swipeRight(velocity: .fast)
        app.swipeRight(velocity: .fast)
        settle()
        #if ISIM
            // isim doesn't expose the heading of a list section.
            XCTAssertTrue(onScreen("Wednesday").isSelected, app.debugDescription)
        #else
            let shown = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'day '"))
                .allElementsBoundByIndex.first { app.frame.contains($0.frame) }
            XCTAssertTrue(shown.map { app.buttons[$0.label].isSelected } ?? false, app.debugDescription)
        #endif
        capture("canteen-fast")
        tap(onScreen("Friday"))
        tap(app.buttons["Filter"])
        #if ISIM
            tap(app.buttons["menu-Vegan"])
        #else
            tap(app.buttons["Vegan"])
        #endif
        XCTAssertTrue(isOnScreen("Kichererbsencurry"))
        XCTAssertFalse(isOnScreen("Grill"))
        capture("vegan")
        // Monday was drawn before the filter changed.
        app.swipeLeft()
        settle()
        XCTAssertTrue(onScreen("Monday").isSelected, app.debugDescription)
        XCTAssertTrue(isOnScreen("Kichererbsencurry"))
        XCTAssertFalse(isOnScreen("Grill"))
        capture("vegan-monday")
        app.swipeRight()
        settle()
        // The filter stays on when the day strip moves to the next week.
        onScreen("Friday").press(forDuration: 0.05, thenDragTo: onScreen("Monday"))
        settle()
        XCTAssertTrue(isOnScreen("Kichererbsencurry"), app.debugDescription)
        XCTAssertFalse(isOnScreen("Grill"))
    }

    func testStudy() {
        launch(language: "de")
        tap(app.tabBars.buttons["Termine"])
        XCTAssertTrue(button(containing: "Web Engineering").waitForExistence(timeout: 20), app.debugDescription)
        capture("termine")
        app.swipeUp(velocity: .slow)
        capture("termine-scrolled")
        tap(app.tabBars.buttons["Noten"])
        let module = button(containing: "Software Engineering")
        XCTAssertTrue(module.waitForExistence(timeout: 20), app.debugDescription)
        capture("noten")
        module.tap()
        capture("modul")
        tap(app.tabBars.buttons["Stundenplan"])
        capture("stundenplan")
        tap(app.buttons["Einstellungen"])
        XCTAssertTrue(app.buttons["Stundenpläne"].waitForExistence(timeout: 8), app.debugDescription)
        capture("einstellungen")
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    // The pages on both sides of the visible one hold the same classes and meals.
    private func onScreen(_ text: String) -> XCUIElement {
        visible(text) ?? button(containing: text)
    }

    private func isOnScreen(_ text: String) -> Bool { visible(text) != nil }

    private func visible(_ text: String) -> XCUIElement? {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text))
            .allElementsBoundByIndex.first { app.frame.contains($0.frame) }
    }

    private func launch(language: String) {
        let locale = language == "de" ? "de_DE" : "en_GB"
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        #if ISIM
            app.launchEnvironment = [
                "ISIM_LANGUAGES": language, "ISIM_LOCALE": locale,
                "ISIM_APPEARANCE": language == "de" ? "dark" : "light",
            ]
        #endif
        app.launch()
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 25), app.debugDescription)
        element.tap()
        settle()
    }

    private func settle() {
        // Leave a beat in the recording for navigation and sheet transitions.
        Thread.sleep(forTimeInterval: 0.8)
    }

    private func capture(_ name: String) {
        #if ISIM
            // The software renderer can need more time for sheet transitions.
            Thread.sleep(forTimeInterval: 2.25)
        #else
            settle()
        #endif
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
