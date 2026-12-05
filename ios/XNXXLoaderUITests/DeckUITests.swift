import XCTest

final class DeckUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testStageRestoreAndTabs() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetSession", "1", "-deckTab", "patches"]
        app.launch()

        let stage = app.buttons["Stage PECHO ANTENA"]
        XCTAssertTrue(stage.waitForExistence(timeout: 25), "patch card did not appear")

        stage.tap()
        let restore = app.buttons["Restore PECHO ANTENA"]
        XCTAssertTrue(restore.waitForExistence(timeout: 10), "stage did not produce a restore button")
        XCTAssertTrue(app.staticTexts["1 staged"].firstMatch.exists, "header did not update")

        tab(app, "Session").tap()
        XCTAssertTrue(app.staticTexts["1 staged"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["PECHO ANTENA"].firstMatch.exists, "session row missing")

        let restoreRow = app.buttons["Restore PECHO ANTENA"]
        XCTAssertTrue(restoreRow.waitForExistence(timeout: 10), "session restore button missing")
        restoreRow.tap()
        XCTAssertTrue(app.staticTexts["Nothing staged"].waitForExistence(timeout: 10), "restore did not clear the session")

        tab(app, "Device").tap()
        XCTAssertTrue(app.staticTexts["DEVICE INFO"].waitForExistence(timeout: 10))

        tab(app, "Routes").tap()
        XCTAssertTrue(app.staticTexts["SANDBOX ROUTES"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["checkm8 + unc0ver"].waitForExistence(timeout: 10))
    }

    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let inTabBar = app.tabBars.buttons[name]
        if inTabBar.exists {
            return inTabBar
        }
        return app.buttons[name]
    }
}
