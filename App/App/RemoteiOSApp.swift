// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

@main
struct RemoteiOSApp: App {
    @State private var store: WebOSStore
    @State private var appSettings: AppSettingsStore

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetAppState") {
            let defaults = UserDefaults.standard
            defaults.removeObject(forKey: "remoteios.tvProfiles")
            defaults.removeObject(forKey: "remoteios.activeTVProfileID")
            defaults.removeObject(forKey: "remoteios.appSettings")
        }
        #endif
        let store = WebOSStore()
        var appSettings = AppSettingsStore()
        #if DEBUG
        let debugAccessibility = DebugAccessibilityConfiguration.current
        if debugAccessibility.appearance != nil || debugAccessibility.accent != nil {
            var debugSettings = appSettings.settings
            if let appearance = debugAccessibility.appearance {
                debugSettings.appearance = appearance
            }
            if let accent = debugAccessibility.accent {
                debugSettings.accent = accent
            }
            appSettings = AppSettingsStore.preview(debugSettings)
        }
        if !DebugMockScenario.isRequestedInProcessArguments {
            store.setAutoReconnectEnabled(appSettings.autoReconnectToLastTV)
        }
        #else
        store.setAutoReconnectEnabled(appSettings.autoReconnectToLastTV)
        #endif
        _store = State(initialValue: store)
        _appSettings = State(initialValue: appSettings)
    }

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .environment(store)
                .environment(appSettings)
        }
    }
}

/// Root scene content that forwards app lifecycle and persisted auto-reconnect
/// preferences to `WebOSStore`.
private struct AppRootView: View {
    @Environment(WebOSStore.self) private var store
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        RootShellView()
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
                store.setAutoReconnectEnabled(appSettings.autoReconnectToLastTV)
                await store.autoReconnectIfNeeded()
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
            .onChange(of: appSettings.autoReconnectToLastTV) { _, newValue in
                #if DEBUG
                if DebugMockScenario.isRequestedInProcessArguments {
                    return
                }
                #endif
                store.setAutoReconnectEnabled(newValue)
                if newValue {
                    Task {
                        await store.autoReconnectIfNeeded()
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
