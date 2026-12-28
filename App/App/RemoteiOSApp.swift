// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

@main
struct RemoteiOSApp: App {
    @State private var store = WebOSStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootShellView()
                .environment(store)
                .task {
                    await store.bootstrap()
                }
                .onChange(of: scenePhase, initial: true) { _, newPhase in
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
