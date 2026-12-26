import XCTest
import UIKit

#if targetEnvironment(simulator)
nonisolated final class BedtimeFlow: XCTestCase {
    @MainActor
    func testOpenBothBedtimesAndSave() {
        let app = XCUIApplication()
        app.launch()
        let cat = app.images["蜷起来睡着的猫"]
        XCTAssertTrue(cat.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(cat.frame.width, 0)
        XCTAssertGreaterThan(cat.frame.height, 0)
        let catImage = cat.screenshot().image
        guard let source = catImage.cgImage else {
            XCTFail("首页猫图截图无法解码")
            return
        }
        let sampleWidth = 16
        let sampleHeight = 16
        var pixels = [UInt8](repeating: 0, count: sampleWidth * sampleHeight * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let colors = pixels.withUnsafeMutableBytes { buffer -> Set<UInt32> in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: sampleWidth,
                height: sampleHeight,
                bitsPerComponent: 8,
                bytesPerRow: sampleWidth * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return [] }
            context.interpolationQuality = .high
            context.draw(source, in: CGRect(x: 0, y: 0, width: sampleWidth, height: sampleHeight))
            return stride(from: 0, to: buffer.count, by: 4).map { index in
                let bytes = buffer.bindMemory(to: UInt8.self)
                return UInt32(bytes[index]) << 16 | UInt32(bytes[index + 1]) << 8 | UInt32(bytes[index + 2])
            }.reduce(into: Set<UInt32>()) { result, color in result.insert(color) }
        }
        XCTAssertGreaterThan(colors.count, 8, "首页猫图截图应有可见图案，不能只是空白画面")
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
    func testHomeShowsSleepRuleProgress() {
        let app = XCUIApplication()
        app.launch()
        for (identifier, label) in [("streakText", "连续按时"), ("lampText", "这周的灯"),
                                    ("giftsText", "已经得到"), ("nextGiftText", "礼物"), ("sizeText", "体型")] {
            let text = app.staticTexts[identifier]
            XCTAssertTrue(text.waitForExistence(timeout: 10), "Missing rule label: \(identifier)")
            XCTAssertTrue(text.label.contains(label), text.label)
        }
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Sleep rule progress"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testCheckInStartsAndStopsPurr() throws {
        let app = XCUIApplication()
        app.launch()
        let sleep = app.buttons["sleep"]
        XCTAssertTrue(sleep.waitForExistence(timeout: 10))
        sleep.tap()
        let stop = app.buttons["stopPurr"]
        guard stop.waitForExistence(timeout: 15) else {
            XCTFail("点「一起睡觉」后等待停止呼噜声按钮（stopPurr）超时")
            return
        }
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
