// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// Touchpad tab: full-height gesture surface (drag to move, tap to click,
/// two-finger drag to scroll), a dedicated non-overlapping quick-action strip,
/// and an always-visible accessible fallback toolbar.
struct TouchpadTabView: View {
    @Environment(WebOSStore.self) private var store
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var hapticEngine = TouchpadHapticEngine()
    @State private var quickBackFeedback = 0
    @State private var quickHomeFeedback = 0
    @State private var quickMuteFeedback = 0

    private var isConnected: Bool {
        store.connectionState == .connected
    }

    private var isMuted: Bool {
        store.tvState.volume?.isMuted ?? false
    }

    private var showsSubtitle: Bool {
        !isCompactHeight && !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        ZStack {
            RemoteiOSBackdrop()
                .ignoresSafeArea()

            VStack(
                alignment: .leading,
                spacing: isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md
            ) {
                header(theme: theme)

                if let error = store.lastError {
                    ShellErrorCard(error: error)
                }

                TouchpadGestureSurface(
                    connectionState: store.connectionState,
                    onPointerDelta: { delta in
                        handlePointerDelta(delta)
                    },
                    onPointerEnd: {
                        handlePointerEnd()
                    },
                    onTap: {
                        handleSurfaceTap()
                    },
                    onScrollDelta: { delta in
                        handleScrollDelta(delta)
                    },
                    onScrollEnd: {
                        handleScrollEnd()
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)

                quickActionStrip(theme: theme)

                if isConnected && !isCompactHeight && !dynamicTypeSize.isAccessibilitySize {
                    Text("Drag to move · Tap to click · Two-finger drag to scroll")
                        .font(RemoteiOSTypography.footnote)
                        .foregroundStyle(theme.colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("touchpad.hint")
                }

                TouchpadAccessibilityToolbar(
                    isConnected: isConnected,
                    onMoveUp: {
                        sendCommand(.up)
                    },
                    onMoveDown: {
                        sendCommand(.down)
                    },
                    onMoveLeft: {
                        sendCommand(.left)
                    },
                    onMoveRight: {
                        sendCommand(.right)
                    },
                    onClick: {
                        handleToolbarClick()
                    },
                    onBack: {
                        sendCommand(.back)
                    },
                    onHome: {
                        sendCommand(.home)
                    }
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
            .padding(.top, isCompactHeight ? RemoteiOSSpacing.xs : RemoteiOSSpacing.sm)
            .padding(.bottom, isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("touchpadTabContent")
        .tabBarMinimizeBehavior(.never)
        .onAppear {
            hapticEngine.isEnabled = appSettings.hapticsEnabled
            hapticEngine.prepare()
        }
        .onDisappear {
            hapticEngine.end()
        }
        .onChange(of: appSettings.hapticsEnabled) { _, newValue in
            hapticEngine.isEnabled = newValue
        }
    }

    // MARK: - Header

    private func header(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            Text("Touchpad")
                .font(RemoteiOSTypography.title)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityAddTraits(.isHeader)
            if showsSubtitle {
                Text("Swipe to move, tap to click, and scroll with two fingers on the TV screen.")
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Quick-action strip

    private var muteLabel: LocalizedStringKey {
        isMuted ? "Unmute" : "Mute"
    }

    private var muteHint: LocalizedStringKey {
        isMuted ? "Unmutes the TV" : "Mutes the TV"
    }

    private func quickActionStrip(theme: RemoteiOSTheme) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                quickStripButton(
                    systemImage: "chevron.backward",
                    title: "Back",
                    hint: "Goes back on the TV",
                    identifier: "touchpad.quick.back",
                    token: .glassControl,
                    theme: theme,
                    feedbackTrigger: quickBackFeedback
                ) {
                    quickBackFeedback &+= 1
                    sendCommand(.back)
                }

                quickStripButton(
                    systemImage: "house.fill",
                    title: "Home",
                    hint: "Opens the TV home screen",
                    identifier: "touchpad.quick.home",
                    token: .glassControl,
                    theme: theme,
                    feedbackTrigger: quickHomeFeedback
                ) {
                    quickHomeFeedback &+= 1
                    sendCommand(.home)
                }

                quickStripButton(
                    systemImage: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    title: muteLabel,
                    hint: muteHint,
                    identifier: "touchpad.quick.mute",
                    token: isMuted ? .glassPrimary : .glassControl,
                    theme: theme,
                    feedbackTrigger: quickMuteFeedback
                ) {
                    quickMuteFeedback &+= 1
                    handleToggleMute()
                }
            }
            .frame(maxWidth: .infinity)
        }
        .hardwareClusterLayout()
    }

    private func quickStripButton(
        systemImage: String,
        title: LocalizedStringKey,
        hint: LocalizedStringKey,
        identifier: String,
        token: GlassToken,
        theme: RemoteiOSTheme,
        feedbackTrigger: Int,
        action: @MainActor @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            Label {
                Text(title)
                    .font(RemoteiOSTypography.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } icon: {
                Image(systemName: systemImage)
                    .font(RemoteiOSTypography.subheadline.weight(.semibold))
            }
            .foregroundStyle(isConnected ? theme.colors.primaryText : theme.colors.tertiaryText)
            .padding(.horizontal, RemoteiOSSpacing.md)
            .frame(maxWidth: .infinity, minHeight: RemoteiOSLayout.minimumHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(token)
        .disabled(!isConnected)
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: feedbackTrigger)
        .remoteAnimation(RemoteMotion.quick, value: isConnected)
        .remoteAnimation(RemoteMotion.quick, value: isMuted)
    }

    // MARK: - Gesture handling

    private func scaledDelta(_ value: CGFloat, sensitivity: Double) -> Int {
        Int((Double(value) * sensitivity).rounded())
    }

    private func handlePointerDelta(_ delta: CGPoint) {
        guard store.connectionState == .connected else { return }
        let sensitivity = appSettings.touchpadSensitivity
        let dx = scaledDelta(delta.x, sensitivity: sensitivity)
        let dy = scaledDelta(delta.y, sensitivity: sensitivity)
        guard dx != 0 || dy != 0 else { return }

        hapticEngine.playMoveTick()
        let webOSStore = store
        Task { @MainActor in
            await webOSStore.movePointer(dx: dx, dy: dy, down: true)
        }
    }

    private func handlePointerEnd() {
        guard store.connectionState == .connected else { return }
        hapticEngine.playRelease()
        let webOSStore = store
        Task { @MainActor in
            await webOSStore.movePointer(dx: 0, dy: 0, down: false)
        }
    }

    private func handleSurfaceTap() {
        guard store.connectionState == .connected else { return }
        hapticEngine.playClick()
        let webOSStore = store
        Task { @MainActor in
            _ = await webOSStore.clickTouchpad()
        }
    }

    private func handleToolbarClick() {
        guard store.connectionState == .connected else { return }
        let webOSStore = store
        Task { @MainActor in
            _ = await webOSStore.clickTouchpad()
        }
    }

    private func handleScrollDelta(_ delta: CGPoint) {
        guard store.connectionState == .connected else { return }
        let sensitivity = appSettings.touchpadSensitivity
        let dx = scaledDelta(delta.x, sensitivity: sensitivity)
        let rawDy = scaledDelta(delta.y, sensitivity: sensitivity)
        let dy = appSettings.invertTouchpadScroll ? -rawDy : rawDy
        guard dx != 0 || dy != 0 else { return }

        hapticEngine.playMoveTick(intensity: 0.25)
        let webOSStore = store
        Task { @MainActor in
            _ = await webOSStore.scrollTouchpad(dx: dx, dy: dy)
        }
    }

    private func handleScrollEnd() {
        guard store.connectionState == .connected else { return }
        hapticEngine.playRelease()
    }

    private func handleToggleMute() {
        guard store.connectionState == .connected else { return }
        sendCommand(.setMute(!isMuted))
    }

    private func sendCommand(_ command: RemoteCommand) {
        guard store.connectionState == .connected else { return }
        let webOSStore = store
        Task { @MainActor in
            _ = await webOSStore.sendCommand(command)
        }
    }
}

#if DEBUG
private enum TouchpadPreviewFactory {
    @MainActor
    static func makeStore(
        connectionState: ConnectionState = .connected,
        lastError: WebOSError? = nil,
        muted: Bool = false
    ) -> WebOSStore {
        let store = WebOSStore()
        var tvState = DebugMockScenario.sampleTVState
        tvState.volume = VolumeState(level: 22, isMuted: muted)
        store.applyPreviewState(
            profiles: [DebugMockScenario.livingRoomProfile],
            activeProfileID: DebugMockScenario.livingRoomProfile.id,
            connectionState: connectionState,
            tvState: tvState,
            lastError: lastError
        )
        return store
    }
}

private extension View {
    @MainActor
    func touchpadPreview(
        scheme: ColorScheme,
        compactHeight: Bool = false,
        contrast: ColorSchemeContrast = .standard,
        layoutDirection: LayoutDirection = .leftToRight,
        dynamicTypeSize: DynamicTypeSize = .large,
        reduceTransparency: Bool = false,
        reduceMotion: Bool = false
    ) -> some View {
        self
            .environment(\.colorScheme, scheme)
            .environment(\.accentChoice, .neutral)
            .environment(\.isCompactHeight, compactHeight)
            .environment(\.layoutDirection, layoutDirection)
            .environment(\.dynamicTypeSize, dynamicTypeSize)
            .preferredColorScheme(scheme)
            .environment(\._colorSchemeContrast, contrast)
            .environment(\._accessibilityReduceTransparency, reduceTransparency)
            .environment(\._accessibilityReduceMotion, reduceMotion)
    }
}

#Preview("Touchpad - Dark - Connected") {
    let store = TouchpadPreviewFactory.makeStore()
    return TouchpadTabView()
        .environment(store)
        .environment(AppSettingsStore.preview())
        .touchpadPreview(scheme: .dark)
}

#Preview("Touchpad - Light - Connected") {
    let store = TouchpadPreviewFactory.makeStore()
    return TouchpadTabView()
        .environment(store)
        .environment(AppSettingsStore.preview())
        .touchpadPreview(scheme: .light)
}

#Preview(
    "Touchpad - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    let store = TouchpadPreviewFactory.makeStore()
    return TouchpadTabView()
        .environment(store)
        .environment(AppSettingsStore.preview())
        .touchpadPreview(scheme: .dark, compactHeight: true)
}

#Preview("Touchpad - Disconnected") {
    let store = TouchpadPreviewFactory.makeStore(connectionState: .disconnected)
    return TouchpadTabView()
        .environment(store)
        .environment(AppSettingsStore.preview())
        .touchpadPreview(scheme: .dark)
}

#Preview("Touchpad - Error") {
    let store = TouchpadPreviewFactory.makeStore(
        connectionState: .failed(.pairingTimedOut),
        lastError: .pairingTimedOut
    )
    return TouchpadTabView()
        .environment(store)
        .environment(AppSettingsStore.preview())
        .touchpadPreview(scheme: .light)
}

#Preview(
    "Touchpad - Accessibility - Increased Contrast",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = TouchpadPreviewFactory.makeStore(muted: true)
    return TouchpadTabView()
        .environment(store)
        .environment(AppSettingsStore.preview())
        .touchpadPreview(
            scheme: .light,
            contrast: .increased,
            reduceTransparency: true,
            reduceMotion: true
        )
}

#Preview(
    "Touchpad - RTL",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = TouchpadPreviewFactory.makeStore()
    return TouchpadTabView()
        .environment(store)
        .environment(AppSettingsStore.preview())
        .touchpadPreview(scheme: .dark, layoutDirection: .rightToLeft)
}

#Preview(
    "Touchpad - AX5 - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    let store = TouchpadPreviewFactory.makeStore()
    return TouchpadTabView()
        .environment(store)
        .environment(AppSettingsStore.preview())
        .touchpadPreview(
            scheme: .dark,
            compactHeight: true,
            dynamicTypeSize: .accessibility5
        )
}

#Preview(
    "Touchpad - Custom Sensitivity - Inverted Scroll",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = TouchpadPreviewFactory.makeStore(muted: true)
    let settings = AppSettings(touchpadSensitivity: 1.6, invertTouchpadScroll: true)
    return TouchpadTabView()
        .environment(store)
        .environment(AppSettingsStore.preview(settings))
        .touchpadPreview(scheme: .dark)
}
#endif
