// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import XCTest

final class RemoteiOSUITests: XCTestCase {
    @MainActor
    func testShellShowsTabsAndHeaderControls() {
        let app = XCUIApplication()
        app.launch()

        let tvPill = element(withIdentifier: "shell.tvPill", in: app)
        XCTAssertTrue(tvPill.waitForExistence(timeout: 10), "Expected the TV status pill in the shell header")
        XCTAssertTrue(element(withIdentifier: "shell.powerButton", in: app).exists, "Expected the Power / Wake button")
        XCTAssertTrue(element(withIdentifier: "shell.settingsButton", in: app).exists, "Expected the Settings button")

        XCTAssertTrue(tabButton(named: "Remote", in: app).exists, "Expected the Remote tab")
        XCTAssertTrue(tabButton(named: "Touchpad", in: app).exists, "Expected the Touchpad tab")
        XCTAssertTrue(tabButton(named: "Apps", in: app).exists, "Expected the Apps tab")

        XCTAssertTrue(element(withIdentifier: "remoteTabContent", in: app).waitForExistence(timeout: 5))

        tabButton(named: "Touchpad", in: app).tap()
        XCTAssertTrue(element(withIdentifier: "touchpadTabContent", in: app).waitForExistence(timeout: 5))

        tabButton(named: "Apps", in: app).tap()
        XCTAssertTrue(element(withIdentifier: "appsTabContent", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element(withIdentifier: "apps.refreshButton", in: app).waitForExistence(timeout: 5))

        tabButton(named: "Remote", in: app).tap()
        XCTAssertTrue(element(withIdentifier: "remoteTabContent", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testSettingsAndTVManagerSheetsOpenAndDismiss() {
        let app = XCUIApplication()
        app.launch()

        let settingsButton = element(withIdentifier: "shell.settingsButton", in: app)
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10))
        settingsButton.tap()

        let settingsNavBar = app.navigationBars["Settings"]
        XCTAssertTrue(settingsNavBar.waitForExistence(timeout: 5), "Expected the Settings sheet to appear")
        let settingsDone = element(withIdentifier: "settings.doneButton", in: app)
        XCTAssertTrue(settingsDone.waitForExistence(timeout: 5))
        settingsDone.tap()
        XCTAssertTrue(settingsNavBar.waitForNonExistence(timeout: 5), "Expected the Settings sheet to dismiss")

        let tvPill = element(withIdentifier: "shell.tvPill", in: app)
        XCTAssertTrue(tvPill.waitForExistence(timeout: 5))
        tvPill.tap()
        let manageTVs = element(withIdentifier: "shell.tvPill.manageTVs", in: app)
        if manageTVs.waitForExistence(timeout: 5) {
            manageTVs.tap()
        } else {
            app.buttons["Manage TVs…"].firstMatch.tap()
        }

        let tvManagerNavBar = app.navigationBars["TV Manager"]
        XCTAssertTrue(tvManagerNavBar.waitForExistence(timeout: 5), "Expected the TV Manager sheet to appear")
        let tvManagerDone = element(withIdentifier: "tvManager.doneButton", in: app)
        XCTAssertTrue(tvManagerDone.waitForExistence(timeout: 5))
        tvManagerDone.tap()
        XCTAssertTrue(tvManagerNavBar.waitForNonExistence(timeout: 5), "Expected the TV Manager sheet to dismiss")
    }

    // MARK: - Helpers

    @MainActor
    private func element(withIdentifier identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// The floating Liquid Glass tab bar exposes its tabs as tab bar buttons;
    /// fall back to plain buttons if the accessibility tree differs.
    @MainActor
    private func tabButton(named title: String, in app: XCUIApplication) -> XCUIElement {
        let tabBarButton = app.tabBars.buttons[title]
        if tabBarButton.exists {
            return tabBarButton
        }
        return app.buttons[title]
    }
}
