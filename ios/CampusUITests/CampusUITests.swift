import XCTest

final class CampusUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    func testDay() {
        launch(language: "en")
        let row = app.buttons.matching(identifier: "classRow").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 35), app.debugDescription)
        capture("schedule")
        row.tap()
        tap(app.buttons["Done"])
        tap(app.buttons["Week"])
        capture("week")
        app.swipeUp()
        tap(app.tabBars.buttons["Canteen"])
        let meal = app.buttons.matching(identifier: "mealRow").firstMatch
        XCTAssertTrue(meal.waitForExistence(timeout: 12), app.debugDescription)
        capture("canteen")
        meal.tap()
        tap(app.buttons["Done"])
        tap(app.buttons["Filter"])
        tap(app.buttons["Vegan"])
        capture("vegan")
    }

    func testStudy() {
        launch(language: "de")
        tap(app.tabBars.buttons["Termine"])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Web Engineering")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        capture("termine")
        tap(app.tabBars.buttons["Noten"])
        let module = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Software Engineering")).firstMatch
        XCTAssertTrue(module.waitForExistence(timeout: 20), app.debugDescription)
        capture("noten")
        module.tap()
        capture("modul")
        tap(app.tabBars.buttons["Einstellungen"])
        capture("einstellungen")
    }

    private func launch(language: String) {
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "de" ? "de_DE" : "en_GB"]
        app.launch()
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 25), app.debugDescription)
        element.tap()
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
