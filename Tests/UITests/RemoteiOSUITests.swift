// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import XCTest

final class RemoteiOSUITests: XCTestCase {
    @MainActor
    func testShellShowsTabsAndHeaderControls() {
        let app = launchApp(scenario: "empty")

        XCTAssertTrue(element(withIdentifier: "shell.tvPill", in: app).exists, "Expected the TV status pill in the shell header")
        XCTAssertTrue(element(withIdentifier: "shell.powerButton", in: app).exists, "Expected the Power / Wake button")
        XCTAssertTrue(element(withIdentifier: "shell.settingsButton", in: app).exists, "Expected the Settings button")

        let remoteTab = tabButton(named: "Remote", in: app)
        let touchpadTab = tabButton(named: "Touchpad", in: app)
        let appsTab = tabButton(named: "Apps", in: app)
        XCTAssertTrue(remoteTab.exists, "Expected the Remote tab")
        XCTAssertTrue(touchpadTab.exists, "Expected the Touchpad tab")
        XCTAssertTrue(appsTab.exists, "Expected the Apps tab")

        touchpadTab.tap()
        XCTAssertTrue(
            waitForElement(element(withIdentifier: "touchpadTabContent", in: app), timeout: 3),
            "Expected the Touchpad tab content"
        )

        appsTab.tap()
        XCTAssertTrue(
            waitForElement(element(withIdentifier: "appsTabContent", in: app), timeout: 3),
            "Expected the Apps tab content"
        )
        XCTAssertTrue(element(withIdentifier: "apps.refreshButton", in: app).exists, "Expected the apps refresh button")

        remoteTab.tap()
        XCTAssertTrue(
            waitForElement(element(withIdentifier: "remoteTabContent", in: app), timeout: 3),
            "Expected the Remote tab content"
        )
    }

    @MainActor
    func testSettingsAndTVManagerSheetsOpenAndDismiss() {
        let app = launchApp(scenario: "empty")

        let settingsButton = element(withIdentifier: "shell.settingsButton", in: app)
        XCTAssertTrue(settingsButton.exists, "Expected Settings button")
        settingsButton.tap()

        let settingsNavBar = app.navigationBars["Settings"]
        XCTAssertTrue(waitForElement(settingsNavBar, timeout: 3), "Expected the Settings sheet to appear")
        let settingsDone = element(withIdentifier: "settings.doneButton", in: app)
        XCTAssertTrue(settingsDone.exists, "Expected Settings Done button")
        settingsDone.tap()
        XCTAssertTrue(
            waitForElementToDisappear(settingsNavBar, timeout: 3),
            "Expected the Settings sheet to dismiss"
        )

        let tvPill = element(withIdentifier: "shell.tvPill", in: app)
        XCTAssertTrue(tvPill.exists, "Expected the TV status pill after dismissing Settings")
        tvPill.tap()
        let manageTVs = element(withIdentifier: "shell.tvPill.manageTVs", in: app)
        XCTAssertTrue(
            waitForElement(manageTVs, timeout: 3),
            "Expected the TV quick-switch menu to expose Manage TVs"
        )
        manageTVs.tap()

        let tvManagerNavBar = app.navigationBars["TV Manager"]
        XCTAssertTrue(waitForElement(tvManagerNavBar, timeout: 3), "Expected the TV Manager sheet to appear")
        let tvManagerDone = element(withIdentifier: "tvManager.doneButton", in: app)
        XCTAssertTrue(tvManagerDone.exists, "Expected TV Manager Done button")
        tvManagerDone.tap()
        XCTAssertTrue(
            waitForElementToDisappear(tvManagerNavBar, timeout: 3),
            "Expected the TV Manager sheet to dismiss"
        )
    }

    // MARK: - Helpers

    @MainActor
    private func launchApp(
        scenario: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetAppState", "-mockScenario", scenario]
        app.launch()
        XCTAssertTrue(
            waitForElement(element(withIdentifier: "remoteTabContent", in: app), timeout: 10),
            "Expected the Remote tab content in the \(scenario) mock",
            file: file,
            line: line
        )
        return app
    }

    @MainActor
    private func element(withIdentifier identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Wait without XCTest's 1-second `waitForExistence` polling latency.
    /// Only used for the initial launch and transitions that swap content;
    /// static children are checked synchronously with `.exists`.
    @MainActor
    private func waitForElement(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if element.exists {
                return true
            }
            if Date() >= deadline {
                return false
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
    }

    @MainActor
    private func waitForElementToDisappear(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if !element.exists {
                return true
            }
            if Date() >= deadline {
                return false
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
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
