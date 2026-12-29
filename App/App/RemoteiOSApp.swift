// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

@main
struct RemoteiOSApp: App {
    @State private var store: WebOSStore
    @State private var appSettings: AppSettingsStore
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetAppState") {
            let defaults = UserDefaults.standard
            defaults.removeObject(forKey: "remoteios.tvProfiles")
            defaults.removeObject(forKey: "remoteios.activeTVProfileID")
            defaults.removeObject(forKey: "remoteios.appSettings")
        }
        #endif
        _store = State(initialValue: WebOSStore())
        _appSettings = State(initialValue: AppSettingsStore())
    }

    var body: some Scene {
        WindowGroup {
            RootShellView()
                .environment(store)
                .environment(appSettings)
                .task {
                    #if DEBUG
                    if let scenario = DebugMockScenario.fromProcessArguments() {
                        await MainActor.run {
                            scenario.apply(to: store)
                        }
                        return
                    }
                    #endif
                    await store.bootstrap()
                }
                .onChange(of: scenePhase, initial: true) { _, newPhase in
                    #if DEBUG
                    if DebugMockScenario.isRequestedInProcessArguments {
                        return
                    }
                    #endif
                    let lifecycleState = Self.lifecycleState(for: newPhase)
                    Task {
                        await store.handleLifecycleChange(lifecycleState)
                    }
                }
        }
    }

    /// Maps SwiftUI scene phases onto `WebOSStore.LifecycleState`.
    /// The store disconnects on background and reconnects on foreground, so
    /// the app never calls `shutdown()` for background transitions.
    private static func lifecycleState(for phase: ScenePhase) -> WebOSStore.LifecycleState {
        switch phase {
        case .active:
            return .active
        case .inactive:
            return .inactive
        case .background:
            return .background
        @unknown default:
            return .inactive
        }
    }
}
