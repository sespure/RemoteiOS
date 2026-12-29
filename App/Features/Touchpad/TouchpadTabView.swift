// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// Touchpad tab: full-height gesture surface (drag to move, tap to click,
/// two-finger drag to scroll), floating quick-action strip, and an
/// always-visible accessible fallback toolbar.
struct TouchpadTabView: View {
    @Environment(WebOSStore.self) private var store
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var hapticEngine = TouchpadHapticEngine()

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
                    isMuted: isMuted,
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
                    },
                    onBack: {
                        sendCommand(.back)
                    },
                    onHome: {
                        sendCommand(.home)
                    },
                    onToggleMute: {
                        handleToggleMute()
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)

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
