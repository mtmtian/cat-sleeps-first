#if targetEnvironment(simulator) && P0_LIVE
import XCTest

// Choose one probe per fresh simulator. Both wait for a real foreground banner.
nonisolated final class NightProbe: XCTestCase {
    @MainActor
    func testNight() throws {
        let app = try checkInAfterNotification()
        let stop = app.buttons["stopPurr"]
        let begin = ContinuousClock.now
        XCTAssertTrue(stop.waitForNonExistence(timeout: 945))
        let elapsed = begin.duration(to: .now)
        XCTAssertGreaterThan(elapsed, .seconds(890))
        XCTAssertTrue(app.state == .runningForeground)
    }

    @MainActor
    func testNotificationAndRelaunch() throws {
        let app = try checkInAfterNotification()
        XCTAssertTrue(app.staticTexts["sleptStatus"].waitForExistence(timeout: 8))
        let pending = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "已安排 39 条提醒")).firstMatch
        XCTAssertTrue(pending.waitForExistence(timeout: 8))
        app.buttons["stopPurr"].tap()
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.staticTexts["sleptStatus"].waitForExistence(timeout: 10))
        XCTAssertTrue(pending.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["stopPurr"].exists)
    }

    @MainActor
    private func checkInAfterNotification() throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-O56Probe"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let enable = app.buttons["enableReminders"]
        XCTAssertTrue(enable.waitForExistence(timeout: 12))
        enable.tap()
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "允许", "允許"])).firstMatch
        if allow.waitForExistence(timeout: 8) { allow.tap() }
        let title = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "猫困了")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 145))
        let banner = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        banner.name = "Notification"
        banner.lifetime = .keepAlways
        add(banner)
        app.buttons["sleep"].tap()
        let stop = app.buttons["stopPurr"]
        XCTAssertTrue(stop.waitForExistence(timeout: 8))
        return app
    }
}
#endif
