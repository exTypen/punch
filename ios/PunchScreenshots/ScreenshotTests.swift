import XCTest

/// End-to-end run against the live backend and Fuji, saving a PNG per step to $SCREENSHOT_DIR.
/// Not part of the default test action. Needs a fresh install and an empty simulator keychain
/// (`xcrun simctl keychain <udid> reset`) so a new wallet gets the faucet drip:
///   TEST_RUNNER_SCREENSHOT_DIR=$PWD/screenshots xcodebuild test -scheme PunchScreenshots -destination ...
/// Face ID: enroll it in the simulator and send matches (Features > Face ID > Matching Face).
final class ScreenshotTests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private var dir: URL { URL(fileURLWithPath: env["SCREENSHOT_DIR"] ?? NSTemporaryDirectory()) }
    private var suffix: String { env["SHOT_SUFFIX"].map { "-\($0)" } ?? "" }

    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appending(path: "\(name)\(suffix).png"))
    }

    private func type(_ field: XCUIElement, _ text: String, clear: Int = 0) {
        field.tap()
        if !field.hasKeyboardFocus { sleep(1); field.tap() }
        if clear > 0 { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: clear)) }
        field.typeText(text)
    }

    func testLiveFlow() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if let api = env["API_URL"] { app.launchArguments += ["-apiBaseURL", api] }
        app.launch()

        // 1. Onboarding: wallet + faucet
        shot("01-onboarding")
        app.buttons["Create wallet with Face ID"].tap()
        XCTAssertTrue(app.buttons["Start collecting punches"].waitForExistence(timeout: 30))
        let faucet = app.staticTexts["Test USDC is on its way."]
        _ = faucet.waitForExistence(timeout: 30)
        shot("02-wallet-ready")
        app.buttons["Start collecting punches"].tap()
        sleep(3)
        shot("03-cards-empty")

        // 2. Shop mode: register a shop (1 punch = free item so the redeem path is reachable; 2.00 USDC minimum)
        app.tabBars.buttons["Profile"].tap()
        app.navigationBars.buttons["Shop mode"].tap()
        XCTAssertTrue(app.navigationBars["Register your shop"].waitForExistence(timeout: 10))
        type(app.textFields["Name"], "Corner Coffee")
        type(app.textFields["Description"], "Pour-overs and croissants by the station.")
        app.maps.firstMatch.tap()
        type(app.textFields["Street address"], "1 Station Square")
        app.swipeUp()
        let dec = app.steppers.firstMatch.buttons.element(boundBy: 0)
        for _ in 0..<7 { dec.tap() }
        app.swipeUp()
        shot("04-shop-register")
        app.buttons["Register with Face ID"].tap()

        // 3. Dashboard with counter QR
        if !app.navigationBars["Dashboard"].waitForExistence(timeout: 120) { shot("04-register-error"); XCTFail("no dashboard") }
        let subtitle = app.staticTexts["shopSubtitle"]
        XCTAssertTrue(subtitle.waitForExistence(timeout: 10))
        let shopId = try XCTUnwrap(subtitle.label.split(separator: "#").last?.prefix { $0.isNumber })
        shot("05-shop-dashboard")
        type(app.textFields["chargeAmount"], "2.5")
        app.buttons["Show QR"].tap()
        sleep(1)
        shot("06-shop-qr")

        // 4. Customer pays through the QR link (deep link; the simulator has no camera)
        app.navigationBars.buttons["Customer mode"].tap()
        app.open(URL(string: "punch://pay?shop=\(shopId)&amount=2500000")!)
        XCTAssertTrue(app.buttons["Pay with Face ID"].waitForExistence(timeout: 15))
        sleep(1)
        shot("07-pay-confirm")
        app.buttons["Pay with Face ID"].tap()
        if !app.staticTexts["Punched!"].waitForExistence(timeout: 60) { shot("08-pay-error"); XCTFail("no punch") }
        sleep(2)
        shot("08-pay-success")
        app.buttons["Done"].tap()

        // 5. Card is full → redeem
        app.tabBars.buttons["Cards"].tap()
        let redeem = app.buttons["Redeem a free item"]
        for _ in 0..<12 where !redeem.exists {
            sleep(5)
            app.tabBars.buttons["Map"].tap()  // returning to Cards reloads it
            app.tabBars.buttons["Cards"].tap()
        }
        XCTAssertTrue(redeem.waitForExistence(timeout: 5))
        shot("09-cards-full")
        redeem.tap()
        XCTAssertTrue(app.buttons["Redeem with Face ID"].waitForExistence(timeout: 5))
        shot("10-redeem-confirm")
        app.buttons["Redeem with Face ID"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 60))
        shot("11-redeem-done")
        app.buttons["Done"].tap()

        // 6. Other customer tabs
        app.tabBars.buttons["Map"].tap()
        sleep(4)
        shot("12-map")
        app.tabBars.buttons["Scan"].tap()
        type(app.textFields["payCode"], "punch://pay?shop=\(shopId)")
        app.buttons["Pay"].tap()
        XCTAssertTrue(app.staticTexts["Ask the shop to enter the amount."].waitForExistence(timeout: 5))
        shot("13-scan")
        app.terminate()
        historyScreens()
    }

    /// Profile history and the shop's redemption queue. Reuses the wallet left by testLiveFlow.
    func testHistoryScreens() { historyScreens() }

    /// Map tab only. Set the simulator location first (`xcrun simctl location <udid> set 40.9903,29.0290`).
    func testMapScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if let api = env["API_URL"] { app.launchArguments += ["-apiBaseURL", api] }
        app.launch()
        if !app.tabBars.firstMatch.waitForExistence(timeout: 5) { app.navigationBars.buttons["Customer mode"].tap() }
        app.tabBars.buttons["Map"].tap()
        sleep(6)
        shot("12-map")
    }

    private func historyScreens() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if let api = env["API_URL"] { app.launchArguments += ["-apiBaseURL", api] }
        app.launch()
        if !app.tabBars.firstMatch.waitForExistence(timeout: 5) { app.navigationBars.buttons["Customer mode"].tap() }
        app.tabBars.buttons["Profile"].tap()
        sleep(8)
        shot("14-profile-history")

        // Shop sees the redemption to hand over
        app.navigationBars.buttons["Shop mode"].tap()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        let handOver = app.buttons["Handed over"]
        // The dashboard reads logs from Routescan, which can lag the chain by a minute or more.
        for _ in 0..<9 where !handOver.exists { sleep(10) }
        if handOver.exists { app.swipeUp() }
        shot("15-shop-redemption")
    }
}

private extension XCUIElement {
    var hasKeyboardFocus: Bool { (value(forKey: "hasKeyboardFocus") as? Bool) ?? false }
}
