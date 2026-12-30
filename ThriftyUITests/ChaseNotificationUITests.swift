import XCTest

final class ChaseNotificationUITests: XCTestCase {
    func testLocalSamplesAndDuplicateHandlingWithoutLogin() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--chase-notification-poc", "--chase-poc-ui-fixtures"]
        app.launchEnvironment["THRIFTY_CHASE_POC_ONLY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["Chase test"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["Sign In"].exists)
        let run = app.buttons["chase.runSamples"]
        // A partially visible List row can report hittable while its tap center is offscreen.
        for _ in 0..<6 {
            if run.exists && run.isHittable && run.frame.midY < app.frame.maxY - 120 { break }
            app.swipeUp()
        }
        XCTAssertTrue(run.isHittable)
        run.tap()
        let result = app.staticTexts["chase.result"]
        for _ in 0..<3 where !result.exists { app.swipeUp() }
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("8 synthetic cases: 1 queued, 1 possible duplicate, 6 not saved."))
    }
}
