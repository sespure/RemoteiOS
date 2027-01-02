// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation
import XCTest

final class M5FlowUITests: XCTestCase {
    // MARK: - Remote controls & corner quick-buttons (M5.67–M5.69)

    @MainActor
    func testRemoteControlsAndQuickButtonsInConnectedMock() {
        let app = launchApp(scenario: "connected")

        // M5.67: the segmented D-Pad | Media | 123 selector and Media mode are gone.
        assertNotExists("remote.mode.dpad", in: app, "Segmented D-Pad mode selector should be removed")
        assertNotExists("remote.mode.media", in: app, "Segmented Media mode selector should be removed")
        assertNotExists("remote.mode.numeric", in: app, "Segmented 123 mode selector should be removed")
        assertNotExists("remote.media.playPause", in: app, "Media mode controls should be removed")
        assertNotExists("remote.media.rewind", in: app, "Rewind media control should be removed")
        assertNotExists("remote.media.fastForward", in: app, "Fast-Forward media control should be removed")
        assertNotExists("remote.digit.5", in: app, "Legacy full-screen numeric mode should be removed")

        assertExists("remote.dpad.ok", in: app, "Expected persistent D-pad OK button")
        assertExists("remote.dpad.up", in: app, "Expected persistent D-pad Up button")
        assertExists("remote.pinnedAppsGrid", in: app, "Expected pinned apps grid")
        assertExists("remote.brightnessSlider", in: app, "Expected vertical brightness slider")
        assertExists("remote.volumeSlider", in: app, "Expected vertical volume slider")
        assertExists("remote.volume.mute", in: app, "Expected mute button below volume slider")
        assertExists("remote.button.home", in: app, "Home should stay always visible")
        assertExists("remote.button.back", in: app, "Back should stay always visible")
        assertExists("remote.channel.up", in: app, "Expected Channel Up button")
        assertExists("remote.channel.down", in: app, "Expected Channel Down button")
        assertExists("remote.screenOffButton", in: app, "Expected Screen Off button between channels")

        // Verify removed legacy Remote chrome/buttons are gone
        assertNotExists("remote.tvManagerButton", in: app, "Duplicate TV Manager button should be removed")
        assertNotExists("remote.powerButton", in: app, "Bottom Power Off button should be removed")
        assertNotExists("remote.disconnectButton", in: app, "Bottom Disconnect button should be removed")
        assertNotExists("remote.volume.up", in: app, "1-step Volume Up button should be removed")
        assertNotExists("remote.volume.down", in: app, "1-step Volume Down button should be removed")
        assertNotExists("remote.statusCard", in: app, "Connected TV summary card should be replaced by pinned apps")
        assertNotExists("remote.color.red", in: app, "Wide color-key row should be removed")

        // Verify brightness slider is left of D-pad and volume slider is right of D-pad
        let brightnessFrame = element(withIdentifier: "remote.brightnessSlider", in: app).frame
        let okFrame = element(withIdentifier: "remote.dpad.ok", in: app).frame
        let volumeFrame = element(withIdentifier: "remote.volumeSlider", in: app).frame
        let muteFrame = element(withIdentifier: "remote.volume.mute", in: app).frame
        let homeFrame = element(withIdentifier: "remote.button.home", in: app).frame
        let backFrame = element(withIdentifier: "remote.button.back", in: app).frame
        XCTAssertLessThan(brightnessFrame.midX, okFrame.midX, "Brightness slider should be left of main D-pad controls")
        XCTAssertGreaterThan(volumeFrame.midX, okFrame.midX, "Volume slider should be right of main D-pad controls")
        XCTAssertGreaterThanOrEqual(muteFrame.minY, volumeFrame.maxY - 2, "Mute button should sit below the volume slider")
        XCTAssertGreaterThanOrEqual(homeFrame.minY, volumeFrame.maxY - 2, "Home button should sit below the volume slider")
        XCTAssertTrue(homeFrame.maxX <= muteFrame.minX + 1, "Home button should sit immediately left of Mute")
        XCTAssertLessThan(abs(homeFrame.midY - muteFrame.midY), 4, "Home and Mute should share a horizontal row")
        XCTAssertLessThan(abs(homeFrame.midY - backFrame.midY), 4, "Home should sit parallel to Back")
        XCTAssertFalse(homeFrame.intersects(muteFrame), "Home and Mute should not overlap")

        // M5.68/M5.69: corner quick-buttons flank the deck near their slider side.
        let colorMenu = element(withIdentifier: "remote.colorMenu", in: app)
        let numericButton = element(withIdentifier: "remote.numericKeypadButton", in: app)
        XCTAssertTrue(colorMenu.exists, "Expected Color Keys quick-button")
        XCTAssertEqual(colorMenu.label, "Color Keys", "Expected Color Keys accessibility label")
        XCTAssertTrue(colorMenu.isHittable, "Expected Color Keys quick-button to be hittable")
        XCTAssertTrue(numericButton.exists, "Expected Numeric Keypad quick-button")
        XCTAssertEqual(numericButton.label, "Numeric Keypad", "Expected Numeric Keypad accessibility label")
        XCTAssertTrue(numericButton.isHittable, "Expected Numeric Keypad quick-button to be hittable")
        for (name, frame) in [("remote.colorMenu", colorMenu.frame), ("remote.numericKeypadButton", numericButton.frame)] {
            XCTAssertGreaterThanOrEqual(frame.width, 43.25, "Expected \(name) width >= 44pt")
            XCTAssertGreaterThanOrEqual(frame.height, 43.25, "Expected \(name) height >= 44pt")
        }
        XCTAssertGreaterThan(colorMenu.frame.midX, okFrame.midX, "Color Keys should sit on the Volume side")
        XCTAssertLessThan(numericButton.frame.midX, okFrame.midX, "Numeric Keypad should sit on the Brightness side")
        XCTAssertLessThanOrEqual(colorMenu.frame.maxX, volumeFrame.minX + 1, "Color Keys should sit left of the Volume slider")
        XCTAssertGreaterThanOrEqual(numericButton.frame.minX, brightnessFrame.maxX - 1, "Numeric Keypad should sit right of the Brightness slider")
        XCTAssertFalse(colorMenu.frame.intersects(volumeFrame), "Color Keys should not overlap the Volume slider")
        XCTAssertFalse(numericButton.frame.intersects(brightnessFrame), "Numeric Keypad should not overlap the Brightness slider")
        let upFrame = element(withIdentifier: "remote.dpad.up", in: app).frame
        XCTAssertFalse(colorMenu.frame.intersects(upFrame), "Color Keys should not overlap the D-pad")
        XCTAssertFalse(numericButton.frame.intersects(upFrame), "Numeric Keypad should not overlap the D-pad")

        // M5.68: native color-key menu exposes all four semantic color options.
        tapElement("remote.colorMenu", in: app)
        for (identifier, label) in [
            ("remote.color.red", "Red"),
            ("remote.color.green", "Green"),
            ("remote.color.yellow", "Yellow"),
            ("remote.color.blue", "Blue")
        ] {
            let item = element(withIdentifier: identifier, in: app)
            XCTAssertTrue(waitForElement(item, timeout: 3), "Expected color key menu item \(identifier)")
            XCTAssertEqual(item.label, label, "Expected color key label \(label)")
            XCTAssertTrue(item.isHittable, "Expected color key menu item \(identifier) to be hittable")
        }
        tapElement("remote.color.blue", in: app)
        XCTAssertTrue(
            waitForElementToDisappear(element(withIdentifier: "remote.color.blue", in: app), timeout: 3),
            "Expected color menu to dismiss after choosing a color key"
        )

        // M5.69: numeric keypad opens as an anchored popover and can be dismissed.
        tapElement("remote.numericKeypadButton", in: app)
        let digit5 = element(withIdentifier: "remote.digit.5", in: app)
        XCTAssertTrue(waitForElement(digit5, timeout: 3), "Expected numeric keypad popover")
        for digit in 0...9 {
            assertExists("remote.digit.\(digit)", in: app, "Expected popover digit \(digit)")
        }
        assertExists("remote.numeric.list", in: app, "Expected Channel List control in numeric popover")
        assertExists("remote.digit.enter", in: app, "Expected Enter control in numeric popover")
        XCTAssertTrue(digit5.isHittable, "Expected numeric digit 5 in popover to be hittable")
        XCTAssertGreaterThanOrEqual(digit5.frame.width, 43.25, "Expected digit 5 width >= 44pt")
        XCTAssertGreaterThanOrEqual(digit5.frame.height, 43.25, "Expected digit 5 height >= 44pt")
        assertExists("remote.button.home", in: app, "Home should remain present in the persistent deck")

        tapElement("remote.numericKeypad.close", in: app)
        XCTAssertTrue(
            waitForElementToDisappear(element(withIdentifier: "remote.digit.5", in: app), timeout: 3),
            "Expected numeric keypad popover to dismiss"
        )
        assertExists("remote.dpad.ok", in: app, "Expected persistent D-pad after closing keypad")

        tapElement("remote.numericKeypadButton", in: app)
        XCTAssertTrue(waitForElement(element(withIdentifier: "remote.digit.5", in: app), timeout: 3), "Expected keypad reopen")
        tapElement("remote.digit.5", in: app)
        XCTAssertEqual(app.state, .runningForeground, "Expected digit dispatch not to crash the app")
        if element(withIdentifier: "remote.numericKeypad.close", in: app).exists {
            tapElement("remote.numericKeypad.close", in: app)
        }

        // Verify Screen Off sits between Channel Down and Channel Up
        let chDownFrame = element(withIdentifier: "remote.channel.down", in: app).frame
        let screenOffFrame = element(withIdentifier: "remote.screenOffButton", in: app).frame
        let chUpFrame = element(withIdentifier: "remote.channel.up", in: app).frame
        XCTAssertGreaterThan(screenOffFrame.midX, chDownFrame.midX, "Screen Off should be right of Channel Down")
        XCTAssertLessThan(screenOffFrame.midX, chUpFrame.midX, "Screen Off should be left of Channel Up")
    }

    // MARK: - Touchpad

    @MainActor
    func testTouchpadSurfaceAndQuickStripInConnectedMock() {
        let app = launchApp(scenario: "connected")

        tabButton(named: "Touchpad", in: app).tap()
        XCTAssertTrue(
            waitForElement(element(withIdentifier: "touchpadTabContent", in: app), timeout: 3),
            "Expected the Touchpad tab content"
        )
        assertExists("touchpad.surface", in: app, "Expected touchpad surface")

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
            assertNotExists(identifier, in: app, "Expected removed accessible touchpad control \(identifier) not to exist")
        }

        let surfaceFrame = element(withIdentifier: "touchpad.surface", in: app).frame
        for identifier in ["touchpad.quick.back", "touchpad.quick.home", "touchpad.quick.mute"] {
            let quickControl = element(withIdentifier: identifier, in: app)
            XCTAssertTrue(
                quickControl.exists,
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

        tabButton(named: "Apps", in: app).tap()
        XCTAssertTrue(
            waitForElement(element(withIdentifier: "appsTabContent", in: app), timeout: 3),
            "Expected the Apps tab content"
        )

        let searchField = element(withIdentifier: "apps.searchField", in: app)
        let netflix = element(withIdentifier: "apps.app.netflix", in: app)
        let hdmi1 = element(withIdentifier: "apps.input.HDMI_1", in: app)
        assertExists("apps.searchField", in: app, "Expected apps search field")
        assertExists("apps.refreshButton", in: app, "Expected apps refresh button")
        XCTAssertTrue(netflix.exists, "Expected Netflix app tile")
        XCTAssertTrue(hdmi1.exists, "Expected HDMI 1 input tile")

        // Verify Inputs tiles render in a 2-column grid (sorted connected first, then label:
        // row 0 = HDMI 1 + Component, row 1 = HDMI 2).
        let component = element(withIdentifier: "apps.input.COMP_1", in: app)
        let hdmi2 = element(withIdentifier: "apps.input.HDMI_2", in: app)
        XCTAssertTrue(component.exists, "Expected Component input tile")
        XCTAssertTrue(hdmi2.exists, "Expected HDMI 2 input tile")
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
        XCTAssertGreaterThan(
            hdmi2.frame.minY,
            hdmi1.frame.maxY - 2,
            "Expected HDMI 2 tile on the second row"
        )

        // Verify Apps tiles also render 2 per row (alphabetical: row 0 = Apple TV + Disney+).
        let appleTV = element(withIdentifier: "apps.app.com.apple.appletv", in: app)
        let disneyPlus = element(withIdentifier: "apps.app.com.disney.disneyplus-prod", in: app)
        XCTAssertTrue(appleTV.exists, "Expected Apple TV app tile")
        XCTAssertTrue(disneyPlus.exists, "Expected Disney+ app tile")
        XCTAssertLessThan(
            abs(appleTV.frame.minY - disneyPlus.frame.minY),
            12,
            "Expected two app tiles on the same row"
        )

        searchField.tap()
        searchField.typeText("Net")

        XCTAssertTrue(
            waitForElementToDisappear(hdmi1, timeout: 3),
            "Expected HDMI 1 input to be filtered out by the 'Net' search"
        )
        XCTAssertTrue(netflix.exists, "Expected Netflix to remain visible while searching for 'Net'")

        let clearButton = element(withIdentifier: "apps.clearSearchButton", in: app)
        XCTAssertTrue(clearButton.exists, "Expected clear search button")
        XCTAssertTrue(clearButton.isHittable, "Expected clear search button to be hittable")
        clearButton.tap()

        XCTAssertTrue(
            waitForElement(hdmi1, timeout: 3),
            "Expected HDMI 1 input to return after clearing search"
        )
        XCTAssertTrue(netflix.exists, "Expected Netflix app row after clearing search")

        assertNetflixShowsForegroundState(in: app)
    }

    // MARK: - TV Manager: pairing & diagnostics

    @MainActor
    func testTVManagerPairingCountdownAndDiagnostics() {
        let pairingApp = launchApp(scenario: "pairing")
        openTVManager(in: pairingApp)
        assertExists("tvManager.pairingCard", in: pairingApp, "Expected pairing card")
        let countdown = element(withIdentifier: "tvManager.pairingCountdown", in: pairingApp)
        XCTAssertTrue(countdown.exists, "Expected pairing countdown")

        let countdownText = countdown.label + " " + ((countdown.value as? String) ?? "")
        let hasDigit = countdownText.rangeOfCharacter(from: .decimalDigits) != nil
        let matchesCountdown = countdownText.range(of: "\\d+:\\d\\d", options: .regularExpression) != nil
            || (hasDigit && countdownText.lowercased().contains("s"))
        let fallbackTimer: Bool
        if matchesCountdown {
            fallbackTimer = false
        } else {
            fallbackTimer = pairingApp.staticTexts
                .matching(NSPredicate(format: "label MATCHES %@", ".*\\d+:\\d\\d.*"))
                .firstMatch
                .exists
        }
        XCTAssertTrue(
            matchesCountdown || fallbackTimer,
            "Expected pairing countdown to contain a timer, got '\(countdownText)'"
        )

        let doneButton = element(withIdentifier: "tvManager.doneButton", in: pairingApp)
        XCTAssertTrue(doneButton.exists, "Expected TV Manager Done button")
        doneButton.tap()
        XCTAssertTrue(
            waitForElementToDisappear(element(withIdentifier: "tvManagerContent", in: pairingApp), timeout: 3),
            "Expected TV Manager sheet to dismiss"
        )

        let app = launchApp(scenario: "connected")
        openTVManager(in: app)
        assertExists("tvManager.profile.0", in: app, "Expected first profile row")

        let diagnosticsButton = element(withIdentifier: "tvManager.diagnosticsButton", in: app)
        XCTAssertTrue(diagnosticsButton.exists, "Expected diagnostics button")
        XCTAssertTrue(diagnosticsButton.isHittable, "Expected diagnostics button to be hittable")
        diagnosticsButton.tap()

        XCTAssertTrue(
            waitForElement(element(withIdentifier: "diagnosticsContent", in: app), timeout: 3),
            "Expected diagnostics content"
        )
        let diagnosticsNavBar = app.navigationBars["Diagnostics"]
        let diagnosticsTitle = app.staticTexts["Diagnostics"]
        XCTAssertTrue(
            diagnosticsNavBar.exists || diagnosticsTitle.exists,
            "Expected Diagnostics title"
        )

        let copyButton = element(withIdentifier: "diagnostics.copyButton", in: app)
        XCTAssertTrue(copyButton.exists, "Expected diagnostics copy button")
        copyButton.tap()
        XCTAssertEqual(app.state, .runningForeground, "Expected copy diagnostics not to crash the app")

        let backButton = diagnosticsNavBar.buttons.element(boundBy: 0)
        XCTAssertTrue(backButton.exists, "Expected back button in Diagnostics")
        backButton.tap()

        let tvManagerDone = element(withIdentifier: "tvManager.doneButton", in: app)
        XCTAssertTrue(
            waitForElement(tvManagerDone, timeout: 3),
            "Expected TV Manager Done button after diagnostics"
        )
        tvManagerDone.tap()
        XCTAssertTrue(
            waitForElementToDisappear(element(withIdentifier: "tvManagerContent", in: app), timeout: 3),
            "Expected TV Manager sheet to dismiss after diagnostics"
        )
    }

    // MARK: - TV Manager: add profile

    @MainActor
    func testTVManagerAddProfileValidationAndSave() {
        let app = launchApp(scenario: "empty")
        openTVManager(in: app)

        tapElement("tvManager.addButton", in: app)
        XCTAssertTrue(
            waitForElement(element(withIdentifier: "tvManager.editorContent", in: app), timeout: 3),
            "Expected TV profile editor"
        )
        assertExists("tvManager.editor.save", in: app, "Expected editor Save button")

        let hostField = textField(withIdentifier: "tvManager.editor.host", in: app)
        XCTAssertTrue(hostField.exists, "Expected host field")
        XCTAssertTrue(hostField.isHittable, "Expected host field to be hittable")

        let nameField = textField(withIdentifier: "tvManager.editor.name", in: app)
        XCTAssertTrue(nameField.exists, "Expected name field")
        XCTAssertTrue(nameField.isHittable, "Expected name field to be hittable")
        nameField.tap()
        nameField.typeText("Office TV")

        hostField.tap()
        hostField.typeText("192.168.1.50")

        let saveButton = element(withIdentifier: "tvManager.editor.save", in: app)
        XCTAssertTrue(saveButton.exists, "Expected Save button to exist")
        XCTAssertTrue(saveButton.isHittable, "Expected Save button to be hittable")
        saveButton.tap()

        XCTAssertTrue(
            waitForElementToDisappear(element(withIdentifier: "tvManager.editorContent", in: app), timeout: 5),
            "Expected editor to dismiss after saving"
        )
        assertExists("tvManagerContent", in: app, "Expected to return to TV Manager root after saving")
        assertExists("tvManager.profile.0", in: app, "Expected newly saved profile row")
    }

    // MARK: - Settings

    @MainActor
    func testSettingsControlsPersistAppearance() {
        let app = launchApp(scenario: "connected")
        let settingsButton = element(withIdentifier: "shell.settingsButton", in: app)
        XCTAssertTrue(settingsButton.exists, "Expected Settings button")
        XCTAssertTrue(settingsButton.isHittable, "Expected Settings button to be hittable")
        settingsButton.tap()

        XCTAssertTrue(
            waitForElement(element(withIdentifier: "settingsContent", in: app), timeout: 3),
            "Expected Settings sheet"
        )
        assertExists("settings.appearancePicker", in: app, "Expected Settings appearance picker")

        let lightButton = app.buttons["Light"].firstMatch
        XCTAssertTrue(lightButton.exists, "Expected Light appearance option")
        XCTAssertTrue(lightButton.isHittable, "Expected Light appearance option to be hittable")
        lightButton.tap()

        let amberButton = element(withIdentifier: "settings.accent.amber", in: app)
        XCTAssertTrue(amberButton.exists, "Expected amber accent button")
        XCTAssertTrue(amberButton.isHittable, "Expected amber accent button to be hittable")
        amberButton.tap()

        let identifiers = [
            "settings.hapticsToggle",
            "settings.sensitivitySlider",
            "settings.invertScrollToggle",
            "settings.transportPicker",
            "settings.autoReconnectToggle",
            "settings.wolRetriesPicker",
            "settings.swapSidesToggle",
            "settings.screenOffToggle",
            "settings.pinnedApps.manageButton",
            "settings.licenseText",
            "settings.privacyText"
        ]
        for identifier in identifiers {
            assertExists(identifier, in: app, "Expected Settings control \(identifier)")
        }

        let doneButton = element(withIdentifier: "settings.doneButton", in: app)
        XCTAssertTrue(doneButton.exists, "Expected Settings Done button")
        doneButton.tap()
        XCTAssertTrue(
            waitForElementToDisappear(element(withIdentifier: "settingsContent", in: app), timeout: 3),
            "Expected Settings content to disappear after dismissal"
        )
        XCTAssertFalse(app.navigationBars["Settings"].exists, "Expected Settings sheet to dismiss")
    }

    @MainActor
    func testSwapVolumeAndBrightnessSidesSwapsLinkedGroups() {
        let app = launchApp(scenario: "connected")
        let settingsButton = element(withIdentifier: "shell.settingsButton", in: app)
        XCTAssertTrue(settingsButton.isHittable, "Expected Settings button to be hittable")
        settingsButton.tap()

        XCTAssertTrue(
            waitForElement(element(withIdentifier: "settingsContent", in: app), timeout: 3),
            "Expected Settings sheet"
        )

        let swapToggle = element(withIdentifier: "settings.swapSidesToggle", in: app)
        XCTAssertTrue(waitForElement(swapToggle, timeout: 3), "Expected Swap Volume & Brightness Sides toggle")
        for _ in 0..<8 where !swapToggle.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(swapToggle.isHittable, "Expected swap sides toggle to be reachable after scrolling")
        // Tap the trailing switch control rather than the label area; the
        // accessibility identifier covers the full row.
        swapToggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(swapToggle.value as? String, "1", "Expected swap sides switch to turn on")

        let doneButton = element(withIdentifier: "settings.doneButton", in: app)
        XCTAssertTrue(doneButton.isHittable, "Expected Done button to stay reachable")
        doneButton.tap()
        XCTAssertTrue(
            waitForElementToDisappear(element(withIdentifier: "settingsContent", in: app), timeout: 3),
            "Expected Settings sheet to dismiss"
        )

        let window = app.windows.firstMatch.frame
        let dpadOK = element(withIdentifier: "remote.dpad.ok", in: app)
        let brightness = element(withIdentifier: "remote.brightnessSlider", in: app)
        let volume = element(withIdentifier: "remote.volumeSlider", in: app)
        let mute = element(withIdentifier: "remote.volume.mute", in: app)
        let home = element(withIdentifier: "remote.button.home", in: app)
        let pictureMode = element(withIdentifier: "remote.pictureModeMenu", in: app)
        let back = element(withIdentifier: "remote.button.back", in: app)
        let colorMenu = element(withIdentifier: "remote.colorMenu", in: app)
        let numericButton = element(withIdentifier: "remote.numericKeypadButton", in: app)
        XCTAssertTrue(waitForElement(brightness, timeout: 3), "Expected Remote controls after dismissing Settings")

        XCTAssertGreaterThan(brightness.frame.midX, dpadOK.frame.midX, "Expected Brightness group on the right")
        XCTAssertLessThan(volume.frame.midX, dpadOK.frame.midX, "Expected Volume group on the left")
        XCTAssertLessThan(mute.frame.midX, dpadOK.frame.midX, "Expected Mute to move left with Volume")
        XCTAssertLessThan(home.frame.midX, mute.frame.midX, "Expected Home immediately left of Mute after swap")
        XCTAssertGreaterThan(pictureMode.frame.midX, dpadOK.frame.midX, "Expected Picture Mode on the right with Brightness")
        XCTAssertGreaterThan(back.frame.midX, pictureMode.frame.midX, "Expected Back to stay right of Picture Mode after swap")
        XCTAssertLessThanOrEqual(back.frame.maxX, window.maxX, "Expected Back to remain inside the screen")
        XCTAssertGreaterThanOrEqual(home.frame.minX, window.minX, "Expected Home to remain inside the screen")
        XCTAssertTrue(home.isHittable, "Expected Home to remain hittable after swap")
        XCTAssertTrue(mute.isHittable, "Expected Mute to remain hittable after swap")
        XCTAssertTrue(back.isHittable, "Expected Back to remain hittable after swap")

        // M5.68/M5.69: corner quick-buttons follow their slider groups after swap.
        XCTAssertTrue(colorMenu.exists, "Expected Color Keys quick-button after swap")
        XCTAssertTrue(numericButton.exists, "Expected Numeric Keypad quick-button after swap")
        XCTAssertLessThan(colorMenu.frame.midX, dpadOK.frame.midX, "Expected Color Keys to stay near Volume on the left")
        XCTAssertGreaterThanOrEqual(colorMenu.frame.minX, volume.frame.maxX - 1, "Expected Color Keys right of the Volume slider")
        XCTAssertGreaterThan(numericButton.frame.midX, dpadOK.frame.midX, "Expected Numeric Keypad to stay near Brightness on the right")
        XCTAssertLessThanOrEqual(numericButton.frame.maxX, brightness.frame.minX + 1, "Expected Numeric Keypad left of the Brightness slider")
        XCTAssertFalse(colorMenu.frame.intersects(volume.frame), "Color Keys should not overlap Volume after swap")
        XCTAssertFalse(numericButton.frame.intersects(brightness.frame), "Numeric Keypad should not overlap Brightness after swap")
        XCTAssertFalse(colorMenu.frame.intersects(dpadOK.frame), "Color Keys should not overlap D-pad after swap")
        XCTAssertFalse(numericButton.frame.intersects(dpadOK.frame), "Numeric Keypad should not overlap D-pad after swap")
        XCTAssertTrue(colorMenu.isHittable, "Expected Color Keys hittable after swap")
        XCTAssertTrue(numericButton.isHittable, "Expected Numeric Keypad hittable after swap")
    }

    // MARK: - Helpers

    @MainActor
    private func openTVManager(
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let tvPill = element(withIdentifier: "shell.tvPill", in: app)
        XCTAssertTrue(tvPill.exists, "Expected TV status pill", file: file, line: line)
        XCTAssertTrue(tvPill.isHittable, "Expected TV status pill to be hittable", file: file, line: line)
        tvPill.tap()

        let menuAction = element(withIdentifier: "shell.tvPill.manageTVs", in: app)
        XCTAssertTrue(
            waitForElement(menuAction, timeout: 3),
            "Expected the TV quick-switch menu to expose Manage TVs",
            file: file,
            line: line
        )
        menuAction.tap()

        XCTAssertTrue(
            waitForElement(element(withIdentifier: "tvManagerContent", in: app), timeout: 3),
            "Expected TV Manager sheet",
            file: file,
            line: line
        )
    }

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

    @MainActor
    private func textField(withIdentifier identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func tabButton(named title: String, in app: XCUIApplication) -> XCUIElement {
        let tabBarButton = app.tabBars.buttons[title]
        if tabBarButton.exists {
            return tabBarButton
        }
        return app.buttons[title]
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

    @MainActor
    private func assertExists(
        _ identifier: String,
        in app: XCUIApplication,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(
            element(withIdentifier: identifier, in: app).exists,
            message,
            file: file,
            line: line
        )
    }

    @MainActor
    private func assertNotExists(
        _ identifier: String,
        in app: XCUIApplication,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertFalse(
            element(withIdentifier: identifier, in: app).exists,
            message,
            file: file,
            line: line
        )
    }

    @MainActor
    private func tapElement(
        _ identifier: String,
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let target = element(withIdentifier: identifier, in: app)
        XCTAssertTrue(target.exists, "Expected element \(identifier) to exist", file: file, line: line)
        XCTAssertTrue(target.isHittable, "Expected element \(identifier) to be hittable", file: file, line: line)
        target.tap()
    }

    @MainActor
    private func assertNetflixShowsForegroundState(in app: XCUIApplication) {
        assertNotExists(
            "apps.app.netflix.foregroundBadge",
            in: app,
            "Active app cards must not show a visible Active badge"
        )
        let netflixRow = element(withIdentifier: "apps.app.netflix", in: app)
        let rowLabel = netflixRow.label
        let rowValue = (netflixRow.value as? String) ?? ""
        let isActive = rowLabel.localizedCaseInsensitiveContains("Active")
            || rowValue.localizedCaseInsensitiveContains("Active")
            || app.staticTexts["Active"].exists
        XCTAssertTrue(
            isActive,
            "Expected Netflix to preserve Active semantics for accessibility; label=\(rowLabel)"
        )
    }
}
