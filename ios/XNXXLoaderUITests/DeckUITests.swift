import XCTest

final class DeckUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testModelStageOnNormalLaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetSession", "1", "-deckTab", "patches"]
        app.launch()

        XCTAssertTrue(
            app.staticTexts["MODEL · READY"].waitForExistence(timeout: 90),
            "the normal launch never finished building the 3D stage"
        )

        let eye = app.buttons["Change backdrop"]
        XCTAssertTrue(eye.waitForExistence(timeout: 10), "backdrop toggle missing")
        let initialBackdrop = eye.value as? String
        XCTAssertNotNil(initialBackdrop, "backdrop has no accessibility value")
        eye.tap()

        let changed = NSPredicate(format: "value != %@", initialBackdrop ?? "")
        expectation(for: changed, evaluatedWith: eye)
        waitForExpectations(timeout: 5)

        let stage = app.otherElements["Rotating 3D Heidi model"]
        XCTAssertTrue(stage.waitForExistence(timeout: 10), "3D stage is not accessible")
        let start = stage.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.1,
            thenDragTo: start.withOffset(CGVector(dx: -80, dy: 0))
        )
        XCTAssertTrue(app.staticTexts["MODEL · READY"].exists)
    }

    func testStageRestoreAndTabs() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetSession", "1",
            "-deckTab", "patches",
            "-skipModel", "1",
        ]
        app.launch()

        let stage = app.buttons["Stage PECHO ANTENA"]
        XCTAssertTrue(stage.waitForExistence(timeout: 25), "patch card did not appear")

        tapWhenHittable(stage, in: app)
        let restore = app.buttons["Restore PECHO ANTENA"]
        XCTAssertTrue(restore.waitForExistence(timeout: 10), "stage did not produce a restore button")
        XCTAssertTrue(app.staticTexts["1 staged"].firstMatch.exists, "header did not update")

        // Relaunch without -resetSession: the staged id must survive and be
        // revalidated against the signed manifest in a fresh process.
        app.terminate()
        app.launchArguments = ["-skipModel", "1"]
        app.launch()
        XCTAssertTrue(
            app.staticTexts["1 staged"].firstMatch.waitForExistence(timeout: 25),
            "staged package did not survive relaunch"
        )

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

    private func tapWhenHittable(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 {
            if element.isHittable {
                element.tap()
                return
            }
            app.swipeUp()
        }
        XCTFail("element never became hittable")
    }
}
