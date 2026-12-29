// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

#if DEBUG

import SwiftUI
import WebOSClient

@MainActor
private func remotePreviewView(
    scenario: DebugMockScenario,
    scheme: ColorScheme,
    accent: AccentChoice = .neutral,
    increasedContrast: Bool = false,
    reduceTransparency: Bool = false,
    reduceMotion: Bool = false,
    layoutDirection: LayoutDirection = .leftToRight,
    dynamicTypeSize: DynamicTypeSize? = nil,
    appSettings: AppSettings = AppSettings()
) -> AnyView {
    let store = WebOSStore()
    scenario.apply(to: store)
    let settingsStore = AppSettingsStore.preview(appSettings)
    var view = AnyView(
        RemoteTabView(onOpenTVManager: {})
            .environment(store)
            .environment(settingsStore)
            .environment(\.colorScheme, scheme)
            .environment(\.accentChoice, accent)
            .preferredColorScheme(scheme)
            .environment(\._colorSchemeContrast, increasedContrast ? .increased : .standard)
            .environment(\._accessibilityReduceTransparency, reduceTransparency)
            .environment(\._accessibilityReduceMotion, reduceMotion)
            .environment(\.layoutDirection, layoutDirection)
            .compactHeightLayout()
    )
    if let dynamicTypeSize {
        view = AnyView(view.dynamicTypeSize(dynamicTypeSize))
    }
    return view
}

#Preview(
    "Remote - Dark - Connected",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(
        scenario: .connected,
        scheme: .dark,
        appSettings: AppSettings(
            pinnedAppTileCount: 4,
            pinnedAppIDs: ["netflix", "youtube.leanback.v4"]
        )
    )
}

#Preview(
    "Remote - Dark - 6 Pinned Accent",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(
        scenario: .connected,
        scheme: .dark,
        accent: .amber,
        appSettings: AppSettings(
            accent: .amber,
            pinnedAppTileCount: 4,
            pinnedAppIDs: [
                "netflix",
                "youtube.leanback.v4",
                "com.disney.disneyplus-prod",
                "com.webos.app.primevideo"
            ]
        )
    )
}

#Preview(
    "Remote - Light - Connected - Accessibility",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(
        scenario: .connected,
        scheme: .light,
        increasedContrast: true,
        reduceTransparency: true,
        reduceMotion: true,
        appSettings: AppSettings(
            pinnedAppTileCount: 4,
            pinnedAppIDs: ["netflix", "youtube.leanback.v4"]
        )
    )
}

#Preview(
    "Remote - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    remotePreviewView(
        scenario: .connected,
        scheme: .dark,
        appSettings: AppSettings(
            pinnedAppTileCount: 4,
            pinnedAppIDs: ["netflix", "youtube.leanback.v4"]
        )
    )
}

#Preview(
    "Remote - Empty",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(scenario: .empty, scheme: .dark)
}

#Preview(
    "Remote - Connecting",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(scenario: .connecting, scheme: .dark)
}

#Preview(
    "Remote - Pairing",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(scenario: .pairing, scheme: .dark)
}

#Preview(
    "Remote - Reconnecting",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(scenario: .reconnecting, scheme: .dark)
}

#Preview(
    "Remote - Failed",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(scenario: .failed, scheme: .dark)
}

#Preview(
    "Remote - Waking Standby",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(scenario: .waking, scheme: .dark)
}

#Preview(
    "Remote - RTL - Connected",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(scenario: .connected, scheme: .dark, layoutDirection: .rightToLeft)
}

#Preview(
    "Remote - AX5 - Connected",
    traits: .fixedLayout(width: 393, height: 852)
) {
    remotePreviewView(
        scenario: .connected,
        scheme: .dark,
        dynamicTypeSize: .accessibility5
    )
}

#endif
