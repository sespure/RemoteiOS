// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import XCTest

/// Deterministic simulator accessibility pass (M7.6).
///
/// Environment overrides are injected through DEBUG launch arguments parsed by
/// `DebugAccessibilityConfiguration`; simulator-wide accessibility settings are
/// never mutated. Each test waits once for the shell root and then asserts on
/// the live accessibility tree.
final class AccessibilityPassUITests: XCTestCase {
    private let minimumHitTarget: CGFloat = 44
    private let hitTargetTolerance: CGFloat = 0.75
    /// System controls (toolbar buttons, switches, UISlider) render at their
    /// standard UIKit metrics and rely on system hit slop rather than a 44pt
    /// visual frame; app-owned custom controls are still checked at 44pt.
    private let systemToolbarMinimumHeight: CGFloat = 32
    private let systemToggleMinimumHeight: CGFloat = 28
    private let systemSliderMinimumHeight: CGFloat = 31

    // MARK: - Shell, Remote, VoiceOver semantics and hit targets

    @MainActor
    func testShellAndRemoteVoiceOverSemanticsAndHitTargets() {
        let app = launchApp()

        assertControl("shell.tvPill", label: "Living Room OLED, Connected", in: app, hittable: true)
        assertControl("shell.settingsButton", label: "Settings", in: app, hittable: true)
        assertControl("shell.powerButton", label: "Power Off", in: app, hittable: true)

        for title in ["Remote", "Touchpad", "Apps"] {
            let tab = tabButton(named: title, in: app)
            XCTAssertTrue(tab.exists, "Expected \(title) tab")
            XCTAssertEqual(tab.label, title, "Expected \(title) tab accessibility label")
            assertHitTarget(tab, name: "\(title) tab", hittable: true)
        }

        // M5.67: segmented mode selector is removed; persistent deck exposes
        // dedicated corner quick-buttons instead.
        for removed in ["remote.mode.dpad", "remote.mode.media", "remote.mode.numeric"] {
            XCTAssertFalse(
                element(withIdentifier: removed, in: app).exists,
                "Expected removed mode selector control \(removed) not to exist"
            )
        }
        assertControl("remote.colorMenu", label: "Color Keys", in: app, hittable: true)
        assertControl("remote.numericKeypadButton", label: "Numeric Keypad", in: app, hittable: true)

        // Core D-pad hardware cluster.
        assertControl("remote.dpad.ok", label: "OK", in: app, hittable: true)
        for (identifier, label) in [
            ("remote.dpad.up", "Up"),
            ("remote.dpad.down", "Down"),
            ("remote.dpad.left", "Left"),
            ("remote.dpad.right", "Right")
        ] {
            assertControl(identifier, label: label, in: app)
        }

        // Flanking sliders, mute, picture mode, and back corner button.
        assertControl("remote.brightnessSlider", label: "Brightness", in: app, hittable: true)
        assertControl("remote.volumeSlider", label: "Volume", in: app, hittable: true)
        assertControl("remote.volume.mute", label: "Mute", in: app, hittable: true)
        assertControl("remote.pictureModeMenu", label: "Picture Mode", in: app, hittable: true)
        assertControl("remote.button.back", label: "Back", in: app, hittable: true)

        // Navigation row and channel row.
        for (identifier, label) in [
            ("remote.button.home", "Home"),
            ("remote.button.input", "Inputs"),
            ("remote.button.menu", "Menu"),
            ("remote.button.info", "Info"),
            ("remote.channel.down", "Channel Down"),
            ("remote.channel.up", "Channel Up"),
            ("remote.screenOffButton", "Screen Off")
        ] {
            assertControl(identifier, label: label, in: app, hittable: true)
        }

        // Pinned app grid exposes labeled, hittable tiles (empty slots use "Pin App").
        XCTAssertTrue(element(withIdentifier: "remote.pinnedAppsGrid", in: app).exists, "Expected pinned apps grid")
        assertControl("remote.pinSlot.0", label: "Pin App", in: app, hittable: true)

        // M5.67/M5.68: no Media mode; the corner Color Keys menu exposes all four keys.
        for removed in [
            "remote.media.rewind",
            "remote.media.playPause",
            "remote.media.fastForward"
        ] {
            XCTAssertFalse(
                element(withIdentifier: removed, in: app).exists,
                "Expected removed Media mode control \(removed) not to exist"
            )
        }
        tapElement("remote.colorMenu", in: app)
        for (identifier, label) in [
            ("remote.color.red", "Red"),
            ("remote.color.green", "Green"),
            ("remote.color.yellow", "Yellow"),
            ("remote.color.blue", "Blue")
        ] {
            let item = element(withIdentifier: identifier, in: app)
            XCTAssertTrue(
                item.waitForExistence(timeout: 2),
                "Expected color key menu item \(identifier)"
            )
            XCTAssertEqual(item.label, label, "Unexpected accessibility label for \(identifier)")
            // Native system menu rows use UIKit menu metrics (42pt tall)
            // and rely on system hit slop, like other system-provided chrome.
            XCTAssertTrue(item.isHittable, "Expected system menu item \(identifier) to be hittable")
        }
        tapElement("remote.color.blue", in: app)
        XCTAssertTrue(
            element(withIdentifier: "remote.color.blue", in: app).waitForNonExistence(timeout: 2),
            "Expected color keys menu to dismiss"
        )

        // M5.69: numeric keypad popover controls.
        tapElement("remote.numericKeypadButton", in: app)
        XCTAssertTrue(
            element(withIdentifier: "remote.digit.5", in: app).waitForExistence(timeout: 2),
            "Expected numeric keypad popover controls"
        )
        for digit in 0...9 {
            assertControl("remote.digit.\(digit)", label: "Digit \(digit)", in: app, hittable: true)
        }
        assertControl("remote.numeric.list", label: "Channel List", in: app, hittable: true)
        assertControl("remote.digit.enter", label: "Enter", in: app, hittable: true)
        assertControl("remote.numericKeypad.close", label: "Close Numeric Keypad", in: app, hittable: true)
        XCTAssertTrue(
            element(withIdentifier: "remote.button.home", in: app).exists,
            "Home should remain present in the persistent deck while the keypad is open"
        )
        tapElement("remote.numericKeypad.close", in: app)
        XCTAssertTrue(
            element(withIdentifier: "remote.digit.5", in: app).waitForNonExistence(timeout: 2),
            "Expected numeric keypad popover to dismiss"
        )
        assertControl("remote.dpad.ok", label: "OK", in: app, hittable: true)
    }

    // MARK: - Touchpad direct interaction and quick strip

    @MainActor
    func testTouchpadDirectInteractionAndQuickControls() {
        let app = launchApp()
        tapTab("Touchpad", expecting: "touchpadTabContent", in: app)

        let surface = element(withIdentifier: "touchpad.surface", in: app)
        XCTAssertTrue(surface.exists, "Expected touchpad gesture surface")
        XCTAssertEqual(surface.label, "Touchpad surface")
        assertHitTarget(surface, name: "Touchpad surface", hittable: true)
        XCTAssertGreaterThanOrEqual(
            surface.frame.height,
            160,
            "Expected touchpad surface to preserve its minimum interactive height"
        )

        let surfaceFrame = surface.frame
        for (identifier, label) in [
            ("touchpad.quick.back", "Back"),
            ("touchpad.quick.home", "Home"),
            ("touchpad.quick.mute", "Mute")
        ] {
            let control = assertControl(identifier, label: label, in: app, hittable: true)
            XCTAssertFalse(
                control.frame.intersects(surfaceFrame),
                "Expected \(identifier) not to overlap the touchpad surface"
            )
        }
    }

    // MARK: - Apps, TV Manager, and Settings semantics

    @MainActor
    func testAppsAndSheetsVoiceOverSemanticsAndHitTargets() {
        let app = launchApp()
        tapTab("Apps", expecting: "appsTabContent", in: app)

        assertControl("apps.searchField", label: "Search apps and inputs", in: app, hittable: true)
        assertControl("apps.refreshButton", label: "Refresh Apps and Inputs", in: app, hittable: true)

        let netflix = assertControl("apps.app.netflix", label: "Netflix, Active, app", in: app, hittable: true)
        XCTAssertEqual(netflix.value as? String, "Active")
        assertControl("apps.input.HDMI_1", label: "HDMI 1, Connected, input", in: app, hittable: true)

        // TV Manager sheet.
        openTVManager(in: app)
        assertControl(
            "tvManager.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        assertControl("tvManager.addButton", label: "Add TV", in: app, hittable: true)
        assertControl("tvManager.scanButton", label: "Scan Local Network", in: app, hittable: true)
        assertControl("tvManager.diagnosticsButton", label: "Diagnostics", in: app, hittable: true)

        let profileRow = element(withIdentifier: "tvManager.profile.0", in: app)
        XCTAssertTrue(profileRow.exists, "Expected saved TV profile row")
        XCTAssertTrue(
            profileRow.label.contains("Living Room OLED"),
            "Expected profile row label to include TV name, got '\(profileRow.label)'"
        )
        assertControl("tvManager.connect.0", label: "Disconnect", in: app)
        assertControl("tvManager.edit.0", label: "Edit", in: app)
        assertControl("tvManager.delete.0", label: "Delete", in: app)
        dismissSheet(named: "TV Manager", doneIdentifier: "tvManager.doneButton", in: app)

        // Settings sheet.
        openSettings(in: app)
        assertControl(
            "settings.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        assertControl("settings.appearancePicker", label: "Appearance", in: app)
        for (identifier, label) in [
            ("settings.accent.neutral", "Neutral"),
            ("settings.accent.blue", "Blue"),
            ("settings.accent.violet", "Violet"),
            ("settings.accent.amber", "Amber"),
            ("settings.accent.green", "Green")
        ] {
            assertControl(identifier, label: label, in: app)
        }
        for (identifier, label) in [
            ("settings.hapticsToggle", "In-App Haptics"),
            ("settings.invertScrollToggle", "Invert Scroll Direction"),
            ("settings.autoReconnectToggle", "Auto-Reconnect to Last TV"),
            ("settings.swapSidesToggle", "Swap Volume & Brightness Sides"),
            ("settings.screenOffToggle", "Show Screen Off Button")
        ] {
            assertControl(identifier, label: label, in: app, minimumHeight: systemToggleMinimumHeight)
        }
        assertControl(
            "settings.sensitivitySlider",
            label: "Touchpad sensitivity",
            in: app,
            minimumHeight: systemSliderMinimumHeight
        )
        assertControl("settings.transportPicker", label: "Default connection transport", in: app)
        assertControl("settings.wolRetriesPicker", label: "Wake-on-LAN Attempts", in: app)
        assertControl("settings.pinnedApps.manageButton", label: "Manage Pinned Apps", in: app)
        assertControl("settings.resetButton", label: "Reset Settings", in: app)
        dismissSheet(named: "Settings", doneIdentifier: "settings.doneButton", in: app)
    }

    // MARK: - XCTest accessibility audit

    @MainActor
    func testAccessibilityAuditOnCoreScreens() {
        let app = launchApp()
        audit(app, context: "Remote tab")

        tapTab("Touchpad", expecting: "touchpadTabContent", in: app)
        audit(app, context: "Touchpad tab")

        tapTab("Apps", expecting: "appsTabContent", in: app)
        audit(app, context: "Apps tab")

        openSettings(in: app)
        audit(app, context: "Settings sheet")
        dismissSheet(named: "Settings", doneIdentifier: "settings.doneButton", in: app)
    }

    // MARK: - Reduce Transparency

    @MainActor
    func testReduceTransparencyFallbackKeepsControlsHittable() {
        let app = launchApp(arguments: ["-a11yReduceTransparency"], expectsProbe: true)
        let state = probeState(in: app)
        XCTAssertEqual(state["reduceTransparency"], "1", "Expected Reduce Transparency override active")

        assertControl("shell.tvPill", label: "Living Room OLED, Connected", in: app, hittable: true)
        assertControl("shell.settingsButton", label: "Settings", in: app, hittable: true)
        assertControl("shell.powerButton", label: "Power Off", in: app, hittable: true)

        for identifier in [
            "remote.colorMenu",
            "remote.numericKeypadButton",
            "remote.dpad.ok",
            "remote.brightnessSlider",
            "remote.volumeSlider",
            "remote.volume.mute",
            "remote.pictureModeMenu",
            "remote.button.back",
            "remote.button.home",
            "remote.button.input",
            "remote.button.menu",
            "remote.button.info",
            "remote.channel.down",
            "remote.channel.up",
            "remote.screenOffButton"
        ] {
            XCTAssertTrue(
                element(withIdentifier: identifier, in: app).isHittable,
                "Expected \(identifier) to be hittable with opaque Reduce Transparency fallback"
            )
        }
        assertHitTarget(element(withIdentifier: "remote.dpad.ok", in: app), name: "D-pad OK", hittable: true)

        tapTab("Touchpad", expecting: "touchpadTabContent", in: app)
        assertControl("touchpad.surface", label: "Touchpad surface", in: app, hittable: true)
        assertControl("touchpad.quick.back", label: "Back", in: app, hittable: true)
        assertControl("touchpad.quick.home", label: "Home", in: app, hittable: true)
        assertControl("touchpad.quick.mute", label: "Mute", in: app, hittable: true)

        tapTab("Apps", expecting: "appsTabContent", in: app)
        assertControl("apps.searchField", label: "Search apps and inputs", in: app, hittable: true)
        assertControl("apps.refreshButton", label: "Refresh Apps and Inputs", in: app, hittable: true)
        assertControl("apps.app.netflix", label: "Netflix, Active, app", in: app, hittable: true)

        openTVManager(in: app)
        assertControl(
            "tvManager.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        assertControl("tvManager.addButton", label: "Add TV", in: app, hittable: true)
        dismissSheet(named: "TV Manager", doneIdentifier: "tvManager.doneButton", in: app)

        openSettings(in: app)
        assertControl(
            "settings.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        assertControl("settings.appearancePicker", label: "Appearance", in: app, hittable: true)
        assertControl("settings.accent.neutral", label: "Neutral", in: app, hittable: true)
        dismissSheet(named: "Settings", doneIdentifier: "settings.doneButton", in: app)
    }

    // MARK: - Increased Contrast

    @MainActor
    func testIncreasedContrastPreventsClippingAndOverlap() {
        let app = launchApp(arguments: ["-a11yIncreasedContrast"], expectsProbe: true)
        let state = probeState(in: app)
        XCTAssertEqual(state["contrast"], "increased", "Expected Increased Contrast override active")

        let window = app.windows.firstMatch.frame
        let dpadOK = assertControl("remote.dpad.ok", label: "OK", in: app, hittable: true, within: window)
        let brightness = assertControl("remote.brightnessSlider", label: "Brightness", in: app, hittable: true, within: window)
        let volume = assertControl("remote.volumeSlider", label: "Volume", in: app, hittable: true, within: window)
        let mute = assertControl("remote.volume.mute", label: "Mute", in: app, hittable: true, within: window)
        let back = assertControl("remote.button.back", label: "Back", in: app, hittable: true, within: window)
        let home = assertControl("remote.button.home", label: "Home", in: app, hittable: true, within: window)
        let input = assertControl("remote.button.input", label: "Inputs", in: app, hittable: true, within: window)
        let menu = assertControl("remote.button.menu", label: "Menu", in: app, hittable: true, within: window)
        let info = assertControl("remote.button.info", label: "Info", in: app, hittable: true, within: window)
        let channelDown = assertControl("remote.channel.down", label: "Channel Down", in: app, hittable: true, within: window)
        let screenOff = assertControl("remote.screenOffButton", label: "Screen Off", in: app, hittable: true, within: window)
        let channelUp = assertControl("remote.channel.up", label: "Channel Up", in: app, hittable: true, within: window)
        let colorMenu = assertControl("remote.colorMenu", label: "Color Keys", in: app, hittable: true, within: window)
        let numericButton = assertControl("remote.numericKeypadButton", label: "Numeric Keypad", in: app, hittable: true, within: window)

        XCTAssertFalse(brightness.frame.intersects(dpadOK.frame), "Brightness slider should not overlap D-pad OK")
        XCTAssertFalse(volume.frame.intersects(dpadOK.frame), "Volume slider should not overlap D-pad OK")
        XCTAssertFalse(mute.frame.intersects(volume.frame), "Mute should not overlap the volume slider")
        XCTAssertFalse(back.frame.intersects(brightness.frame), "Back should not overlap the brightness slider")
        XCTAssertFalse(colorMenu.frame.intersects(volume.frame), "Color Keys should not overlap the volume slider")
        XCTAssertFalse(numericButton.frame.intersects(brightness.frame), "Numeric Keypad should not overlap the brightness slider")
        XCTAssertFalse(colorMenu.frame.intersects(dpadOK.frame), "Color Keys should not overlap the D-pad")
        XCTAssertFalse(numericButton.frame.intersects(dpadOK.frame), "Numeric Keypad should not overlap the D-pad")
        XCTAssertLessThan(brightness.frame.midX, volume.frame.midX, "Brightness should stay left of volume")
        XCTAssertLessThan(numericButton.frame.midX, colorMenu.frame.midX, "Numeric Keypad should sit left of Color Keys")
        XCTAssertGreaterThanOrEqual(mute.frame.minY, volume.frame.maxY - 1, "Mute should sit below volume")
        XCTAssertGreaterThanOrEqual(home.frame.minY, volume.frame.maxY - 1, "Home should sit below volume")
        XCTAssertTrue(home.frame.maxX <= mute.frame.minX + 1, "Home should sit immediately left of Mute")
        XCTAssertLessThan(abs(home.frame.midY - mute.frame.midY), 4, "Home and Mute should share a row")
        XCTAssertLessThan(abs(home.frame.midY - back.frame.midY), 4, "Home should be parallel to Back")
        XCTAssertTrue(input.frame.maxX <= menu.frame.minX + 1, "Inputs and Menu should not overlap")
        XCTAssertTrue(menu.frame.maxX <= info.frame.minX + 1, "Menu and Info should not overlap")
        XCTAssertTrue(channelDown.frame.maxX <= screenOff.frame.minX + 1, "Channel Down and Screen Off should not overlap")
        XCTAssertTrue(screenOff.frame.maxX <= channelUp.frame.minX + 1, "Screen Off and Channel Up should not overlap")

        // Core controls remain readable and contained at increased contrast.
        for identifier in [
            "shell.tvPill",
            "shell.settingsButton",
            "shell.powerButton",
            "remote.colorMenu",
            "remote.numericKeypadButton",
            "remote.pictureModeMenu"
        ] {
            assertControl(identifier, in: app, within: window)
        }

        tapTab("Touchpad", expecting: "touchpadTabContent", in: app)
        let surface = assertControl("touchpad.surface", label: "Touchpad surface", in: app, hittable: true, within: window)
        for (identifier, label) in [
            ("touchpad.quick.back", "Back"),
            ("touchpad.quick.home", "Home"),
            ("touchpad.quick.mute", "Mute")
        ] {
            let control = assertControl(identifier, label: label, in: app, hittable: true, within: window)
            XCTAssertFalse(control.frame.intersects(surface.frame), "\(identifier) should not overlap the touchpad")
        }

        tapTab("Apps", expecting: "appsTabContent", in: app)
        let search = assertControl("apps.searchField", label: "Search apps and inputs", in: app, hittable: true, within: window)
        let refresh = assertControl("apps.refreshButton", label: "Refresh Apps and Inputs", in: app, hittable: true, within: window)
        let netflix = assertControl(
            "apps.app.netflix",
            label: "Netflix, Active, app",
            in: app,
            hittable: true
        )
        XCTAssertFalse(search.frame.intersects(refresh.frame), "Search should not overlap Refresh")
        XCTAssertFalse(refresh.frame.intersects(netflix.frame), "Refresh should not overlap the app grid")
        // The app grid is scrollable; scroll the next row fully into view before
        // checking that it fits the window without clipping under Increased Contrast.
        app.swipeUp()
        assertControl(
            "apps.app.netflix",
            label: "Netflix, Active, app",
            in: app,
            hittable: true,
            within: window
        )

        openSettings(in: app)
        let done = assertControl(
            "settings.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            within: window,
            minimumHeight: systemToolbarMinimumHeight
        )
        let appearance = assertControl("settings.appearancePicker", label: "Appearance", in: app, within: window)
        let accent = assertControl("settings.accent.neutral", label: "Neutral", in: app, within: window)
        XCTAssertFalse(done.frame.intersects(appearance.frame), "Done should not overlap sheet content")
        XCTAssertFalse(appearance.frame.intersects(accent.frame), "Appearance picker should not overlap accents")
        dismissSheet(named: "Settings", doneIdentifier: "settings.doneButton", in: app)
    }

    // MARK: - Reduce Motion

    @MainActor
    func testReduceMotionKeepsTransitionsReliable() {
        let app = launchApp(arguments: ["-a11yReduceMotion"], expectsProbe: true)
        let state = probeState(in: app)
        XCTAssertEqual(state["reduceMotion"], "1", "Expected Reduce Motion override active")

        let dpadOK = element(withIdentifier: "remote.dpad.ok", in: app)
        XCTAssertTrue(dpadOK.exists, "Expected persistent D-pad under Reduce Motion")
        XCTAssertTrue(dpadOK.isHittable, "Expected D-pad OK to be hittable")

        tapElement("remote.colorMenu", in: app)
        let redKey = element(withIdentifier: "remote.color.red", in: app)
        XCTAssertTrue(redKey.waitForExistence(timeout: 2), "Expected color menu under Reduce Motion")
        XCTAssertTrue(redKey.isHittable, "Expected red color key to be hittable")
        tapElement("remote.color.red", in: app)
        XCTAssertTrue(
            redKey.waitForNonExistence(timeout: 2),
            "Expected color menu to dismiss under Reduce Motion"
        )

        tapElement("remote.numericKeypadButton", in: app)
        let digit5 = element(withIdentifier: "remote.digit.5", in: app)
        XCTAssertTrue(digit5.waitForExistence(timeout: 2), "Expected numeric keypad popover under Reduce Motion")
        XCTAssertTrue(digit5.isHittable, "Expected digit 5 to be hittable")
        tapElement("remote.numericKeypad.close", in: app)
        XCTAssertTrue(
            digit5.waitForNonExistence(timeout: 2),
            "Expected numeric keypad popover to dismiss under Reduce Motion"
        )
        XCTAssertTrue(dpadOK.exists, "Expected D-pad to remain under Reduce Motion")
        XCTAssertTrue(dpadOK.isHittable, "Expected D-pad OK to remain hittable")

        tapTab("Touchpad", expecting: "touchpadTabContent", in: app)
        XCTAssertTrue(
            element(withIdentifier: "touchpad.surface", in: app).isHittable,
            "Expected Touchpad tab to settle under Reduce Motion"
        )
        tapTab("Apps", expecting: "appsTabContent", in: app)
        XCTAssertTrue(
            element(withIdentifier: "apps.searchField", in: app).isHittable,
            "Expected Apps tab to settle under Reduce Motion"
        )
        tapTab("Remote", expecting: "remoteTabContent", in: app)

        openSettings(in: app)
        assertControl(
            "settings.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        dismissSheet(named: "Settings", doneIdentifier: "settings.doneButton", in: app)
        XCTAssertTrue(
            element(withIdentifier: "shell.settingsButton", in: app).isHittable,
            "Expected shell controls to be hittable after dismissing Settings"
        )

        openTVManager(in: app)
        assertControl(
            "tvManager.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        dismissSheet(named: "TV Manager", doneIdentifier: "tvManager.doneButton", in: app)
        XCTAssertTrue(
            element(withIdentifier: "shell.tvPill", in: app).isHittable,
            "Expected shell controls to be hittable after dismissing TV Manager"
        )
    }

    // MARK: - Dynamic Type AX5

    @MainActor
    func testDynamicTypeAX5KeepsCoreControlsVisibleAndSheetsReachable() {
        let app = launchApp(arguments: ["-a11yDynamicType", "ax5"], expectsProbe: true)
        let state = probeState(in: app)
        XCTAssertEqual(state["dynamicType"], "accessibility5", "Expected AX5 Dynamic Type override active")

        // Core Remote controls stay visible and hittable at AX5.
        for (identifier, label) in [
            ("remote.dpad.ok", "OK"),
            ("remote.brightnessSlider", "Brightness"),
            ("remote.volumeSlider", "Volume"),
            ("remote.volume.mute", "Mute"),
            ("remote.button.home", "Home"),
            ("remote.button.back", "Back"),
            ("remote.colorMenu", "Color Keys"),
            ("remote.numericKeypadButton", "Numeric Keypad"),
            ("remote.button.input", "Inputs"),
            ("remote.button.menu", "Menu"),
            ("remote.button.info", "Info"),
            ("remote.channel.down", "Channel Down"),
            ("remote.channel.up", "Channel Up"),
            ("remote.screenOffButton", "Screen Off")
        ] {
            assertControl(identifier, label: label, in: app, hittable: true)
        }

        // Touchpad and Apps remain usable at AX5.
        tapTab("Touchpad", expecting: "touchpadTabContent", in: app)
        let surface = assertControl("touchpad.surface", label: "Touchpad surface", in: app, hittable: true)
        XCTAssertGreaterThanOrEqual(surface.frame.height, 120, "Expected AX5 touchpad minimum height")
        assertControl("touchpad.quick.back", label: "Back", in: app, hittable: true)
        assertControl("touchpad.quick.home", label: "Home", in: app, hittable: true)
        assertControl("touchpad.quick.mute", label: "Mute", in: app, hittable: true)

        tapTab("Apps", expecting: "appsTabContent", in: app)
        assertControl("apps.searchField", label: "Search apps and inputs", in: app, hittable: true)
        assertControl("apps.refreshButton", label: "Refresh Apps and Inputs", in: app, hittable: true)

        // Settings switches segmented pickers to full-width option buttons at AX5
        // and keeps Done reachable after scrolling through the long form.
        openSettings(in: app)
        let done = assertControl(
            "settings.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        XCTAssertTrue(done.isHittable, "Expected Settings Done to stay reachable at AX5")
        assertControl("settings.appearance.dark", label: "Dark", in: app)
        assertControl("settings.accent.neutral", label: "Neutral", in: app)
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(
            element(withIdentifier: "settings.resetButton", in: app).exists,
            "Expected Settings content to remain scrollable at AX5"
        )
        XCTAssertTrue(done.isHittable, "Expected Done to remain pinned and reachable while scrolled at AX5")
        dismissSheet(named: "Settings", doneIdentifier: "settings.doneButton", in: app)

        // TV Manager stacks header actions vertically at AX5 and keeps Done reachable.
        openTVManager(in: app)
        assertControl(
            "tvManager.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        assertControl("tvManager.addButton", label: "Add TV", in: app, hittable: true)
        assertControl("tvManager.scanButton", label: "Scan Local Network", in: app, hittable: true)
        app.swipeUp()
        dismissSheet(named: "TV Manager", doneIdentifier: "tvManager.doneButton", in: app)
    }

    // MARK: - RTL

    @MainActor
    func testRightToLeftMirrorsChromeAndKeepsHardwareClustersLeftToRight() {
        let app = launchApp(arguments: ["-a11yLayoutDirection", "rtl"], expectsProbe: true)
        let state = probeState(in: app)
        XCTAssertEqual(state["layoutDirection"], "rtl", "Expected RTL layout override active")

        // Mirrored shell chrome: screen-relative order reverses while labels persist.
        let tvPill = assertControl("shell.tvPill", label: "Living Room OLED, Connected", in: app, hittable: true)
        let settingsButton = assertControl("shell.settingsButton", label: "Settings", in: app, hittable: true)
        let powerButton = assertControl("shell.powerButton", label: "Power Off", in: app, hittable: true)
        XCTAssertGreaterThan(tvPill.frame.midX, settingsButton.frame.midX, "Expected TV pill on the right in RTL")
        XCTAssertGreaterThan(settingsButton.frame.midX, powerButton.frame.midX, "Expected Settings right of Power in RTL")

        // Native tab bar mirrors with the chrome.
        let remoteTab = tabButton(named: "Remote", in: app)
        let touchpadTab = tabButton(named: "Touchpad", in: app)
        let appsTab = tabButton(named: "Apps", in: app)
        XCTAssertGreaterThan(remoteTab.frame.midX, touchpadTab.frame.midX, "Expected Remote tab right of Touchpad in RTL")
        XCTAssertGreaterThan(touchpadTab.frame.midX, appsTab.frame.midX, "Expected Touchpad tab right of Apps in RTL")

        // Hardware deck stays LTR: brightness left, volume right, D-pad spatial order preserved.
        let brightness = assertControl("remote.brightnessSlider", label: "Brightness", in: app, hittable: true)
        let volume = assertControl("remote.volumeSlider", label: "Volume", in: app, hittable: true)
        let dpadOK = assertControl("remote.dpad.ok", label: "OK", in: app, hittable: true)
        XCTAssertLessThan(brightness.frame.midX, dpadOK.frame.midX, "Expected Brightness left of D-pad in RTL")
        XCTAssertLessThan(dpadOK.frame.midX, volume.frame.midX, "Expected Volume right of D-pad in RTL")

        assertHardwareDirectionalOrder(in: app, context: "D-pad in RTL")

        // Remote controls stay LTR: Home sits left of Mute; Inputs -> Menu -> Info.
        let home = assertControl("remote.button.home", label: "Home", in: app)
        let mute = assertControl("remote.volume.mute", label: "Mute", in: app)
        let input = assertControl("remote.button.input", label: "Inputs", in: app)
        let menu = assertControl("remote.button.menu", label: "Menu", in: app)
        let info = assertControl("remote.button.info", label: "Info", in: app)
        XCTAssertLessThan(home.frame.midX, mute.frame.midX, "Expected Home left of Mute in RTL")
        XCTAssertLessThan(input.frame.midX, menu.frame.midX, "Expected Inputs left of Menu in RTL")
        XCTAssertLessThan(menu.frame.midX, info.frame.midX, "Expected Menu left of Info in RTL")

        // Channel row stays LTR (Channel Down -> Screen Off -> Channel Up).
        let channelDown = assertControl("remote.channel.down", label: "Channel Down", in: app)
        let screenOff = assertControl("remote.screenOffButton", label: "Screen Off", in: app)
        let channelUp = assertControl("remote.channel.up", label: "Channel Up", in: app)
        XCTAssertLessThan(channelDown.frame.midX, screenOff.frame.midX, "Expected Channel Down left of Screen Off in RTL")
        XCTAssertLessThan(screenOff.frame.midX, channelUp.frame.midX, "Expected Screen Off left of Channel Up in RTL")

        // Corner quick-buttons stay attached to their hardware slider sides in RTL.
        let colorMenu = assertControl("remote.colorMenu", label: "Color Keys", in: app, hittable: true)
        let numericButton = assertControl("remote.numericKeypadButton", label: "Numeric Keypad", in: app, hittable: true)
        XCTAssertLessThan(numericButton.frame.midX, dpadOK.frame.midX, "Expected Numeric Keypad near Brightness on the left in RTL")
        XCTAssertGreaterThan(colorMenu.frame.midX, dpadOK.frame.midX, "Expected Color Keys near Volume on the right in RTL")

        // Numeric hardware keypad popover stays LTR in RTL.
        tapElement("remote.numericKeypadButton", in: app)
        XCTAssertTrue(
            element(withIdentifier: "remote.digit.5", in: app).waitForExistence(timeout: 2),
            "Expected numeric keypad in RTL"
        )
        let digit1 = assertControl("remote.digit.1", label: "Digit 1", in: app)
        let digit3 = assertControl("remote.digit.3", label: "Digit 3", in: app)
        let digit7 = assertControl("remote.digit.7", label: "Digit 7", in: app)
        let digit9 = assertControl("remote.digit.9", label: "Digit 9", in: app)
        XCTAssertLessThan(digit1.frame.midX, digit3.frame.midX, "Expected digit 1 left of 3 in RTL")
        XCTAssertLessThan(digit7.frame.midX, digit9.frame.midX, "Expected digit 7 left of 9 in RTL")
        tapElement("remote.numericKeypad.close", in: app)
        XCTAssertTrue(
            element(withIdentifier: "remote.digit.5", in: app).waitForNonExistence(timeout: 2),
            "Expected numeric keypad popover to dismiss in RTL"
        )

        // Touchpad quick strip stays LTR while chrome mirrors.
        tapTab("Touchpad", expecting: "touchpadTabContent", in: app)
        let back = assertControl("touchpad.quick.back", label: "Back", in: app, hittable: true)
        let homeQuick = assertControl("touchpad.quick.home", label: "Home", in: app, hittable: true)
        let muteQuick = assertControl("touchpad.quick.mute", label: "Mute", in: app, hittable: true)
        XCTAssertLessThan(back.frame.midX, homeQuick.frame.midX, "Expected touchpad Back left of Home in RTL")
        XCTAssertLessThan(homeQuick.frame.midX, muteQuick.frame.midX, "Expected Home left of Mute in RTL")

        // Sheet navigation chrome mirrors: trailing Done moves to the left edge in RTL.
        let window = app.windows.firstMatch.frame
        openSettings(in: app)
        let settingsDone = assertControl(
            "settings.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        XCTAssertLessThan(settingsDone.frame.midX, window.midX, "Expected Settings Done on the left in RTL")
        dismissSheet(named: "Settings", doneIdentifier: "settings.doneButton", in: app)

        openTVManager(in: app)
        let tvManagerDone = assertControl(
            "tvManager.doneButton",
            label: "Done",
            in: app,
            hittable: true,
            minimumHeight: systemToolbarMinimumHeight
        )
        XCTAssertLessThan(tvManagerDone.frame.midX, window.midX, "Expected TV Manager Done on the left in RTL")
        dismissSheet(named: "TV Manager", doneIdentifier: "tvManager.doneButton", in: app)
    }

    // MARK: - Compact height

    @MainActor
    func testCompactHeightKeepsCoreControlsNonOverlappingAndHittable() {
        let app = launchApp(arguments: ["-a11yCompactHeight"], expectsProbe: true)
        let state = probeState(in: app)
        XCTAssertEqual(state["compactHeight"], "1", "Expected compact-height override active")

        let window = app.windows.firstMatch.frame
        let dpadOK = assertControl("remote.dpad.ok", label: "OK", in: app, hittable: true, within: window)
        let brightness = assertControl("remote.brightnessSlider", label: "Brightness", in: app, hittable: true, within: window)
        let volume = assertControl("remote.volumeSlider", label: "Volume", in: app, hittable: true, within: window)
        let mute = assertControl("remote.volume.mute", label: "Mute", in: app, hittable: true, within: window)
        let pictureMode = assertControl("remote.pictureModeMenu", label: "Picture Mode", in: app, hittable: true, within: window)
        let back = assertControl("remote.button.back", label: "Back", in: app, hittable: true, within: window)
        let home = assertControl("remote.button.home", label: "Home", in: app, hittable: true, within: window)
        let input = assertControl("remote.button.input", label: "Inputs", in: app, hittable: true, within: window)
        let menu = assertControl("remote.button.menu", label: "Menu", in: app, hittable: true, within: window)
        let info = assertControl("remote.button.info", label: "Info", in: app, hittable: true, within: window)
        let channelDown = assertControl("remote.channel.down", label: "Channel Down", in: app, hittable: true, within: window)
        let screenOff = assertControl("remote.screenOffButton", label: "Screen Off", in: app, hittable: true, within: window)
        let channelUp = assertControl("remote.channel.up", label: "Channel Up", in: app, hittable: true, within: window)
        let colorMenu = assertControl("remote.colorMenu", label: "Color Keys", in: app, hittable: true, within: window)
        let numericButton = assertControl("remote.numericKeypadButton", label: "Numeric Keypad", in: app, hittable: true, within: window)

        XCTAssertFalse(brightness.frame.intersects(dpadOK.frame), "Brightness should not overlap D-pad OK in compact height")
        XCTAssertFalse(volume.frame.intersects(dpadOK.frame), "Volume should not overlap D-pad OK in compact height")
        XCTAssertFalse(mute.frame.intersects(volume.frame), "Mute should not overlap Volume in compact height")
        XCTAssertFalse(colorMenu.frame.intersects(volume.frame), "Color Keys should not overlap Volume in compact height")
        XCTAssertFalse(numericButton.frame.intersects(brightness.frame), "Numeric Keypad should not overlap Brightness in compact height")
        XCTAssertFalse(colorMenu.frame.intersects(dpadOK.frame), "Color Keys should not overlap D-pad in compact height")
        XCTAssertFalse(numericButton.frame.intersects(dpadOK.frame), "Numeric Keypad should not overlap D-pad in compact height")
        XCTAssertGreaterThan(colorMenu.frame.midX, dpadOK.frame.midX, "Expected Color Keys on the right in compact height")
        XCTAssertLessThan(numericButton.frame.midX, dpadOK.frame.midX, "Expected Numeric Keypad on the left in compact height")
        XCTAssertTrue(home.frame.maxX <= mute.frame.minX + 1, "Home should sit immediately left of Mute in compact height")
        XCTAssertLessThan(abs(home.frame.midY - mute.frame.midY), 4, "Home and Mute should share a row in compact height")
        XCTAssertLessThan(abs(home.frame.midY - back.frame.midY), 4, "Home should be parallel to Back in compact height")
        XCTAssertTrue(input.frame.maxX <= menu.frame.minX + 1, "Inputs and Menu overlap in compact height")
        XCTAssertTrue(menu.frame.maxX <= info.frame.minX + 1, "Menu and Info overlap in compact height")
        XCTAssertTrue(channelDown.frame.maxX <= screenOff.frame.minX + 1, "Channel Down and Screen Off overlap in compact height")
        XCTAssertTrue(screenOff.frame.maxX <= channelUp.frame.minX + 1, "Screen Off and Channel Up overlap in compact height")

        XCTAssertGreaterThanOrEqual(pictureMode.frame.width, minimumHitTarget - hitTargetTolerance)
        XCTAssertGreaterThanOrEqual(pictureMode.frame.height, minimumHitTarget - hitTargetTolerance)
        XCTAssertGreaterThanOrEqual(back.frame.width, minimumHitTarget - hitTargetTolerance)
        XCTAssertGreaterThanOrEqual(back.frame.height, minimumHitTarget - hitTargetTolerance)

        tapTab("Touchpad", expecting: "touchpadTabContent", in: app)
        let surface = assertControl("touchpad.surface", label: "Touchpad surface", in: app, hittable: true, within: window)
        XCTAssertGreaterThanOrEqual(surface.frame.height, 160, "Expected compact touchpad height >= 160")
        for identifier in ["touchpad.quick.back", "touchpad.quick.home", "touchpad.quick.mute"] {
            let control = element(withIdentifier: identifier, in: app)
            XCTAssertTrue(control.isHittable, "Expected \(identifier) hittable in compact height")
            assertHitTarget(control, name: identifier, hittable: true)
            XCTAssertFalse(control.frame.intersects(surface.frame), "\(identifier) should not overlap touchpad in compact height")
        }

        tapTab("Apps", expecting: "appsTabContent", in: app)
        assertControl("apps.searchField", label: "Search apps and inputs", in: app, hittable: true, within: window)
        assertControl("apps.refreshButton", label: "Refresh Apps and Inputs", in: app, hittable: true, within: window)
        assertControl(
            "apps.app.netflix",
            label: "Netflix, Active, app",
            in: app,
            hittable: true,
            within: window
        )
    }

    // MARK: - Dynamic Island / layout bounds

    @MainActor
    func testDynamicIslandBoundsAndHeaderTabHitTargets() {
        let app = launchApp(arguments: ["-a11yProbe"], expectsProbe: true)
        let state = probeState(in: app)
        let window = app.windows.firstMatch.frame

        let screenComponents = (state["screen"] ?? "").split(separator: "x")
        XCTAssertEqual(screenComponents.count, 2, "Expected probe to report screen dimensions")
        if screenComponents.count == 2,
           let width = Double(screenComponents[0]),
           let height = Double(screenComponents[1]) {
            XCTAssertEqual(CGFloat(width), window.width, accuracy: 1.5, "Expected probe screen width to match window")
            XCTAssertEqual(CGFloat(height), window.height, accuracy: 1.5, "Expected probe screen height to match window")
        }
        let safeTop = CGFloat(Int(state["safeTop"] ?? "0") ?? 0)

        let tvPill = assertControl("shell.tvPill", in: app, hittable: true, within: window)
        let settingsButton = assertControl("shell.settingsButton", label: "Settings", in: app, hittable: true, within: window)
        let powerButton = assertControl("shell.powerButton", label: "Power Off", in: app, hittable: true, within: window)

        XCTAssertGreaterThanOrEqual(tvPill.frame.minY, safeTop - 1, "Header should stay below the top safe-area/Dynamic Island cutout")
        XCTAssertGreaterThanOrEqual(settingsButton.frame.minY, safeTop - 1, "Settings should stay below the top cutout")
        XCTAssertGreaterThanOrEqual(powerButton.frame.minY, safeTop - 1, "Power should stay below the top cutout")
        XCTAssertTrue(tvPill.frame.maxX <= settingsButton.frame.minX + 1, "TV pill should not overlap Settings in header")
        XCTAssertTrue(settingsButton.frame.maxX <= powerButton.frame.minX + 1, "Settings should not overlap Power in header")

        // Even when the header hides its visual status subtitle on a Dynamic
        // Island-width device, VoiceOver still announces TV name and status.
        XCTAssertTrue(
            tvPill.label.contains("Living Room OLED") && tvPill.label.contains("Connected"),
            "Expected TV pill to announce name and connection status, got '\(tvPill.label)'"
        )
        if state["dynamicIslandLimited"] == "1" {
            XCTAssertGreaterThan(tvPill.frame.width, minimumHitTarget, "Expected compact TV pill to remain usable on Dynamic Island devices")
        }

        for title in ["Remote", "Touchpad", "Apps"] {
            let tab = tabButton(named: title, in: app)
            XCTAssertTrue(tab.exists, "Expected \(title) tab")
            assertHitTarget(tab, name: "\(title) tab", hittable: true)
            XCTAssertTrue(
                window.insetBy(dx: -1, dy: -1).contains(tab.frame),
                "Expected \(title) tab frame \(tab.frame) within screen bounds \(window)"
            )
        }

        // Core Remote controls remain inside the screen and hittable.
        for identifier in [
            "remote.dpad.ok",
            "remote.brightnessSlider",
            "remote.volumeSlider",
            "remote.volume.mute",
            "remote.colorMenu",
            "remote.numericKeypadButton",
            "remote.button.home",
            "remote.button.back",
            "remote.channel.down",
            "remote.channel.up"
        ] {
            assertControl(identifier, in: app, hittable: true, within: window)
        }
    }

    // MARK: - Launch & state helpers

    @MainActor
    private func launchApp(
        scenario: String = "connected",
        arguments: [String] = [],
        expectsProbe: Bool = false,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetAppState", "-mockScenario", scenario] + arguments
        app.launch()
        XCTAssertTrue(
            element(withIdentifier: "remoteTabContent", in: app).waitForExistence(timeout: 10),
            "Expected the Remote tab content in the \(scenario) mock",
            file: file,
            line: line
        )
        if expectsProbe {
            XCTAssertTrue(
                element(withIdentifier: "debug.a11yState", in: app).waitForExistence(timeout: 5),
                "Expected the DEBUG accessibility state probe",
                file: file,
                line: line
            )
        }
        return app
    }

    @MainActor
    private func probeState(in app: XCUIApplication) -> [String: String] {
        let probe = element(withIdentifier: "debug.a11yState", in: app)
        XCTAssertTrue(probe.exists, "Expected DEBUG accessibility state probe")
        var state: [String: String] = [:]
        for pair in probe.label.split(separator: ";") {
            let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                state[parts[0]] = parts[1]
            }
        }
        XCTAssertFalse(state.isEmpty, "Expected probe state label to parse, got '\(probe.label)'")
        return state
    }

    // MARK: - Element helpers

    @MainActor
    private func element(withIdentifier identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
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
    private func tapTab(
        _ title: String,
        expecting contentIdentifier: String,
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let tab = tabButton(named: title, in: app)
        XCTAssertTrue(tab.exists, "Expected \(title) tab", file: file, line: line)
        XCTAssertTrue(tab.isHittable, "Expected \(title) tab to be hittable", file: file, line: line)
        tab.tap()
        let content = element(withIdentifier: contentIdentifier, in: app)
        if !content.waitForExistence(timeout: 3) {
            XCTFail("Expected \(contentIdentifier) after tapping \(title)", file: file, line: line)
        }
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
    @discardableResult
    private func assertControl(
        _ identifier: String,
        label expectedLabel: String? = nil,
        in app: XCUIApplication,
        hittable: Bool = false,
        within bounds: CGRect? = nil,
        minimumWidth: CGFloat? = nil,
        minimumHeight: CGFloat? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIElement {
        let control = element(withIdentifier: identifier, in: app)
        XCTAssertTrue(control.exists, "Expected \(identifier) to exist", file: file, line: line)
        if let expectedLabel {
            XCTAssertEqual(control.label, expectedLabel, "Unexpected accessibility label for \(identifier)", file: file, line: line)
        } else {
            XCTAssertFalse(
                control.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "Expected \(identifier) to have a non-empty accessibility label",
                file: file,
                line: line
            )
        }
        assertHitTarget(
            control,
            name: identifier,
            hittable: hittable,
            minimumWidth: minimumWidth,
            minimumHeight: minimumHeight,
            file: file,
            line: line
        )
        if let bounds {
            XCTAssertTrue(
                bounds.insetBy(dx: -1, dy: -1).contains(control.frame),
                "Expected \(identifier) frame \(control.frame) within bounds \(bounds)",
                file: file,
                line: line
            )
        }
        return control
    }

    @MainActor
    private func assertHitTarget(
        _ control: XCUIElement,
        name: String,
        hittable: Bool = false,
        minimumWidth: CGFloat? = nil,
        minimumHeight: CGFloat? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let frame = control.frame
        let requiredWidth = minimumWidth ?? minimumHitTarget
        let requiredHeight = minimumHeight ?? minimumHitTarget
        XCTAssertGreaterThanOrEqual(
            frame.width,
            requiredWidth - hitTargetTolerance,
            "Expected \(name) width >= \(requiredWidth)pt, got \(frame.width)",
            file: file,
            line: line
        )
        XCTAssertGreaterThanOrEqual(
            frame.height,
            requiredHeight - hitTargetTolerance,
            "Expected \(name) height >= \(requiredHeight)pt, got \(frame.height)",
            file: file,
            line: line
        )
        if hittable {
            XCTAssertTrue(control.isHittable, "Expected \(name) to be hittable", file: file, line: line)
        }
    }

    @MainActor
    private func assertHardwareDirectionalOrder(
        in app: XCUIApplication,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let up = assertControl("remote.dpad.up", label: "Up", in: app, file: file, line: line)
        let down = assertControl("remote.dpad.down", label: "Down", in: app, file: file, line: line)
        let left = assertControl("remote.dpad.left", label: "Left", in: app, file: file, line: line)
        let right = assertControl("remote.dpad.right", label: "Right", in: app, file: file, line: line)
        let ok = assertControl("remote.dpad.ok", label: "OK", in: app, file: file, line: line)

        XCTAssertLessThan(up.frame.midY, down.frame.midY, "\(context): Up should be above Down", file: file, line: line)
        XCTAssertLessThan(left.frame.midX, right.frame.midX, "\(context): Left should be left of Right", file: file, line: line)
        XCTAssertLessThan(up.frame.midY, ok.frame.midY, "\(context): Up should be above OK", file: file, line: line)
    }

    @MainActor
    private func openSettings(
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let settingsButton = element(withIdentifier: "shell.settingsButton", in: app)
        XCTAssertTrue(settingsButton.exists, "Expected Settings button", file: file, line: line)
        settingsButton.tap()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: 3),
            "Expected the Settings sheet to appear",
            file: file,
            line: line
        )
    }

    @MainActor
    private func openTVManager(
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let tvPill = element(withIdentifier: "shell.tvPill", in: app)
        XCTAssertTrue(tvPill.exists, "Expected TV pill", file: file, line: line)
        tvPill.tap()
        let manageTVs = element(withIdentifier: "shell.tvPill.manageTVs", in: app)
        XCTAssertTrue(
            manageTVs.waitForExistence(timeout: 3),
            "Expected the TV quick-switch menu to expose Manage TVs",
            file: file,
            line: line
        )
        manageTVs.tap()
        XCTAssertTrue(
            app.navigationBars["TV Manager"].waitForExistence(timeout: 3),
            "Expected the TV Manager sheet to appear",
            file: file,
            line: line
        )
    }

    @MainActor
    private func dismissSheet(
        named title: String,
        doneIdentifier: String,
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let navBar = app.navigationBars[title]
        let done = element(withIdentifier: doneIdentifier, in: app)
        XCTAssertTrue(done.exists, "Expected \(doneIdentifier) to dismiss \(title)", file: file, line: line)
        done.tap()
        XCTAssertTrue(
            navBar.waitForNonExistence(timeout: 3),
            "Expected \(title) sheet to dismiss",
            file: file,
            line: line
        )
    }

    // MARK: - Audit helper

    @MainActor
    private func audit(
        _ app: XCUIApplication,
        context: String,
        auditTypes: XCUIAccessibilityAuditType = [.sufficientElementDescription, .hitRegion],
        allowedIssuePatterns: [String] = [],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var unhandled: [String] = []
        do {
            try app.performAccessibilityAudit(for: auditTypes) { issue in
                let elementLabel = issue.element?.label ?? "<none>"
                let summary = "\(issue.compactDescription) — \(issue.detailedDescription) [id=\(issue.element?.identifier ?? "<none>"), label=\(elementLabel)]"
                if allowedIssuePatterns.contains(where: {
                    issue.compactDescription.localizedCaseInsensitiveContains($0)
                        || issue.detailedDescription.localizedCaseInsensitiveContains($0)
                }) {
                    return true
                }
                unhandled.append(summary)
                return true
            }
            XCTAssertTrue(
                unhandled.isEmpty,
                "Unhandled accessibility audit issues in \(context):\n" + unhandled.joined(separator: "\n"),
                file: file,
                line: line
            )
        } catch {
            XCTFail("Accessibility audit failed in \(context): \(error)", file: file, line: line)
        }
    }
}
