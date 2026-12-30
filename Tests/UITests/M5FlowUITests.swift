// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import XCTest

final class M5FlowUITests: XCTestCase {
    // MARK: - Remote modes

    @MainActor
    func testRemoteModesAndControlsInConnectedMock() {
        let app = launchApp(scenario: "connected")
        XCTAssertTrue(
            element(withIdentifier: "remoteTabContent", in: app).waitForExistence(timeout: 10),
            "Expected the Remote tab content in the connected mock"
        )

        XCTAssertTrue(elementExists("remote.mode.dpad", in: app, timeout: 10), "Expected D-pad mode control")
        XCTAssertTrue(elementExists("remote.dpad.ok", in: app, timeout: 10), "Expected D-pad OK button")
        XCTAssertTrue(elementExists("remote.dpad.up", in: app, timeout: 10), "Expected D-pad Up button")
        XCTAssertTrue(elementExists("remote.pinnedAppsGrid", in: app, timeout: 10), "Expected pinned apps grid")
        XCTAssertTrue(elementExists("remote.brightnessSlider", in: app, timeout: 10), "Expected vertical brightness slider")
        XCTAssertTrue(elementExists("remote.volumeSlider", in: app, timeout: 10), "Expected vertical volume slider")
        XCTAssertTrue(elementExists("remote.volume.mute", in: app, timeout: 10), "Expected mute button below volume slider")
        XCTAssertTrue(elementExists("remote.channel.up", in: app, timeout: 10), "Expected Channel Up button")
        XCTAssertTrue(elementExists("remote.channel.down", in: app, timeout: 10), "Expected Channel Down button")
        XCTAssertTrue(elementExists("remote.screenOffButton", in: app, timeout: 10), "Expected Screen Off button between channels")

        // Verify removed legacy Remote chrome/buttons are gone
        XCTAssertFalse(element(withIdentifier: "remote.tvManagerButton", in: app).exists, "Duplicate TV Manager button should be removed")
        XCTAssertFalse(element(withIdentifier: "remote.powerButton", in: app).exists, "Bottom Power Off button should be removed")
        XCTAssertFalse(element(withIdentifier: "remote.disconnectButton", in: app).exists, "Bottom Disconnect button should be removed")
        XCTAssertFalse(element(withIdentifier: "remote.volume.up", in: app).exists, "1-step Volume Up button should be removed")
        XCTAssertFalse(element(withIdentifier: "remote.volume.down", in: app).exists, "1-step Volume Down button should be removed")
        XCTAssertFalse(element(withIdentifier: "remote.statusCard", in: app).exists, "Connected TV summary card should be replaced by pinned apps")

        // Verify brightness slider is left of D-pad and volume slider is right of D-pad
        let brightnessFrame = element(withIdentifier: "remote.brightnessSlider", in: app).frame
        let okFrame = element(withIdentifier: "remote.dpad.ok", in: app).frame
        let volumeFrame = element(withIdentifier: "remote.volumeSlider", in: app).frame
        let muteFrame = element(withIdentifier: "remote.volume.mute", in: app).frame
        XCTAssertLessThan(brightnessFrame.midX, okFrame.midX, "Brightness slider should be left of main D-pad controls")
        XCTAssertGreaterThan(volumeFrame.midX, okFrame.midX, "Volume slider should be right of main D-pad controls")
        XCTAssertGreaterThanOrEqual(muteFrame.minY, volumeFrame.maxY - 2, "Mute button should sit below the volume slider")

        // Verify Screen Off sits between Channel Down and Channel Up
        let chDownFrame = ensureVisible("remote.channel.down", in: app).frame
        let screenOffFrame = element(withIdentifier: "remote.screenOffButton", in: app).frame
        let chUpFrame = element(withIdentifier: "remote.channel.up", in: app).frame
        XCTAssertGreaterThan(screenOffFrame.midX, chDownFrame.midX, "Screen Off should be right of Channel Down")
        XCTAssertLessThan(screenOffFrame.midX, chUpFrame.midX, "Screen Off should be left of Channel Up")

        tapElement("remote.mode.media", in: app)
        XCTAssertTrue(elementExists("remote.media.playPause", in: app, timeout: 10), "Expected media Play/Pause toggle button")
        XCTAssertFalse(element(withIdentifier: "remote.media.pause", in: app).exists, "Separate Pause button should be removed")
        XCTAssertTrue(elementExists("remote.media.menu", in: app, timeout: 10), "Expected Menu button in Media top slot")
        XCTAssertTrue(elementExists("remote.media.stop", in: app, timeout: 10), "Expected Stop button in Media bottom slot")
        XCTAssertTrue(elementExists("remote.media.rewind", in: app, timeout: 10), "Expected Rewind button in Media left slot")
        XCTAssertTrue(elementExists("remote.media.fastForward", in: app, timeout: 10), "Expected Fast-Forward button in Media right slot")
        XCTAssertTrue(elementExists("remote.color.red", in: app, timeout: 10), "Expected red color button")

        tapElement("remote.mode.numeric", in: app)
        XCTAssertTrue(elementExists("remote.digit.5", in: app, timeout: 10), "Expected numeric digit 5")
        XCTAssertTrue(elementExists("remote.digit.enter", in: app, timeout: 10), "Expected numeric enter button")

        tapElement("remote.mode.dpad", in: app)
        XCTAssertTrue(elementExists("remote.dpad.ok", in: app, timeout: 10), "Expected D-pad OK after returning to D-pad mode")
    }

    // MARK: - Touchpad

    @MainActor
    func testTouchpadSurfaceAndQuickStripInConnectedMock() {
        let app = launchApp(scenario: "connected")
        XCTAssertTrue(element(withIdentifier: "remoteTabContent", in: app).waitForExistence(timeout: 10))

        tabButton(named: "Touchpad", in: app).tap()
        XCTAssertTrue(
            element(withIdentifier: "touchpadTabContent", in: app).waitForExistence(timeout: 10),
            "Expected the Touchpad tab content"
        )

        XCTAssertTrue(elementExists("touchpad.surface", in: app, timeout: 10), "Expected touchpad surface")

        // Verify Accessible Controls header and all 7 toolbar buttons are removed
        XCTAssertFalse(app.staticTexts["Accessible Controls"].exists, "Accessible Controls header should be removed")
        for identifier in [
            "touchpad.moveUp",
            "touchpad.moveDown",
            "touchpad.moveLeft",
            "touchpad.moveRight",
            "touchpad.click",
            "touchpad.back",
            "touchpad.home"
        ] {
            XCTAssertFalse(
                element(withIdentifier: identifier, in: app).exists,
                "Expected removed accessible touchpad control \(identifier) not to exist"
            )
        }

        let surfaceFrame = element(withIdentifier: "touchpad.surface", in: app).frame
        for identifier in ["touchpad.quick.back", "touchpad.quick.home", "touchpad.quick.mute"] {
            let quickControl = element(withIdentifier: identifier, in: app)
            XCTAssertTrue(
                quickControl.waitForExistence(timeout: 10),
                "Expected touchpad quick bar control \(identifier)"
            )
            XCTAssertFalse(
                quickControl.frame.intersects(surfaceFrame),
                "Expected \(identifier) not to overlap the touchpad surface"
            )
        }
    }

    // MARK: - Apps

    @MainActor
    func testAppsSearchInputsAndForegroundBadgeInConnectedMock() {
        let app = launchApp(scenario: "connected")
        XCTAssertTrue(element(withIdentifier: "remoteTabContent", in: app).waitForExistence(timeout: 10))

        tabButton(named: "Apps", in: app).tap()
        XCTAssertTrue(
            element(withIdentifier: "appsTabContent", in: app).waitForExistence(timeout: 10),
            "Expected the Apps tab content"
        )

        XCTAssertTrue(elementExists("apps.searchField", in: app, timeout: 10), "Expected apps search field")
        XCTAssertTrue(elementExists("apps.refreshButton", in: app, timeout: 10), "Expected apps refresh button")
        XCTAssertTrue(elementExists("apps.app.netflix", in: app, timeout: 10), "Expected Netflix app tile")
        XCTAssertTrue(elementExists("apps.input.HDMI_1", in: app, timeout: 10), "Expected HDMI 1 input tile")

        // Verify Inputs tiles render in a 2-column grid (sorted connected first, then label:
        // row 0 = HDMI 1 + Component, row 1 = HDMI 2).
        let hdmi1 = element(withIdentifier: "apps.input.HDMI_1", in: app)
        let component = element(withIdentifier: "apps.input.COMP_1", in: app)
        let hdmi2 = element(withIdentifier: "apps.input.HDMI_2", in: app)
        if component.waitForExistence(timeout: 5) {
            XCTAssertLessThan(
                abs(hdmi1.frame.minY - component.frame.minY),
                12,
                "Expected HDMI 1 and Component tiles on the same row"
            )
            XCTAssertGreaterThan(
                component.frame.minX,
                hdmi1.frame.maxX - 2,
                "Expected Component tile to the right of HDMI 1"
            )
        }
        if hdmi2.waitForExistence(timeout: 5) {
            XCTAssertGreaterThan(
                hdmi2.frame.minY,
                hdmi1.frame.maxY - 2,
                "Expected HDMI 2 tile on the second row"
            )
        }

        // Verify Apps tiles also render 2 per row (alphabetical: row 0 = Apple TV + Disney+).
        let appleTV = element(withIdentifier: "apps.app.com.apple.appletv", in: app)
        let disneyPlus = element(withIdentifier: "apps.app.com.disney.disneyplus-prod", in: app)
        if appleTV.waitForExistence(timeout: 5), disneyPlus.waitForExistence(timeout: 5) {
            XCTAssertLessThan(
                abs(appleTV.frame.minY - disneyPlus.frame.minY),
                12,
                "Expected two app tiles on the same row"
            )
        }

        let searchField = ensureVisible("apps.searchField", in: app)
        XCTAssertTrue(searchField.exists)
        searchField.tap()
        searchField.typeText("Net")

        XCTAssertTrue(
            element(withIdentifier: "apps.app.netflix", in: app).waitForExistence(timeout: 10),
            "Expected Netflix to remain visible while searching for 'Net'"
        )
        XCTAssertTrue(
            element(withIdentifier: "apps.input.HDMI_1", in: app).waitForNonExistence(timeout: 5),
            "Expected HDMI 1 input to be filtered out by the 'Net' search"
        )

        let clearButton = element(withIdentifier: "apps.clearSearchButton", in: app)
        XCTAssertTrue(clearButton.waitForExistence(timeout: 10), "Expected clear search button")
        if !clearButton.isHittable {
            dismissKeyboardIfPresent(in: app)
        }
        if !clearButton.isHittable {
            app.swipeDown()
        }
        XCTAssertTrue(clearButton.isHittable, "Expected clear search button to be hittable")
        clearButton.tap()

        XCTAssertTrue(
            element(withIdentifier: "apps.input.HDMI_1", in: app).waitForExistence(timeout: 10),
            "Expected HDMI 1 input to return after clearing search"
        )
        XCTAssertTrue(
            element(withIdentifier: "apps.app.netflix", in: app).waitForExistence(timeout: 10),
            "Expected Netflix app row after clearing search"
        )

        assertNetflixShowsForegroundState(in: app)
    }

    // MARK: - TV Manager: pairing & diagnostics

    @MainActor
    func testTVManagerPairingCountdownAndDiagnostics() {
        let pairingApp = launchApp(scenario: "pairing")
        openTVManager(in: pairingApp)
        XCTAssertTrue(
            element(withIdentifier: "tvManagerContent", in: pairingApp).waitForExistence(timeout: 10),
            "Expected TV Manager sheet in pairing mock"
        )
        XCTAssertTrue(elementExists("tvManager.pairingCard", in: pairingApp, timeout: 10), "Expected pairing card")
        let countdown = element(withIdentifier: "tvManager.pairingCountdown", in: pairingApp)
        XCTAssertTrue(countdown.waitForExistence(timeout: 10), "Expected pairing countdown")

        let countdownText = countdown.label + " " + ((countdown.value as? String) ?? "")
        let hasDigit = countdownText.rangeOfCharacter(from: .decimalDigits) != nil
        let matchesCountdown = countdownText.range(of: "\\d+:\\d\\d", options: .regularExpression) != nil
            || (hasDigit && countdownText.lowercased().contains("s"))
        let fallbackTimer = pairingApp.staticTexts
            .matching(NSPredicate(format: "label MATCHES %@", ".*\\d+:\\d\\d.*"))
            .firstMatch
            .exists
        XCTAssertTrue(
            matchesCountdown || fallbackTimer,
            "Expected pairing countdown to contain a timer, got '\(countdownText)'"
        )

        let doneButton = element(withIdentifier: "tvManager.doneButton", in: pairingApp)
        XCTAssertTrue(doneButton.waitForExistence(timeout: 10), "Expected TV Manager Done button")
        doneButton.tap()
        XCTAssertTrue(
            element(withIdentifier: "tvManagerContent", in: pairingApp).waitForNonExistence(timeout: 5),
            "Expected TV Manager sheet to dismiss"
        )

        let app = launchApp(scenario: "connected")
        openTVManager(in: app)
        XCTAssertTrue(
            element(withIdentifier: "tvManagerContent", in: app).waitForExistence(timeout: 10),
            "Expected TV Manager sheet in connected mock"
        )
        XCTAssertTrue(elementExists("tvManager.profile.0", in: app, timeout: 10), "Expected first profile row")

        let diagnosticsButton = ensureVisible("tvManager.diagnosticsButton", in: app)
        XCTAssertTrue(diagnosticsButton.waitForExistence(timeout: 10), "Expected diagnostics button")
        XCTAssertTrue(diagnosticsButton.isHittable, "Expected diagnostics button to be hittable")
        diagnosticsButton.tap()

        XCTAssertTrue(
            element(withIdentifier: "diagnosticsContent", in: app).waitForExistence(timeout: 10),
            "Expected diagnostics content"
        )
        let diagnosticsNavBar = app.navigationBars["Diagnostics"]
        let diagnosticsTitle = app.staticTexts["Diagnostics"]
        XCTAssertTrue(
            diagnosticsNavBar.waitForExistence(timeout: 5) || diagnosticsTitle.waitForExistence(timeout: 5),
            "Expected Diagnostics title"
        )

        let copyButton = element(withIdentifier: "diagnostics.copyButton", in: app)
        XCTAssertTrue(copyButton.waitForExistence(timeout: 10), "Expected diagnostics copy button")
        copyButton.tap()
        XCTAssertEqual(app.state, .runningForeground, "Expected copy diagnostics not to crash the app")

        let tvManagerDone = element(withIdentifier: "tvManager.doneButton", in: app)
        if !tvManagerDone.exists {
            let backButton = app.navigationBars.buttons.element(boundBy: 0)
            if backButton.exists {
                backButton.tap()
            }
        }
        XCTAssertTrue(tvManagerDone.waitForExistence(timeout: 10), "Expected TV Manager Done button after diagnostics")
        tvManagerDone.tap()
        XCTAssertTrue(
            element(withIdentifier: "tvManagerContent", in: app).waitForNonExistence(timeout: 5),
            "Expected TV Manager sheet to dismiss after diagnostics"
        )
    }

    // MARK: - TV Manager: add profile

    @MainActor
    func testTVManagerAddProfileValidationAndSave() {
        let app = launchApp(scenario: "empty")
        openTVManager(in: app)

        XCTAssertTrue(
            element(withIdentifier: "tvManagerContent", in: app).waitForExistence(timeout: 10),
            "Expected TV Manager sheet"
        )
        tapElement("tvManager.addButton", in: app)
        XCTAssertTrue(
            element(withIdentifier: "tvManager.editorContent", in: app).waitForExistence(timeout: 10),
            "Expected TV profile editor"
        )
        XCTAssertTrue(elementExists("tvManager.editor.save", in: app, timeout: 10), "Expected editor Save button")

        let hostField = textField(withIdentifier: "tvManager.editor.host", in: app)
        XCTAssertTrue(hostField.waitForExistence(timeout: 10), "Expected host field")
        XCTAssertTrue(hostField.isHittable, "Expected host field to be hittable")

        let nameField = textField(withIdentifier: "tvManager.editor.name", in: app)
        if nameField.waitForExistence(timeout: 2) {
            if !nameField.isHittable {
                app.swipeUp()
            }
            if nameField.isHittable {
                nameField.tap()
                nameField.typeText("Office TV")
            }
        }

        hostField.tap()
        hostField.typeText("192.168.1.50")
        dismissKeyboardIfPresent(in: app)

        let saveButton = ensureVisible("tvManager.editor.save", in: app)
        XCTAssertTrue(saveButton.exists, "Expected Save button to exist")
        if !saveButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(saveButton.isHittable, "Expected Save button to be hittable")
        saveButton.tap()

        XCTAssertTrue(
            element(withIdentifier: "tvManagerContent", in: app).waitForExistence(timeout: 10),
            "Expected to return to TV Manager root after saving"
        )
        XCTAssertTrue(
            element(withIdentifier: "tvManager.editorContent", in: app).waitForNonExistence(timeout: 10),
            "Expected editor to dismiss after saving"
        )
        XCTAssertTrue(
            element(withIdentifier: "tvManager.profile.0", in: app).waitForExistence(timeout: 10),
            "Expected newly saved profile row"
        )
    }

    // MARK: - Settings

    @MainActor
    func testSettingsControlsPersistAppearance() {
        let app = launchApp(scenario: "connected")
        let settingsButton = ensureVisible("shell.settingsButton", in: app)
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10), "Expected Settings button")
        settingsButton.tap()

        XCTAssertTrue(
            element(withIdentifier: "settingsContent", in: app).waitForExistence(timeout: 10),
            "Expected Settings sheet"
        )

        XCTAssertTrue(
            elementExists("settings.appearancePicker", in: app, timeout: 10),
            "Expected Settings appearance picker"
        )
        let lightButton = app.buttons["Light"].firstMatch
        if lightButton.waitForExistence(timeout: 2), lightButton.isHittable {
            lightButton.tap()
        }

        let amberButton = element(withIdentifier: "settings.accent.amber", in: app)
        XCTAssertTrue(amberButton.waitForExistence(timeout: 10), "Expected amber accent button")
        if !amberButton.isHittable {
            app.scrollViews.firstMatch.swipeDown()
        }
        XCTAssertTrue(amberButton.isHittable, "Expected amber accent button to be hittable")
        amberButton.tap()

        let identifiers = [
            "settings.hapticsToggle",
            "settings.sensitivitySlider",
            "settings.invertScrollToggle",
            "settings.transportPicker",
            "settings.autoReconnectToggle",
            "settings.wolRetriesPicker",
            "settings.screenOffToggle",
            "settings.pinnedApps.manageButton",
            "settings.licenseText",
            "settings.privacyText"
        ]
        for identifier in identifiers {
            XCTAssertTrue(
                elementExistsWithScroll(identifier, in: app),
                "Expected Settings control \(identifier)"
            )
        }

        let doneButton = element(withIdentifier: "settings.doneButton", in: app)
        XCTAssertTrue(doneButton.waitForExistence(timeout: 10), "Expected Settings Done button")
        doneButton.tap()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForNonExistence(timeout: 5),
            "Expected Settings sheet to dismiss"
        )
        XCTAssertTrue(
            element(withIdentifier: "settingsContent", in: app).waitForNonExistence(timeout: 5),
            "Expected Settings content to disappear after dismissal"
        )
    }

    // MARK: - Helpers

    @MainActor
    private func openTVManager(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let tvPill = ensureVisible("shell.tvPill", in: app)
        XCTAssertTrue(tvPill.waitForExistence(timeout: 10), "Expected TV status pill", file: file, line: line)
        tvPill.tap()

        let menuAction = element(withIdentifier: "shell.tvPill.manageTVs", in: app)
        let fallbackTitle = app.buttons["Manage TVs…"].firstMatch
        if menuAction.waitForExistence(timeout: 5) {
            menuAction.tap()
        } else if fallbackTitle.waitForExistence(timeout: 5) {
            fallbackTitle.tap()
        } else {
            XCTFail("Expected the TV quick-switch menu to expose Manage TVs", file: file, line: line)
        }
    }

    @MainActor
    private func launchApp(scenario: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-resetAppState"]
        if let scenario {
            arguments += ["-mockScenario", scenario]
        }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    @MainActor
    private func element(withIdentifier identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func textField(withIdentifier identifier: String, in app: XCUIApplication) -> XCUIElement {
        let field = app.textFields[identifier].firstMatch
        if field.waitForExistence(timeout: 3) {
            return field
        }
        return element(withIdentifier: identifier, in: app)
    }

    @MainActor
    private func tabButton(named title: String, in app: XCUIApplication) -> XCUIElement {
        let tabBarButton = app.tabBars.buttons[title]
        if tabBarButton.exists {
            return tabBarButton
        }
        return app.buttons[title]
    }

    @MainActor
    private func elementExists(
        _ identifier: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 5
    ) -> Bool {
        element(withIdentifier: identifier, in: app).waitForExistence(timeout: timeout)
    }

    @MainActor
    private func elementExistsWithScroll(
        _ identifier: String,
        in app: XCUIApplication,
        maxSwipes: Int = 10
    ) -> Bool {
        let target = element(withIdentifier: identifier, in: app)
        if target.waitForExistence(timeout: 2) {
            return true
        }
        for _ in 0..<maxSwipes {
            app.swipeUp()
            if target.exists {
                return true
            }
        }
        return target.exists
    }

    @MainActor
    private func ensureVisible(
        _ identifier: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        maxSwipes: Int = 8
    ) -> XCUIElement {
        let target = element(withIdentifier: identifier, in: app)
        if target.waitForExistence(timeout: timeout), target.isHittable {
            return target
        }
        for _ in 0..<maxSwipes {
            if target.exists && target.isHittable {
                return target
            }
            app.swipeUp()
        }
        return target
    }

    @MainActor
    private func tapElement(_ identifier: String, in app: XCUIApplication) {
        let target = ensureVisible(identifier, in: app)
        XCTAssertTrue(target.exists, "Expected element \(identifier) to exist")
        XCTAssertTrue(target.isHittable, "Expected element \(identifier) to be hittable")
        target.tap()
    }

    @MainActor
    private func scrollToTop(in app: XCUIApplication) {
        for _ in 0..<8 {
            app.swipeDown()
        }
    }

    @MainActor
    private func dismissKeyboardIfPresent(in app: XCUIApplication) {
        guard app.keyboards.count > 0 else { return }
        for label in ["Done", "Return", "return", "Search", "search", "Go"] {
            let key = app.keyboards.buttons[label]
            if key.exists && key.isHittable {
                key.tap()
                return
            }
        }
    }

    @MainActor
    private func assertNetflixShowsForegroundState(in app: XCUIApplication) {
        let badge = element(withIdentifier: "apps.app.netflix.foregroundBadge", in: app)
        let netflixRow = element(withIdentifier: "apps.app.netflix", in: app)
        var isActive = badge.waitForExistence(timeout: 2)
        if !isActive {
            let rowLabel = netflixRow.label
            let rowValue = (netflixRow.value as? String) ?? ""
            isActive = rowLabel.localizedCaseInsensitiveContains("Active")
                || rowValue.localizedCaseInsensitiveContains("Active")
        }
        if !isActive {
            isActive = app.staticTexts["Active"].exists
        }
        XCTAssertTrue(
            isActive,
            "Expected Netflix to expose an Active foreground indicator; label=\(netflixRow.label)"
        )
    }
}
