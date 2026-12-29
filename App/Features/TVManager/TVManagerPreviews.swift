// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

#if DEBUG

import SwiftUI
import WebOSClient

@MainActor
private func makeTVManagerPreviewStore(
    profiles: [TVProfile] = [
        DebugMockScenario.livingRoomProfile,
        DebugMockScenario.bedroomProfile
    ],
    activeProfileID: UUID? = nil,
    connectionState: ConnectionState = .disconnected,
    lastError: WebOSError? = nil,
    discoveredTVs: [DiscoveredTV] = [],
    isDiscoveringTVs: Bool = false
) -> WebOSStore {
    let store = WebOSStore()
    store.applyPreviewState(
        profiles: profiles,
        activeProfileID: activeProfileID ?? profiles.first?.id,
        connectionState: connectionState,
        tvState: DebugMockScenario.sampleTVState,
        lastError: lastError,
        discoveredTVs: discoveredTVs,
        isDiscoveringTVs: isDiscoveringTVs
    )
    return store
}

private extension View {
    @MainActor
    func tvManagerPreviewEnvironment(
        store: WebOSStore,
        scheme: ColorScheme = .dark,
        accent: AccentChoice = .neutral,
        increasedContrast: Bool = false,
        reduceTransparency: Bool = false,
        reduceMotion: Bool = false,
        layoutDirection: LayoutDirection = .leftToRight,
        dynamicTypeSize: DynamicTypeSize = .large
    ) -> some View {
        self
            .environment(store)
            .environment(AppSettingsStore.preview(AppSettings(accent: accent)))
            .environment(\.colorScheme, scheme)
            .environment(\.accentChoice, accent)
            .preferredColorScheme(scheme)
            .environment(\._colorSchemeContrast, increasedContrast ? .increased : .standard)
            .environment(\._accessibilityReduceTransparency, reduceTransparency)
            .environment(\._accessibilityReduceMotion, reduceMotion)
            .environment(\.layoutDirection, layoutDirection)
            .dynamicTypeSize(dynamicTypeSize)
            .compactHeightLayout()
    }
}

private let previewDiscoveredTVs: [DiscoveredTV] = [
    DiscoveredTV(id: "lg1", name: "Living Room TV", host: "192.168.1.42", port: 3001),
    DiscoveredTV(id: "lg2", name: "Bedroom TV")
]

private let previewFingerprint =
    "A1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90"

// MARK: - Populated root

#Preview(
    "TV Manager - Dark - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore())
}

#Preview(
    "TV Manager - Light - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore(), scheme: .light)
}

#Preview(
    "TV Manager - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore())
}

// MARK: - Empty

#Preview(
    "TV Manager - Empty - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore(profiles: []))
}

#Preview(
    "TV Manager - Empty - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore(profiles: []), scheme: .light)
}

// MARK: - Connection & pairing states

#Preview(
    "TV Manager - Connecting - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(connectionState: .connecting)
        )
}

#Preview(
    "TV Manager - Pairing Countdown - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(connectionState: .pairingPromptWaiting)
        )
}

#Preview(
    "TV Manager - Pairing Countdown - Compact",
    traits: .fixedLayout(width: 375, height: 667)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(connectionState: .pairingPromptWaiting)
        )
}

#Preview(
    "TV Manager - Reconnecting - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(
                connectionState: .reconnecting(attempt: 2, nextDelaySeconds: 4.0)
            )
        )
}

#Preview(
    "TV Manager - Failed - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(
                connectionState: .failed(.pairingTimedOut),
                lastError: .pairingTimedOut
            )
        )
}

#Preview(
    "TV Manager - Connected - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(connectionState: .connected)
        )
}

// MARK: - Bonjour scan

#Preview(
    "TV Manager - Scanning & Discovered - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(
                discoveredTVs: previewDiscoveredTVs,
                isDiscoveringTVs: true
            )
        )
}

#Preview(
    "TV Manager - Discovered Populated - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(
                discoveredTVs: previewDiscoveredTVs,
                isDiscoveringTVs: false
            ),
            scheme: .light
        )
}

// MARK: - Editor

#Preview(
    "TV Editor - Add Prefilled Valid - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    NavigationStack {
        ProfileEditorView(
            existingProfile: nil,
            prefill: DiscoveredTV(
                id: "lg1",
                name: "Living Room TV",
                host: "192.168.1.42",
                port: 3001
            ),
            defaultPrefersTLS: true
        )
    }
    .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore())
}

#Preview(
    "TV Editor - Add Invalid - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    NavigationStack {
        ProfileEditorView(
            existingProfile: nil,
            prefill: DiscoveredTV(
                id: "invalid",
                name: "Office TV",
                host: "8.8.8.8",
                port: 70000
            ),
            defaultPrefersTLS: true
        )
    }
    .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore())
}

#Preview(
    "TV Editor - Edit Existing TLS - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    NavigationStack {
        ProfileEditorView(
            existingProfile: DebugMockScenario.livingRoomProfile,
            prefill: nil,
            defaultPrefersTLS: true
        )
    }
    .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore(), scheme: .light)
}

// MARK: - Diagnostics

#Preview(
    "Diagnostics - Connected - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    NavigationStack {
        DiagnosticsContentView(
            snapshot: DiagnosticsSnapshot(
                endpointHost: "192.168.1.42",
                endpointPort: 3001,
                scheme: "wss",
                connectionState: .connected,
                lastErrorCode: nil,
                latencyMilliseconds: 42,
                reconnectAttempt: nil,
                certificateFingerprint: previewFingerprint
            ),
            isRefreshing: false,
            didCopy: false
        )
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
    }
    .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore())
}

#Preview(
    "Diagnostics - Failed - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    NavigationStack {
        DiagnosticsContentView(
            snapshot: DiagnosticsSnapshot(
                endpointHost: "192.168.1.55",
                endpointPort: 3000,
                scheme: "ws",
                connectionState: .failed(.pairingTimedOut),
                lastErrorCode: "pairingTimedOut",
                latencyMilliseconds: nil,
                reconnectAttempt: 2,
                certificateFingerprint: nil
            ),
            isRefreshing: false,
            didCopy: true
        )
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
    }
    .tvManagerPreviewEnvironment(store: makeTVManagerPreviewStore(), scheme: .light)
}

// MARK: - Accessibility, RTL, Dynamic Type

#Preview(
    "TV Manager - Accessibility - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(connectionState: .pairingPromptWaiting),
            increasedContrast: true,
            reduceTransparency: true,
            reduceMotion: true
        )
}

#Preview(
    "TV Manager - Accessibility - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(connectionState: .pairingPromptWaiting),
            scheme: .light,
            increasedContrast: true,
            reduceTransparency: true,
            reduceMotion: true
        )
}

#Preview(
    "TV Manager - RTL - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(
                discoveredTVs: previewDiscoveredTVs,
                isDiscoveringTVs: true
            ),
            layoutDirection: .rightToLeft
        )
}

#Preview(
    "TV Manager - AX5 - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .tvManagerPreviewEnvironment(
            store: makeTVManagerPreviewStore(connectionState: .pairingPromptWaiting),
            dynamicTypeSize: .accessibility5
        )
}

#Preview(
    "Diagnostics - AX5 - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    NavigationStack {
        DiagnosticsContentView(
            snapshot: DiagnosticsSnapshot(
                endpointHost: "192.168.1.42",
                endpointPort: 3001,
                scheme: "wss",
                connectionState: .connected,
                latencyMilliseconds: 42,
                certificateFingerprint: previewFingerprint
            )
        )
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
    }
    .tvManagerPreviewEnvironment(
        store: makeTVManagerPreviewStore(),
        dynamicTypeSize: .accessibility5
    )
}

#endif
