// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// M5.1 Remote screen: Apple TV Remote-style clickpad, media transport, color
/// keys, numeric keypad, persistent volume/channel deck, and full connection
/// lifecycle states.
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
        clampedVolume(Int(localVolume.rounded()))
    }

    private var isMuted: Bool {
        store.tvState.volume?.isMuted ?? false
    }

    private var dpadButtonSize: CGFloat {
        isCompactHeight ? 48 : 56
    }

    private var hardwareButtonSize: CGFloat {
        isCompactHeight ? 44 : 52
    }

    private var deckButtonWidth: CGFloat {
        isCompactHeight ? 64 : 80
    }

    private var deckButtonHeight: CGFloat {
        isCompactHeight ? 44 : 48
    }

    private var keypadButtonWidth: CGFloat {
        isCompactHeight ? 56 : 72
    }

    private var keypadButtonHeight: CGFloat {
        isCompactHeight ? 44 : 52
    }

    private func clampedVolume(_ value: Int) -> Int {
        min(max(value, 0), 100)
    }

    // MARK: - Body

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        ScrollView {
            VStack(alignment: .leading, spacing: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSSpacing.xl) {
                header(theme: theme)

                if hasProfile {
                    stateSection(theme: theme)

                    RemoteModeSelector(
                        selection: $mode,
                        theme: theme,
                        isEnabled: isConnected
                    )

                    modeContent(theme: theme)
                        .remoteAnimation(RemoteMotion.standard, value: mode)

                    lowerDeck(theme: theme)

                    if isConnected {
                        connectedActions(theme: theme)
                    }
                } else {
                    emptySection(theme: theme)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
            .padding(.top, RemoteiOSSpacing.sm)
            .padding(.bottom, isCompactHeight ? RemoteiOSSpacing.xxxl : RemoteiOSSpacing.huge)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .background {
            RemoteiOSBackdrop()
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("remoteTabContent")
        .tabBarMinimizeBehavior(.never)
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

    // MARK: - Header

    private func header(theme: RemoteiOSTheme) -> some View {
        HStack(alignment: .center, spacing: RemoteiOSSpacing.sm) {
            Text("Remote")
                .font(RemoteiOSTypography.title)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: RemoteiOSSpacing.sm)
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteIconActionButton(
                    systemImage: "tv",
                    accessibilityLabel: "TV Manager",
                    hint: "Opens TV Manager to switch, edit, or diagnose TVs",
                    identifier: "remote.tvManagerButton",
                    glass: .glassControl,
                    theme: theme,
                    action: onOpenTVManager
                )
                .hardwareGlyphDynamicTypeCap()
            }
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
                connectedSection(profile: profile, theme: theme)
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

    private func connectedSection(profile: TVProfile, theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            RemoteTVSummaryCard(
                profile: profile,
                status: .connected,
                theme: theme,
                badge: connectedBadge,
                badgeTint: connectedBadgeTint(theme: theme),
                note: connectedNote
            )
            if let error = store.lastError {
                ShellErrorCard(error: error)
                    .accessibilityIdentifier("remote.errorCard")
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

    private var connectedBadge: String? {
        switch store.tvState.powerState {
        case .screenOff:
            String(localized: "Screen Off")
        case .screenSaver:
            String(localized: "Screen Saver")
        case .activeStandby:
            String(localized: "Standby")
        case .suspend:
            String(localized: "Suspended")
        case .active, .unknown:
            nil
        }
    }

    private func connectedBadgeTint(theme: RemoteiOSTheme) -> Color? {
        connectedBadge == nil ? nil : theme.colors.standby
    }

    private var connectedNote: LocalizedStringKey? {
        switch store.tvState.powerState {
        case .screenOff:
            "The TV screen is off. Use Screen On to resume viewing."
        case .screenSaver:
            "The TV is showing the screen saver."
        case .activeStandby, .suspend:
            "The TV is in standby."
        case .active, .unknown:
            nil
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

    private func connectedActions(theme: RemoteiOSTheme) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteAdaptiveActionRow {
                    RemoteActionButton(
                        title: "Power Off",
                        systemImage: "power",
                        identifier: "remote.powerButton",
                        hint: "Turns off the TV",
                        glass: .glassTintedDestructive,
                        theme: theme,
                        action: powerOff
                    )
                    if appSettings.showScreenOffButton {
                        screenOffButton(theme: theme)
                    }
                }
                RemoteActionButton(
                    title: "Disconnect",
                    systemImage: "wifi.slash",
                    identifier: "remote.disconnectButton",
                    hint: "Disconnects from the TV",
                    glass: .glassControl,
                    theme: theme,
                    action: disconnect
                )
            }
        }
    }

    private func screenOffButton(theme: RemoteiOSTheme) -> some View {
        let isScreenOff = store.tvState.powerState == .screenOff
        return RemoteActionButton(
            title: isScreenOff ? "Screen On" : "Screen Off",
            systemImage: isScreenOff ? "sun.max.fill" : "moon.fill",
            identifier: "remote.screenOffButton",
            hint: isScreenOff ? "Turns the TV screen on" : "Turns the TV screen off",
            glass: .glassTintedStandby,
            theme: theme,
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

    private func disconnect() {
        Task {
            await store.disconnect()
        }
    }

    private func powerOff() {
        Task {
            _ = await store.sendCommand(.powerOff)
        }
    }

    private func toggleScreen() {
        let command: RemoteCommand = store.tvState.powerState == .screenOff ? .screenOn : .screenOff
        Task {
            _ = await store.sendCommand(command)
        }
    }

    // MARK: - Mode content

    @ViewBuilder
    private func modeContent(theme: RemoteiOSTheme) -> some View {
        switch mode {
        case .dpad:
            VStack(spacing: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSSpacing.lg) {
                dpadCluster(theme: theme)
                navigationCluster(theme: theme)
            }
            .remoteTransition()
        case .media:
            VStack(spacing: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSSpacing.lg) {
                mediaCluster(theme: theme)
                colorCluster(theme: theme)
            }
            .remoteTransition()
        case .numeric:
            keypadCluster(theme: theme)
                .remoteTransition()
        }
    }

    private func dpadCluster(theme: RemoteiOSTheme) -> some View {
        let size = dpadButtonSize
        return GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteCommandButton(
                    command: .up,
                    identifier: "remote.dpad.up",
                    accessibilityLabel: "Up",
                    accessibilityHint: "Moves focus up on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "chevron.up",
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
                HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    RemoteCommandButton(
                        command: .left,
                        identifier: "remote.dpad.left",
                        accessibilityLabel: "Left",
                        accessibilityHint: "Moves focus left on the TV",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "chevron.left",
                        width: size,
                        height: size,
                        isEnabled: isConnected
                    )
                    RemoteCommandButton(
                        command: .ok,
                        identifier: "remote.dpad.ok",
                        accessibilityLabel: "OK",
                        accessibilityHint: "Selects the highlighted item on the TV",
                        theme: theme,
                        glass: .glassPrimary,
                        text: "OK",
                        width: size,
                        height: size,
                        isEnabled: isConnected
                    )
                    RemoteCommandButton(
                        command: .right,
                        identifier: "remote.dpad.right",
                        accessibilityLabel: "Right",
                        accessibilityHint: "Moves focus right on the TV",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "chevron.right",
                        width: size,
                        height: size,
                        isEnabled: isConnected
                    )
                }
                RemoteCommandButton(
                    command: .down,
                    identifier: "remote.dpad.down",
                    accessibilityLabel: "Down",
                    accessibilityHint: "Moves focus down on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "chevron.down",
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
            }
            .frame(maxWidth: .infinity)
        }
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("D-Pad"))
    }

    private func navigationCluster(theme: RemoteiOSTheme) -> some View {
        let size = hardwareButtonSize
        return GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteCommandButton(
                    command: .back,
                    identifier: "remote.button.back",
                    accessibilityLabel: "Back",
                    accessibilityHint: "Goes back on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "arrow.uturn.backward",
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
                RemoteCommandButton(
                    command: .home,
                    identifier: "remote.button.home",
                    accessibilityLabel: "Home",
                    accessibilityHint: "Opens the TV home screen",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "house",
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
                RemoteCommandButton(
                    command: .list,
                    identifier: "remote.button.input",
                    accessibilityLabel: "Inputs",
                    accessibilityHint: "Opens the input list on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "cable.connector",
                    width: size,
                    height: size,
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
                    width: size,
                    height: size,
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
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
            }
        }
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("TV Controls"))
    }

    private func mediaCluster(theme: RemoteiOSTheme) -> some View {
        let size = hardwareButtonSize
        return GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteCommandButton(
                    command: .rewind,
                    identifier: "remote.media.rewind",
                    accessibilityLabel: "Rewind",
                    accessibilityHint: "Rewinds media on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "backward.fill",
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
                RemoteCommandButton(
                    command: .play,
                    identifier: "remote.media.play",
                    accessibilityLabel: "Play",
                    accessibilityHint: "Plays media on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "play.fill",
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
                RemoteCommandButton(
                    command: .pause,
                    identifier: "remote.media.pause",
                    accessibilityLabel: "Pause",
                    accessibilityHint: "Pauses media on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "pause.fill",
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
                RemoteCommandButton(
                    command: .stop,
                    identifier: "remote.media.stop",
                    accessibilityLabel: "Stop",
                    accessibilityHint: "Stops media on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "stop.fill",
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
                RemoteCommandButton(
                    command: .fastForward,
                    identifier: "remote.media.fastForward",
                    accessibilityLabel: "Fast-Forward",
                    accessibilityHint: "Fast-forwards media on the TV",
                    theme: theme,
                    glass: .glassControl,
                    systemImage: "forward.fill",
                    width: size,
                    height: size,
                    isEnabled: isConnected
                )
            }
        }
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Media Playback"))
    }

    private func colorCluster(theme: RemoteiOSTheme) -> some View {
        let size = hardwareButtonSize
        return GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                RemoteColorKeyButton(
                    command: .colorRed,
                    identifier: "remote.color.red",
                    label: "Red",
                    hint: "Presses the red color key on the TV",
                    swatchColor: Color(hex: 0xE5484D),
                    theme: theme,
                    glass: .glassTintedDestructive,
                    size: size,
                    isEnabled: isConnected
                )
                RemoteColorKeyButton(
                    command: .colorGreen,
                    identifier: "remote.color.green",
                    label: "Green",
                    hint: "Presses the green color key on the TV",
                    swatchColor: Color(hex: 0x30A46C),
                    theme: theme,
                    glass: .glassControl,
                    size: size,
                    isEnabled: isConnected
                )
                RemoteColorKeyButton(
                    command: .colorYellow,
                    identifier: "remote.color.yellow",
                    label: "Yellow",
                    hint: "Presses the yellow color key on the TV",
                    swatchColor: Color(hex: 0xF5C542),
                    theme: theme,
                    glass: .glassTintedStandby,
                    size: size,
                    isEnabled: isConnected
                )
                RemoteColorKeyButton(
                    command: .colorBlue,
                    identifier: "remote.color.blue",
                    label: "Blue",
                    hint: "Presses the blue color key on the TV",
                    swatchColor: Color(hex: 0x4C8DF6),
                    theme: theme,
                    glass: .glassControl,
                    size: size,
                    isEnabled: isConnected
                )
            }
        }
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Color Keys"))
    }

    private func keypadCluster(theme: RemoteiOSTheme) -> some View {
        let width = keypadButtonWidth
        let height = keypadButtonHeight
        return GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                        ForEach(1...3, id: \.self) { column in
                            let digit = row * 3 + column
                            digitButton(digit: digit, theme: theme, width: width, height: height)
                        }
                    }
                }
                HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    RemoteCommandButton(
                        command: .list,
                        identifier: "remote.numeric.list",
                        accessibilityLabel: "Channel List",
                        accessibilityHint: "Opens the channel list on the TV",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "list.bullet",
                        width: width,
                        height: height,
                        isEnabled: isConnected
                    )
                    digitButton(digit: 0, theme: theme, width: width, height: height)
                    RemoteCommandButton(
                        command: .ok,
                        identifier: "remote.digit.enter",
                        accessibilityLabel: "Enter",
                        accessibilityHint: "Confirms the entry on the TV",
                        theme: theme,
                        glass: .glassPrimary,
                        systemImage: "return",
                        width: width,
                        height: height,
                        isEnabled: isConnected
                    )
                }
            }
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

    // MARK: - Persistent lower deck

    private func lowerDeck(theme: RemoteiOSTheme) -> some View {
        VStack(spacing: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSSpacing.lg) {
            volumeCluster(theme: theme)
            channelCluster(theme: theme)
        }
    }

    private func volumeCluster(theme: RemoteiOSTheme) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                volumeSliderSurface(theme: theme)
                HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    RemoteCommandButton(
                        command: .volumeDown,
                        identifier: "remote.volume.down",
                        accessibilityLabel: "Volume Down",
                        accessibilityHint: "Lowers the TV volume",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "speaker.wave.1.fill",
                        width: deckButtonWidth,
                        height: deckButtonHeight,
                        isEnabled: isConnected
                    )
                    .hardwareGlyphDynamicTypeCap()
                    RemoteCommandButton(
                        command: .setMute(!isMuted),
                        identifier: "remote.volume.mute",
                        accessibilityLabel: isMuted ? "Unmute" : "Mute",
                        accessibilityHint: isMuted ? "Unmutes the TV" : "Mutes the TV",
                        theme: theme,
                        glass: isMuted ? .glassPrimary : .glassControl,
                        systemImage: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                        width: deckButtonWidth,
                        height: deckButtonHeight,
                        isEnabled: isConnected
                    )
                    .hardwareGlyphDynamicTypeCap()
                    RemoteCommandButton(
                        command: .volumeUp,
                        identifier: "remote.volume.up",
                        accessibilityLabel: "Volume Up",
                        accessibilityHint: "Raises the TV volume",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "speaker.wave.3.fill",
                        width: deckButtonWidth,
                        height: deckButtonHeight,
                        isEnabled: isConnected
                    )
                    .hardwareGlyphDynamicTypeCap()
                }
                .hardwareClusterDirection()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Volume Controls"))
        .remoteSensoryFeedback(.release, trigger: volumeReleaseTick)
    }

    private func volumeSliderSurface(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.sm) {
                Text("Volume")
                    .font(RemoteiOSTypography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.tertiaryText)
                Spacer(minLength: RemoteiOSSpacing.sm)
                if isMuted {
                    Text("Muted")
                        .font(RemoteiOSTypography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.standby)
                        .padding(.horizontal, RemoteiOSSpacing.sm)
                        .padding(.vertical, RemoteiOSSpacing.xs / 2)
                        .background(theme.colors.standby.opacity(0.18), in: Capsule())
                }
                Text(verbatim: "\(volumeLevel)%")
                    .font(RemoteiOSTypography.numericBody)
                    .foregroundStyle(theme.colors.primaryText)
                    .accessibilityHidden(true)
            }
            Slider(
                value: $localVolume,
                in: 0...100,
                step: 1,
                onEditingChanged: handleVolumeEditing
            )
            .tint(theme.accentColor)
            .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
            .disabled(!isConnected)
            .opacity(isConnected ? 1 : 0.45)
            .accessibilityLabel(Text("Volume"))
            .accessibilityValue(Text(verbatim: "\(volumeLevel)%"))
            .accessibilityHint(Text("Adjusts the TV volume in steps of 5 percent"))
            .accessibilityIdentifier("remote.volumeSlider")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    adjustVolume(by: 5)
                case .decrement:
                    adjustVolume(by: -5)
                @unknown default:
                    break
                }
            }
        }
        .padding(.horizontal, RemoteiOSSpacing.md)
        .padding(.vertical, RemoteiOSSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isConnected ? 1 : 0.75)
        .remoteGlass(.glassControl)
    }

    private func channelCluster(theme: RemoteiOSTheme) -> some View {
        let number = store.tvState.currentChannelNumber ?? ""
        let name = store.tvState.currentChannelName ?? ""
        let hasChannel = !number.isEmpty || !name.isEmpty
        return GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            VStack(spacing: RemoteiOSSpacing.xs) {
                HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    RemoteCommandButton(
                        command: .channelDown,
                        identifier: "remote.channel.down",
                        accessibilityLabel: "Channel Down",
                        accessibilityHint: "Switches to the previous channel",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "chevron.down",
                        width: deckButtonWidth,
                        height: deckButtonHeight,
                        isEnabled: isConnected
                    )
                    .hardwareGlyphDynamicTypeCap()
                    VStack(spacing: RemoteiOSSpacing.xs / 2) {
                        Text("Channel")
                            .font(RemoteiOSTypography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.tertiaryText)
                        Text(verbatim: number.isEmpty ? "—" : number)
                            .font(RemoteiOSTypography.numericTitle)
                            .foregroundStyle(theme.colors.primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if !name.isEmpty {
                            Text(verbatim: name)
                                .font(RemoteiOSTypography.footnote)
                                .foregroundStyle(theme.colors.secondaryText)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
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
                    RemoteCommandButton(
                        command: .channelUp,
                        identifier: "remote.channel.up",
                        accessibilityLabel: "Channel Up",
                        accessibilityHint: "Switches to the next channel",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "chevron.up",
                        width: deckButtonWidth,
                        height: deckButtonHeight,
                        isEnabled: isConnected
                    )
                    .hardwareGlyphDynamicTypeCap()
                }
                .hardwareClusterDirection()
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Channel Controls"))
    }

    // MARK: - Volume handling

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
        let target = clampedVolume(volumeLevel + delta)
        localVolume = Double(target)
        Task {
            _ = await store.sendCommand(.setVolume(target))
        }
    }
}
