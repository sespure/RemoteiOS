// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import SwiftUI
import WebOSClient

/// Remote screen: pinned app tiles, real-remote circular clickpad flanked
/// by vertical Brightness and Volume sliders, Mute button with parallel Home
/// button, mode selector,
/// full-width navigation/color rows, cross-layout Media cluster with Play/Pause
/// toggle + Menu/Stop, proportional numeric keypad, channel row with Screen Off
/// between Up and Down, and actionable non-connected lifecycle states.
struct RemoteTabView: View {
    let onOpenTVManager: () -> Void

    @Environment(WebOSStore.self) private var store
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight

    @State private var mode: RemoteMode = .dpad
    @State private var localVolume: Double = 0
    @State private var isAdjustingVolume = false
    @State private var volumeReleaseTick = 0
    @State private var localBrightness: Double = 50
    @State private var brightnessReleaseTick = 0
    @State private var isShowingPinnedAppsPicker = false

    // MARK: - Derived state

    private var isConnected: Bool {
        if case .connected = store.connectionState {
            return true
        }
        return false
    }

    private var hasProfile: Bool {
        store.activeProfile != nil
    }

    private var hasWakeMAC: Bool {
        guard let mac = store.activeProfile?.macAddress else { return false }
        return !mac.isEmpty
    }

    private var activeError: WebOSError? {
        if case .failed(let error) = store.connectionState {
            return store.lastError ?? error
        }
        return store.lastError
    }

    private var volumeLevel: Int {
        clampedPercent(Int(localVolume.rounded()))
    }

    private var brightnessLevel: Int {
        clampedPercent(Int(localBrightness.rounded()))
    }

    private var isMuted: Bool {
        store.effectiveIsMuted
    }

    private var isPlaying: Bool {
        store.isPlaying
    }

    private var dpadDiameter: CGFloat {
        isCompactHeight ? 216 : 252
    }

    private var sliderWidth: CGFloat {
        isCompactHeight ? 48 : 54
    }

    /// Distance to mirror the attached slider button rows inward when the
    /// columns swap sides (M5.53), keeping Back right of Picture Mode and Home
    /// left of Mute without pushing either off the screen edge.
    private var swappedAttachedRowOffset: CGFloat {
        (RemoteiOSLayout.minimumHitTarget + RemoteiOSSpacing.xs)
            - (sliderWidth - RemoteiOSLayout.minimumHitTarget) / 2
    }

    private var sliderHeight: CGFloat {
        dpadDiameter
    }

    private var hardwareButtonHeight: CGFloat {
        isCompactHeight ? 46 : 52
    }

    private var channelButtonWidth: CGFloat {
        isCompactHeight ? 60 : 72
    }

    private var deckButtonHeight: CGFloat {
        isCompactHeight ? 44 : 48
    }

    private func clampedPercent(_ value: Int) -> Int {
        min(max(value, 0), 100)
    }

    // MARK: - Body

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(alignment: .leading, spacing: isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md) {
            if hasProfile {
                stateSection(theme: theme)

                RemoteModeSelector(
                    selection: $mode,
                    theme: theme,
                    isEnabled: isConnected
                )

                // Stretch the main deck (D-Pad / Media / 123 & flanking sliders) vertically
                // so the Remote screen stays fixed with no empty space below (M5.26, M5.30, M5.33).
                GeometryReader { deckProxy in
                    let availableHeight = max(160, deckProxy.size.height)
                    controlDeck(
                        theme: theme,
                        deckWidth: deckProxy.size.width,
                        deckHeight: availableHeight
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)
                .remoteAnimation(RemoteMotion.standard, value: mode)

                secondaryRow(theme: theme)
                    .remoteAnimation(RemoteMotion.standard, value: mode)

                channelCluster(theme: theme)
            } else {
                emptySection(theme: theme)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
        .padding(.top, RemoteiOSSpacing.xs)
        .padding(.bottom, isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md)
        .background {
            RemoteiOSBackdrop()
                .ignoresSafeArea()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("remoteTabContent")
        .tabBarMinimizeBehavior(.never)
        .sheet(isPresented: $isShowingPinnedAppsPicker) {
            PinnedAppsPickerSheet()
        }
        .remoteSensoryFeedback(.selection, trigger: mode)
        .remoteSensoryFeedback(.success, trigger: isConnected)
        .remoteSensoryFeedback(
            .error,
            trigger: activeError,
            condition: { _, newValue in newValue != nil }
        )
        .onAppear {
            localVolume = Double(store.tvState.volume?.level ?? 0)
        }
        .onChange(of: store.tvState.volume?.level) { _, newValue in
            guard !isAdjustingVolume else { return }
            localVolume = Double(newValue ?? 0)
        }
    }

    // MARK: - State section

    @ViewBuilder
    private func stateSection(theme: RemoteiOSTheme) -> some View {
        if let profile = store.activeProfile {
            switch store.connectionState {
            case .disconnected:
                disconnectedSection(profile: profile, theme: theme)
            case .connecting:
                connectingSection(profile: profile, theme: theme)
            case .pairingPromptWaiting:
                pairingSection(profile: profile, theme: theme)
            case .connected:
                connectedSection(theme: theme)
            case .reconnecting(let attempt, let nextDelaySeconds):
                reconnectingSection(
                    attempt: attempt,
                    nextDelaySeconds: nextDelaySeconds,
                    theme: theme
                )
            case .failed(let error):
                failedSection(profile: profile, error: store.lastError ?? error, theme: theme)
            }
        }
    }

    private func emptySection(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            RemoteEmptyStateCard(theme: theme)
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteActionButton(
                    title: "Add TV",
                    systemImage: "plus",
                    identifier: "remote.addTVButton",
                    hint: "Opens TV Manager",
                    glass: .glassPrimary,
                    theme: theme,
                    action: onOpenTVManager
                )
            }
        }
    }

    private func connectedSection(theme: RemoteiOSTheme) -> some View {
        RemotePinnedAppsGrid(
            theme: theme,
            isConnected: isConnected,
            onEditPinnedApps: { isShowingPinnedAppsPicker = true }
        )
    }

    private func disconnectedSection(profile: TVProfile, theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            RemoteTVSummaryCard(
                profile: profile,
                status: .disconnected,
                theme: theme,
                badge: hasWakeMAC ? String(localized: "Standby") : nil,
                badgeTint: hasWakeMAC ? theme.colors.standby : nil,
                note: hasWakeMAC
                    ? "The TV appears to be off or in standby. Wake it with Wake-on-LAN."
                    : "Connect to the TV to use the remote controls."
            )
            if let error = store.lastError {
                ShellErrorCard(error: error)
                    .accessibilityIdentifier("remote.errorCard")
            }
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    RemoteActionButton(
                        title: "Connect",
                        systemImage: "wifi",
                        identifier: "remote.connectButton",
                        hint: "Connects to the active TV",
                        glass: .glassPrimary,
                        theme: theme,
                        action: connect
                    )
                    RemoteAdaptiveActionRow {
                        if hasWakeMAC {
                            wakeButton(theme: theme)
                        }
                        RemoteActionButton(
                            title: "Switch TV",
                            systemImage: "arrow.left.arrow.right",
                            identifier: "remote.switchTVButton",
                            hint: "Opens TV Manager to choose another TV",
                            glass: .glassControl,
                            theme: theme,
                            action: onOpenTVManager
                        )
                    }
                }
            }
        }
    }

    private func connectingSection(profile: TVProfile, theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            RemoteTVSummaryCard(
                profile: profile,
                status: .connecting,
                theme: theme,
                badge: hasWakeMAC ? String(localized: "Standby") : nil,
                badgeTint: hasWakeMAC ? theme.colors.standby : nil,
                note: "Connecting to the TV. Controls unlock once the session is ready."
            )
            if let error = store.lastError {
                ShellErrorCard(error: error)
                    .accessibilityIdentifier("remote.errorCard")
            }
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    RemoteAdaptiveActionRow {
                        RemoteActionButton(
                            title: "Cancel",
                            systemImage: "xmark",
                            identifier: "remote.cancelButton",
                            hint: "Cancels connecting to the TV",
                            glass: .glassControl,
                            theme: theme,
                            action: cancelConnection
                        )
                        RemoteActionButton(
                            title: "Switch TV",
                            systemImage: "arrow.left.arrow.right",
                            identifier: "remote.switchTVButton",
                            hint: "Opens TV Manager to choose another TV",
                            glass: .glassControl,
                            theme: theme,
                            action: onOpenTVManager
                        )
                    }
                    if hasWakeMAC {
                        wakeButton(theme: theme)
                    }
                }
            }
        }
    }

    private func pairingSection(profile: TVProfile, theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            RemotePairingCard(
                profileName: profile.name,
                deadline: store.pairingDeadline,
                theme: theme
            )
            if let error = store.lastError {
                ShellErrorCard(error: error)
                    .accessibilityIdentifier("remote.errorCard")
            }
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteAdaptiveActionRow {
                    RemoteActionButton(
                        title: "Cancel",
                        systemImage: "xmark",
                        identifier: "remote.cancelButton",
                        hint: "Cancels pairing",
                        glass: .glassControl,
                        theme: theme,
                        action: cancelConnection
                    )
                    RemoteActionButton(
                        title: "Retry",
                        systemImage: "arrow.clockwise",
                        identifier: "remote.retryButton",
                        hint: "Starts pairing again",
                        glass: .glassPrimary,
                        theme: theme,
                        action: retryPairing
                    )
                }
            }
        }
    }

    private func reconnectingSection(
        attempt: Int,
        nextDelaySeconds: Double,
        theme: RemoteiOSTheme
    ) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            RemoteReconnectingCard(
                attempt: attempt,
                nextDelaySeconds: nextDelaySeconds,
                theme: theme
            )
            if let error = store.lastError {
                ShellErrorCard(error: error)
                    .accessibilityIdentifier("remote.errorCard")
            }
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteAdaptiveActionRow {
                    RemoteActionButton(
                        title: "Retry Now",
                        systemImage: "arrow.clockwise",
                        identifier: "remote.retryButton",
                        hint: "Reconnects to the TV immediately",
                        glass: .glassPrimary,
                        theme: theme,
                        action: retryReconnecting
                    )
                    RemoteActionButton(
                        title: "Cancel",
                        systemImage: "xmark",
                        identifier: "remote.cancelButton",
                        hint: "Cancels reconnecting",
                        glass: .glassControl,
                        theme: theme,
                        action: cancelConnection
                    )
                }
            }
        }
    }

    private func failedSection(
        profile: TVProfile,
        error: WebOSError,
        theme: RemoteiOSTheme
    ) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            RemoteTVSummaryCard(
                profile: profile,
                status: .failed,
                theme: theme,
                badge: hasWakeMAC ? String(localized: "Standby") : nil,
                badgeTint: hasWakeMAC ? theme.colors.standby : nil,
                note: hasWakeMAC
                    ? "The TV appears to be off or in standby. Wake it with Wake-on-LAN."
                    : "Controls are unavailable until the TV reconnects."
            )
            ShellErrorCard(error: error)
                .accessibilityIdentifier("remote.errorCard")
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    RemoteActionButton(
                        title: "Retry",
                        systemImage: "arrow.clockwise",
                        identifier: "remote.retryButton",
                        hint: "Tries connecting to the active TV again",
                        glass: .glassPrimary,
                        theme: theme,
                        action: connect
                    )
                    RemoteAdaptiveActionRow {
                        RemoteActionButton(
                            title: "Diagnostics",
                            systemImage: "stethoscope",
                            identifier: "remote.diagnosticsButton",
                            hint: "Opens TV Manager diagnostics",
                            glass: .glassControl,
                            theme: theme,
                            action: onOpenTVManager
                        )
                        RemoteActionButton(
                            title: "Edit TV",
                            systemImage: "pencil",
                            identifier: "remote.editTVButton",
                            hint: "Opens TV Manager to edit the TV",
                            glass: .glassControl,
                            theme: theme,
                            action: onOpenTVManager
                        )
                    }
                    if hasWakeMAC {
                        wakeButton(theme: theme)
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func wakeButton(theme: RemoteiOSTheme) -> some View {
        RemoteActionButton(
            title: "Wake TV",
            systemImage: "dot.radiowaves.left.and.right",
            identifier: "remote.wakeButton",
            hint: "Sends a Wake-on-LAN magic packet to the active TV",
            glass: .glassTintedStandby,
            theme: theme,
            isLoading: store.isWakingTV,
            isEnabled: !store.isWakingTV,
            action: wake
        )
    }

    private func screenOffButton(theme: RemoteiOSTheme) -> some View {
        let isScreenOff = store.tvState.powerState == .screenOff
        return RemoteActionButton(
            title: isScreenOff ? "Screen On" : "Screen Off",
            systemImage: isScreenOff ? "sun.max.fill" : "moon.fill",
            identifier: "remote.screenOffButton",
            hint: isScreenOff ? "Turns the TV screen on" : "Turns the TV screen off",
            glass: isScreenOff ? .glassPrimary : .glassControl,
            theme: theme,
            isEnabled: isConnected,
            action: toggleScreen
        )
    }

    private func connect() {
        Task {
            _ = await store.connect()
        }
    }

    private func wake() {
        Task {
            _ = await store.wakeTV()
        }
    }

    private func cancelConnection() {
        Task {
            await store.cancelConnection()
        }
    }

    private func retryPairing() {
        Task {
            await store.cancelConnection()
            _ = await store.reconnect()
        }
    }

    private func retryReconnecting() {
        Task {
            _ = await store.reconnect()
        }
    }

    private func toggleScreen() {
        let command: RemoteCommand = store.tvState.powerState == .screenOff ? .screenOn : .screenOff
        Task {
            _ = await store.sendCommand(command)
        }
    }

    private func toggleMute() {
        let webOSStore = store
        Task {
            _ = await webOSStore.toggleMute()
        }
    }

    private func togglePlayPause() {
        let webOSStore = store
        Task {
            _ = await webOSStore.togglePlayPause()
        }
    }

    // MARK: - 3-column main control deck

    private func controlDeck(theme: RemoteiOSTheme, deckWidth: CGFloat, deckHeight: CGFloat) -> some View {
        let horizontalGap: CGFloat = isCompactHeight ? RemoteiOSSpacing.xs : RemoteiOSSpacing.sm
        let maxCenterWidth = max(160, deckWidth - (sliderWidth * 2) - (horizontalGap * 2))
        // Reserve exact space for the slider value readout + spacing + corner
        // button so neither column overflows the deck vertically (M5.49).
        let sliderColumnChromeHeight = 18
            + RemoteiOSSpacing.xs
            + RemoteiOSSpacing.sm
            + RemoteiOSLayout.minimumHitTarget
        let stretchedSliderHeight = max(140, deckHeight - sliderColumnChromeHeight)
        let centerSize = min(
            max(160, deckHeight - 8),
            maxCenterWidth,
            isCompactHeight ? 240 : 264
        )
        let keypadHeight = max(160, deckHeight - 8)

        let swapsSides = appSettings.swapVolumeAndBrightnessSides
        return HStack(alignment: .center, spacing: horizontalGap) {
            if swapsSides {
                volumeColumn(
                    theme: theme,
                    sliderHeight: stretchedSliderHeight,
                    isLeading: true
                )
                .frame(width: sliderWidth)

                centerModeContent(
                    theme: theme,
                    centerSize: centerSize,
                    keypadHeight: keypadHeight
                )
                .frame(maxWidth: .infinity)

                brightnessColumn(
                    theme: theme,
                    sliderHeight: stretchedSliderHeight,
                    isTrailing: true
                )
                .frame(width: sliderWidth)
            } else {
                brightnessColumn(
                    theme: theme,
                    sliderHeight: stretchedSliderHeight,
                    isTrailing: false
                )
                .frame(width: sliderWidth)

                centerModeContent(
                    theme: theme,
                    centerSize: centerSize,
                    keypadHeight: keypadHeight
                )
                .frame(maxWidth: .infinity)

                volumeColumn(
                    theme: theme,
                    sliderHeight: stretchedSliderHeight,
                    isLeading: false
                )
                .frame(width: sliderWidth)
            }
        }
        .frame(width: deckWidth, height: deckHeight, alignment: .center)
        .hardwareClusterLayout()
    }

    private func brightnessColumn(
        theme: RemoteiOSTheme,
        sliderHeight: CGFloat,
        isTrailing: Bool
    ) -> some View {
        VStack(spacing: RemoteiOSSpacing.sm) {
            RemoteVerticalSlider(
                title: "Brightness",
                systemImage: "sun.max.fill",
                value: $localBrightness,
                identifier: "remote.brightnessSlider",
                accessibilityHint: "Adjusts TV picture brightness in steps of 5 percent",
                theme: theme,
                isEnabled: isConnected,
                width: sliderWidth,
                height: sliderHeight,
                onEditingChanged: handleBrightnessEditing,
                onAdjust: { delta in adjustBrightness(by: delta) }
            )
            ZStack(alignment: .trailing) {
                pictureModeButton(theme: theme)
                if mode == .dpad {
                    // M5.49: Back sits in the lower-left corner, immediately to
                    // the right of Picture Mode under the Brightness slider. The
                    // offset keeps the column's layout width unchanged so the
                    // D-Pad geometry and other modes stay stable.
                    backCornerButton(theme: theme)
                        .offset(
                            x: RemoteiOSLayout.minimumHitTarget + RemoteiOSSpacing.xs
                        )
                        .transition(.opacity)
                }
            }
            // M5.53: when Brightness moves to the right edge, mirror the
            // Picture Mode + Back row inward to stay on screen.
            .offset(x: isTrailing ? -swappedAttachedRowOffset : 0)
        }
        .remoteSensoryFeedback(.release, trigger: brightnessReleaseTick)
    }

    private func backCornerButton(theme: RemoteiOSTheme) -> some View {
        RemoteCommandButton(
            command: .back,
            identifier: "remote.button.back",
            accessibilityLabel: "Back",
            accessibilityHint: "Goes back on the TV",
            theme: theme,
            glass: .glassControl,
            shape: Circle(),
            systemImage: "arrow.uturn.backward",
            iconFont: RemoteiOSTypography.headline,
            width: RemoteiOSLayout.minimumHitTarget,
            height: RemoteiOSLayout.minimumHitTarget,
            isEnabled: isConnected
        )
    }

    /// M5.51: Home sits immediately left of Mute on the Volume slider's bottom
    /// row, horizontally parallel to Back on the Brightness slider's row.
    private func homeButton(theme: RemoteiOSTheme) -> some View {
        RemoteCommandButton(
            command: .home,
            identifier: "remote.button.home",
            accessibilityLabel: "Home",
            accessibilityHint: "Opens the TV home screen",
            theme: theme,
            glass: .glassControl,
            shape: Circle(),
            systemImage: "house",
            iconFont: Font.system(size: isCompactHeight ? 22 : 24, weight: .semibold),
            width: RemoteiOSLayout.minimumHitTarget,
            height: RemoteiOSLayout.minimumHitTarget,
            isEnabled: isConnected
        )
    }

    private func pictureModeButton(theme: RemoteiOSTheme) -> some View {
        let activeMode = store.tvState.pictureMode
        return Menu {
            Section("Picture Mode") {
                ForEach(PictureMode.allCases) { preset in
                    Button {
                        Task {
                            _ = await store.sendCommand(.setPictureMode(preset))
                        }
                    } label: {
                        if activeMode == preset {
                            Label(preset.displayName, systemImage: "checkmark")
                        } else {
                            Text(verbatim: preset.displayName)
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(isConnected ? theme.colors.primaryText : theme.colors.tertiaryText)
                .frame(
                    width: RemoteiOSLayout.minimumHitTarget,
                    height: RemoteiOSLayout.minimumHitTarget
                )
                .contentShape(Circle())
                .remoteGlass(activeMode != nil ? .glassPrimary : .glassControl, in: Circle())
        }
        .disabled(!isConnected)
        .opacity(isConnected ? 1 : 0.45)
        .accessibilityLabel(Text("Picture Mode"))
        .accessibilityValue(Text(verbatim: activeMode?.displayName ?? String(localized: "Default")))
        .accessibilityHint(Text("Choose a TV picture preset such as Cinema or Standard"))
        .accessibilityIdentifier("remote.pictureModeMenu")
    }

    private func volumeColumn(
        theme: RemoteiOSTheme,
        sliderHeight: CGFloat,
        isLeading: Bool
    ) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            VStack(spacing: RemoteiOSSpacing.sm) {
                RemoteVerticalSlider(
                    title: "Volume",
                    systemImage: "speaker.wave.2.fill",
                    lowerSystemImage: "speaker.wave.1.fill",
                    value: $localVolume,
                    identifier: "remote.volumeSlider",
                    accessibilityHint: "Adjusts the TV volume in steps of 5 percent",
                    theme: theme,
                    isEnabled: isConnected,
                    width: sliderWidth,
                    height: sliderHeight,
                    onEditingChanged: handleVolumeEditing,
                    onAdjust: { delta in adjustVolume(by: delta) },
                    onStep: { delta in adjustVolume(by: delta) }
                )
                ZStack(alignment: .leading) {
                    RemoteToggleGlassButton(
                        identifier: "remote.volume.mute",
                        accessibilityLabel: isMuted ? "Unmute" : "Mute",
                        accessibilityHint: isMuted ? "Unmutes the TV" : "Mutes the TV",
                        theme: theme,
                        glass: isMuted ? .glassPrimary : .glassControl,
                        shape: Circle(),
                        systemImage: "speaker.slash.fill",
                        width: RemoteiOSLayout.minimumHitTarget,
                        height: RemoteiOSLayout.minimumHitTarget,
                        isEnabled: isConnected,
                        action: toggleMute
                    )
                    .hardwareGlyphDynamicTypeCap()
                    // M5.51: Home sits immediately to the left of Mute, parallel
                    // to Back under the Brightness slider. The offset keeps the
                    // column's layout width unchanged so the D-Pad geometry and
                    // other modes stay stable (mirrors brightnessColumn).
                    homeButton(theme: theme)
                        .hardwareGlyphDynamicTypeCap()
                        .offset(
                            x: -(RemoteiOSLayout.minimumHitTarget + RemoteiOSSpacing.xs)
                        )
                }
                // M5.53: when Volume moves to the left edge, mirror the
                // Home + Mute row inward to stay on screen.
                .offset(x: isLeading ? swappedAttachedRowOffset : 0)
            }
        }
        .remoteSensoryFeedback(.release, trigger: volumeReleaseTick)
    }

    @ViewBuilder
    private func centerModeContent(
        theme: RemoteiOSTheme,
        centerSize: CGFloat,
        keypadHeight: CGFloat
    ) -> some View {
        switch mode {
        case .dpad:
            CircularDPadView(
                diameter: centerSize,
                theme: theme,
                isEnabled: isConnected
            )
            .remoteTransition()
        case .media:
            mediaCluster(theme: theme, clusterSize: centerSize)
                .frame(width: centerSize, height: centerSize)
                .remoteTransition()
        case .numeric:
            keypadCluster(theme: theme, keypadWidth: centerSize, keypadHeight: keypadHeight)
                .frame(width: centerSize, height: keypadHeight)
                .remoteTransition()
        }
    }

    @ViewBuilder
    private func secondaryRow(theme: RemoteiOSTheme) -> some View {
        switch mode {
        case .dpad:
            navigationCluster(theme: theme)
                .frame(maxWidth: .infinity)
                .remoteTransition()
        case .media:
            colorCluster(theme: theme)
                .frame(maxWidth: .infinity)
                .remoteTransition()
        case .numeric:
            EmptyView()
        }
    }

    // MARK: - Clusters

    private func navigationCluster(theme: RemoteiOSTheme) -> some View {
        let height = hardwareButtonHeight
        let navIconFont = Font.system(size: isCompactHeight ? 22 : 24, weight: .semibold)
        return GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteCommandButton(
                    command: .list,
                    identifier: "remote.button.input",
                    accessibilityLabel: "Inputs",
                    accessibilityHint: "Opens the input list on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "cable.connector",
                    iconFont: navIconFont,
                    width: nil,
                    height: height,
                    isEnabled: isConnected
                )
                RemoteCommandButton(
                    command: .menu,
                    identifier: "remote.button.menu",
                    accessibilityLabel: "Menu",
                    accessibilityHint: "Opens the TV menu",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "line.3.horizontal",
                    iconFont: navIconFont,
                    width: nil,
                    height: height,
                    isEnabled: isConnected
                )
                RemoteCommandButton(
                    command: .info,
                    identifier: "remote.button.info",
                    accessibilityLabel: "Info",
                    accessibilityHint: "Shows program information",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "info.circle",
                    iconFont: navIconFont,
                    width: nil,
                    height: height,
                    isEnabled: isConnected
                )
            }
            .frame(maxWidth: .infinity)
        }
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("TV Controls"))
    }

    /// Cross-layout Media cluster matching the updated D-Pad footprint:
    /// top Menu square, bottom Stop square, left Rewind, right Fast-Forward,
    /// and a large central Play/Pause toggle button.
    private func mediaCluster(theme: RemoteiOSTheme, clusterSize: CGFloat) -> some View {
        let spacing = RemoteiOSLayout.glassClusterSpacing
        let sideCell = max(48, (clusterSize - spacing * 2) * 0.28)
        let centerSize = max(64, clusterSize - sideCell * 2 - spacing * 2)

        return GlassCluster(spacing: spacing) {
            VStack(spacing: spacing) {
                RemoteCommandButton(
                    command: .menu,
                    identifier: "remote.media.menu",
                    accessibilityLabel: "Menu",
                    accessibilityHint: "Opens the TV menu",
                    theme: theme,
                    glass: .glassControl,
                    shape: RoundedRectangle(cornerRadius: 16, style: .continuous),
                    systemImage: "line.3.horizontal",
                    width: sideCell,
                    height: sideCell,
                    isEnabled: isConnected
                )

                HStack(spacing: spacing) {
                    RemoteCommandButton(
                        command: .rewind,
                        identifier: "remote.media.rewind",
                        accessibilityLabel: "Rewind",
                        accessibilityHint: "Rewinds media on the TV",
                        theme: theme,
                        glass: .glassControl,
                        shape: RoundedRectangle(cornerRadius: 16, style: .continuous),
                        systemImage: "backward.fill",
                        width: sideCell,
                        height: sideCell,
                        isEnabled: isConnected
                    )

                    RemoteToggleGlassButton(
                        identifier: "remote.media.playPause",
                        accessibilityLabel: isPlaying ? "Pause" : "Play",
                        accessibilityHint: isPlaying ? "Pauses media on the TV" : "Plays media on the TV",
                        theme: theme,
                        glass: .glassPrimary,
                        shape: Circle(),
                        systemImage: isPlaying ? "pause.fill" : "play.fill",
                        width: centerSize,
                        height: centerSize,
                        isEnabled: isConnected,
                        paintSpillScale: 1.4,
                        allowsPaintSpill: true,
                        action: togglePlayPause
                    )

                    RemoteCommandButton(
                        command: .fastForward,
                        identifier: "remote.media.fastForward",
                        accessibilityLabel: "Fast-Forward",
                        accessibilityHint: "Fast-forwards media on the TV",
                        theme: theme,
                        glass: .glassControl,
                        shape: RoundedRectangle(cornerRadius: 16, style: .continuous),
                        systemImage: "forward.fill",
                        width: sideCell,
                        height: sideCell,
                        isEnabled: isConnected
                    )
                }

                RemoteCommandButton(
                    command: .stop,
                    identifier: "remote.media.stop",
                    accessibilityLabel: "Stop",
                    accessibilityHint: "Stops media on the TV",
                    theme: theme,
                    glass: .glassControl,
                    shape: RoundedRectangle(cornerRadius: 16, style: .continuous),
                    systemImage: "stop.fill",
                    width: sideCell,
                    height: sideCell,
                    isEnabled: isConnected
                )
            }
            .frame(width: clusterSize, height: clusterSize)
        }
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Media Playback"))
    }

    private func colorCluster(theme: RemoteiOSTheme) -> some View {
        let height = hardwareButtonHeight
        return GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteColorKeyButton(
                    command: .colorRed,
                    identifier: "remote.color.red",
                    label: "Red",
                    hint: "Presses the red color key on the TV",
                    swatchColor: theme.colors.keyRed,
                    theme: theme,
                    glass: .glassControl,
                    height: height,
                    width: nil,
                    isEnabled: isConnected
                )
                RemoteColorKeyButton(
                    command: .colorGreen,
                    identifier: "remote.color.green",
                    label: "Green",
                    hint: "Presses the green color key on the TV",
                    swatchColor: theme.colors.keyGreen,
                    theme: theme,
                    glass: .glassControl,
                    height: height,
                    width: nil,
                    isEnabled: isConnected
                )
                RemoteColorKeyButton(
                    command: .colorYellow,
                    identifier: "remote.color.yellow",
                    label: "Yellow",
                    hint: "Presses the yellow color key on the TV",
                    swatchColor: theme.colors.keyYellow,
                    theme: theme,
                    glass: .glassControl,
                    height: height,
                    width: nil,
                    isEnabled: isConnected
                )
                RemoteColorKeyButton(
                    command: .colorBlue,
                    identifier: "remote.color.blue",
                    label: "Blue",
                    hint: "Presses the blue color key on the TV",
                    swatchColor: theme.colors.keyBlue,
                    theme: theme,
                    glass: .glassControl,
                    height: height,
                    width: nil,
                    isEnabled: isConnected
                )
            }
            .frame(maxWidth: .infinity)
        }
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Color Keys"))
    }

    private func keypadCluster(theme: RemoteiOSTheme, keypadWidth: CGFloat, keypadHeight: CGFloat) -> some View {
        let spacing = RemoteiOSSpacing.sm
        let cellWidth = max(44, floor((keypadWidth - spacing * 2) / 3))
        let cellHeight = max(44, floor((keypadHeight - spacing * 3) / 4))

        return GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            VStack(spacing: spacing) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: spacing) {
                        ForEach(1...3, id: \.self) { column in
                            let digit = row * 3 + column
                            digitButton(digit: digit, theme: theme, width: cellWidth, height: cellHeight)
                        }
                    }
                }
                HStack(spacing: spacing) {
                    RemoteCommandButton(
                        command: .list,
                        identifier: "remote.numeric.list",
                        accessibilityLabel: "Channel List",
                        accessibilityHint: "Opens the channel list on the TV",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "list.bullet",
                        width: cellWidth,
                        height: cellHeight,
                        isEnabled: isConnected
                    )
                    digitButton(digit: 0, theme: theme, width: cellWidth, height: cellHeight)
                    RemoteCommandButton(
                        command: .ok,
                        identifier: "remote.digit.enter",
                        accessibilityLabel: "Enter",
                        accessibilityHint: "Confirms the entry on the TV",
                        theme: theme,
                        glass: .glassPrimary,
                        systemImage: "return",
                        width: cellWidth,
                        height: cellHeight,
                        isEnabled: isConnected
                    )
                }
            }
            .frame(width: keypadWidth, height: keypadHeight)
        }
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Numeric Keypad"))
    }

    private func digitButton(
        digit: Int,
        theme: RemoteiOSTheme,
        width: CGFloat,
        height: CGFloat
    ) -> some View {
        RemoteCommandButton(
            command: .digit(digit),
            identifier: "remote.digit.\(digit)",
            accessibilityLabel: "Digit \(digit)",
            accessibilityHint: "Enters \(digit) on the TV",
            theme: theme,
            glass: .glassControl,
            text: LocalizedStringKey(String(digit)),
            width: width,
            height: height,
            isEnabled: isConnected
        )
    }

    // MARK: - Channel row with Screen Off between Down & Up

    private func channelCluster(theme: RemoteiOSTheme) -> some View {
        let number = store.tvState.currentChannelNumber ?? ""
        let name = store.tvState.currentChannelName ?? ""
        let hasChannel = !number.isEmpty || !name.isEmpty

        return VStack(spacing: RemoteiOSSpacing.xs) {
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    RemoteCommandButton(
                        command: .channelDown,
                        identifier: "remote.channel.down",
                        accessibilityLabel: "Channel Down",
                        accessibilityHint: "Switches to the previous channel",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "chevron.down",
                        width: channelButtonWidth,
                        height: deckButtonHeight,
                        isEnabled: isConnected
                    )
                    .hardwareGlyphDynamicTypeCap()

                    if appSettings.showScreenOffButton {
                        screenOffButton(theme: theme)
                            .hardwareGlyphDynamicTypeCap()
                            .frame(maxWidth: .infinity)
                    } else {
                        channelReadout(number: number, name: name, hasChannel: hasChannel, theme: theme)
                    }

                    RemoteCommandButton(
                        command: .channelUp,
                        identifier: "remote.channel.up",
                        accessibilityLabel: "Channel Up",
                        accessibilityHint: "Switches to the next channel",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "chevron.up",
                        width: channelButtonWidth,
                        height: deckButtonHeight,
                        isEnabled: isConnected
                    )
                    .hardwareGlyphDynamicTypeCap()
                }
                .hardwareClusterDirection()
            }

            if appSettings.showScreenOffButton && hasChannel {
                let channelSummary = [number.isEmpty ? nil : "Ch \(number)", name.isEmpty ? nil : name]
                    .compactMap { $0 }
                    .joined(separator: " · ")
                Text(verbatim: channelSummary)
                    .font(RemoteiOSTypography.numericCaption)
                    .foregroundStyle(theme.colors.secondaryText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityLabel(Text("Current Channel"))
                    .accessibilityValue(
                        Text(verbatim: [number, name].filter { !$0.isEmpty }.joined(separator: ", "))
                    )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Channel Controls"))
    }

    private func channelReadout(
        number: String,
        name: String,
        hasChannel: Bool,
        theme: RemoteiOSTheme
    ) -> some View {
        VStack(spacing: 2) {
            Text("Channel")
                .font(RemoteiOSTypography.caption.weight(.semibold))
                .foregroundStyle(theme.colors.tertiaryText)
            Text(verbatim: number.isEmpty ? "—" : number)
                .font(RemoteiOSTypography.numericBody)
                .foregroundStyle(theme.colors.primaryText)
                .lineLimit(1)
            if !name.isEmpty {
                Text(verbatim: name)
                    .font(RemoteiOSTypography.caption)
                    .foregroundStyle(theme.colors.secondaryText)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .opacity(isConnected ? 1 : 0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Current Channel"))
        .accessibilityValue(
            Text(
                verbatim: hasChannel
                    ? [number, name].filter { !$0.isEmpty }.joined(separator: ", ")
                    : String(localized: "Not available")
            )
        )
    }

    // MARK: - Slider command handlers

    private func handleVolumeEditing(_ editing: Bool) {
        isAdjustingVolume = editing
        guard !editing else { return }
        let target = volumeLevel
        volumeReleaseTick &+= 1
        Task {
            _ = await store.sendCommand(.setVolume(target))
        }
    }

    private func adjustVolume(by delta: Int) {
        guard isConnected else { return }
        let target = clampedPercent(volumeLevel + delta)
        localVolume = Double(target)
        volumeReleaseTick &+= 1
        Task {
            _ = await store.sendCommand(.setVolume(target))
        }
    }

    private func handleBrightnessEditing(_ editing: Bool) {
        guard !editing else { return }
        let target = brightnessLevel
        brightnessReleaseTick &+= 1
        Task {
            _ = await store.sendCommand(.setBrightness(target))
        }
    }

    private func adjustBrightness(by delta: Int) {
        guard isConnected else { return }
        let target = clampedPercent(brightnessLevel + delta)
        localBrightness = Double(target)
        brightnessReleaseTick &+= 1
        Task {
            _ = await store.sendCommand(.setBrightness(target))
        }
    }
}
