import XCTest

final class DashboardUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-displayUnit", "km/h", "-dashboard.source", "Tesla BLE"]
    }

    private func capture(_ name: String) {
        let capture = XCTAttachment(uniformTypeIdentifier: "public.png",
                                    name: name + ".png", payload: XCUIScreen.main.screenshot().pngRepresentation, userInfo: nil)
        capture.lifetime = .keepAlways
        add(capture)
    }

    func testLandscapeScenesThroughSettings() {
        app.launch()
        XCTAssertTrue(app.buttons["welcome-demo"].waitForExistence(timeout: 5))
        app.buttons["welcome-demo"].tap()
        app.buttons["settings"].tap()
        app.buttons["音乐仪表盘"].tap()
        app.buttons["完成"].tap()
        XCTAssertTrue(app.staticTexts["晴天"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["1:24"].exists)
        XCTAssertTrue(app.staticTexts["gear-P"].isSelected)
        let speed = app.staticTexts["speed-reading"]
        let center = speed.frame.midX
        XCTAssertEqual(center, app.frame.midX, accuracy: 1.5)
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        Thread.sleep(forTimeInterval: 1.2)
        capture("01-Quiet-Orbit-Music-Simulator")

        app.buttons["settings"].tap()
        app.buttons["行程仪表盘"].tap()
        app.buttons["完成"].tap()
        XCTAssertTrue(app.staticTexts["成都东站"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["模拟车位与航向"].exists)
        let progress = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "播放进度")).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.staticTexts["1:44 / 4:29"].exists)
        XCTAssertTrue(app.staticTexts["gear-D"].isSelected)
        XCTAssertEqual(speed.frame.midX, center, accuracy: 0.5)
        XCTAssertTrue(app.staticTexts["晴天"].exists)
        XCTAssertFalse(app.buttons["胎压"].exists)
        // Wait for a complete native map render. If unavailable the app shows
        // its attributed offline fixture instead; either is a genuine app frame.
        let fallback = app.staticTexts["offline-map"]
        _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: fallback)], timeout: 12)
        capture("02-Quiet-Orbit-Navigation-Simulator")
    }

    func testOfflineDemoAndSwitchToDisconnectedVehicle() {
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-displayUnit", "km/h",
                               "-dashboard.source", "Demo", "-orbit.demoNavigation", "YES", "-OrbitOfflineDemo"]
        app.launch()
        XCTAssertTrue(app.staticTexts["offline-map"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["成都东站"].exists)
        XCTAssertEqual(app.staticTexts["source"].label, "演示模式")
        capture("04-RoadDial-Offline-Navigation")
        app.buttons["exit-demo"].tap()
        XCTAssertTrue(app.buttons["welcome-connect"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.staticTexts["成都东站"].exists)
        XCTAssertFalse(app.staticTexts["晴天"].exists)
        XCTAssertFalse(app.staticTexts["offline-map"].exists)
    }

    func testFreshOnboardingAndMissingVIN() {
        app.launch()
        app.buttons["welcome-connect"].tap()
        XCTAssertTrue(app.textFields["connection-vin"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["request-read-only"].isEnabled)
        XCTAssertFalse(app.buttons["verify-existing-key"].isEnabled)
        app.buttons["connection-back"].tap()
        XCTAssertTrue(app.buttons["welcome-connect"].waitForExistence(timeout: 4))
        app.buttons["settings"].tap()
        app.buttons["open-connection"].tap()
        XCTAssertTrue(app.textFields["connection-vin"].waitForExistence(timeout: 5))
        capture("03-RoadDial-Connection-Guide")
    }

    func testEnglishWelcomeAndGuide() {
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-dashboard.source", "Tesla BLE"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Connect your vehicle"].waitForExistence(timeout: 5))
        app.buttons["welcome-connect"].tap()
        XCTAssertTrue(app.staticTexts["Identify your vehicle"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Enter the vehicle VIN"].exists)
        XCTAssertFalse(app.buttons["request-read-only"].isEnabled)
    }
}
