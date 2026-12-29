// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

#if DEBUG

import Foundation
import WebOSClient

/// Deterministic mock scenarios for previews and simulator UI tests.
/// Activated with the `-mockScenario <name>` launch argument (DEBUG only).
enum DebugMockScenario: String, CaseIterable {
    case empty
    case disconnected
    case connecting
    case pairing
    case connected
    case reconnecting
    case failed
    case waking

    static let launchArgument = "-mockScenario"

    static var isRequestedInProcessArguments: Bool {
        fromProcessArguments() != nil
    }

    static func fromProcessArguments(
        _ arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> DebugMockScenario? {
        guard let index = arguments.firstIndex(of: launchArgument),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return DebugMockScenario(rawValue: arguments[index + 1])
    }

    @MainActor
    func apply(to store: WebOSStore) {
        let profile = Self.livingRoomProfile
        let bedroom = Self.bedroomProfile
        switch self {
        case .empty:
            store.applyPreviewState(
                profiles: [],
                connectionState: .disconnected,
                tvState: TVState()
            )
        case .disconnected:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .disconnected,
                tvState: TVState()
            )
        case .connecting:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .connecting
            )
        case .pairing:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .pairingPromptWaiting
            )
        case .connected:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .connected,
                tvState: Self.sampleTVState
            )
        case .reconnecting:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .reconnecting(attempt: 2, nextDelaySeconds: 4.0),
                tvState: Self.sampleTVState
            )
        case .failed:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .failed(.pairingTimedOut),
                lastError: .pairingTimedOut
            )
        case .waking:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .disconnected,
                isWakingTV: true
            )
        }
    }

    // MARK: - Sample data

    static let livingRoomProfile = TVProfile(
        name: "Living Room OLED",
        host: "192.168.1.42",
        port: 3001,
        useTLS: true,
        macAddress: "AA:BB:CC:DD:EE:01"
    )

    static let bedroomProfile = TVProfile(
        name: "Bedroom TV",
        host: "192.168.1.55",
        port: 3000,
        useTLS: false,
        macAddress: nil
    )

    static let sampleTVState = TVState(
        volume: VolumeState(level: 22, isMuted: false),
        foregroundAppID: "netflix",
        powerState: .active,
        currentChannelNumber: "7",
        currentChannelName: "News",
        apps: [
            AppInfo(id: "netflix", title: "Netflix"),
            AppInfo(id: "youtube.leanback.v4", title: "YouTube"),
            AppInfo(id: "com.disney.disneyplus-prod", title: "Disney+"),
            AppInfo(id: "com.webos.app.primevideo", title: "Prime Video"),
            AppInfo(id: "com.apple.appletv", title: "Apple TV"),
            AppInfo(id: "com.webos.app.music", title: "Music")
        ],
        inputs: [
            InputInfo(id: "HDMI_1", label: "HDMI 1", appID: "com.webos.app.hdmi1", isConnected: true),
            InputInfo(id: "HDMI_2", label: "HDMI 2", appID: "com.webos.app.hdmi2", isConnected: false),
            InputInfo(id: "COMP_1", label: "Component", appID: "com.webos.app.component", isConnected: false)
        ]
    )
}

#endif
