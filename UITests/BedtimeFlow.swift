import XCTest

#if targetEnvironment(simulator)
nonisolated final class BedtimeFlow: XCTestCase {
    @MainActor
    func testOpenBothBedtimesAndSave() {
        let app = XCUIApplication()
        app.launch()
        let settings = app.buttons["就寝设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let save = app.buttons["保存"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertEqual(app.datePickers.count, 2)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Bedtime settings"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testCheckInStartsAndStopsPurr() throws {
        let app = XCUIApplication()
        app.launch()
        let sleep = app.buttons["sleep"]
        XCTAssertTrue(sleep.waitForExistence(timeout: 10))
        sleep.tap()
        let stop = app.buttons["stopPurr"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["sleptStatus"].exists)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Playing"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        stop.tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 5))
    }
}
#endif
