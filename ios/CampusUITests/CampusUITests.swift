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
        row.tap()
        capture("class")
        tap(app.buttons["Done"])
        let range = app.staticTexts["weekRange"]
        let current = range.label
        app.swipeLeft()
        settle()
        XCTAssertNotEqual(range.label, current)
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        tap(app.buttons["Today"])
        XCTAssertEqual(range.label, current)
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        tap(app.tabBars.buttons["Canteen"])
        let meal = button(containing: "Kichererbsencurry")
        XCTAssertTrue(meal.waitForExistence(timeout: 12), app.debugDescription)
        capture("canteen")
        meal.tap()
        capture("meal")
        tap(app.buttons["Done"])
        tap(app.buttons["Filter"])
        #if ISIM
            tap(app.buttons["menu-Vegan"])
        #else
            tap(app.buttons["Vegan"])
        #endif
        XCTAssertTrue(meal.exists)
        XCTAssertFalse(button(containing: "Grill").exists)
        capture("vegan")
        #if ISIM
            // isim exposes the entire date picker row as one accessibility element.
            let dates = button(containing: "Next week")
            let previous = dates.label
            dates.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.19)).tap()
            settle()
            XCTAssertNotEqual(dates.label, previous)
        #else
            tap(app.buttons["Next week"])
        #endif
        XCTAssertTrue(meal.waitForExistence(timeout: 12))
        XCTAssertFalse(button(containing: "Grill").exists)
    }

    func testStudy() {
        launch(language: "de")
        tap(app.tabBars.buttons["Termine"])
        XCTAssertTrue(button(containing: "Web Engineering").waitForExistence(timeout: 20), app.debugDescription)
        capture("termine")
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
