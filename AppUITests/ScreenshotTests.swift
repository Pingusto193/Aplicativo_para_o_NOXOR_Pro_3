import XCTest

final class ScreenshotTests: XCTestCase {
    @MainActor
    func testLaunch() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(pt-BR)", "-AppleLocale", "pt_BR"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "00-inicio"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
