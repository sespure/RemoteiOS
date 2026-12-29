// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// Primary navigation tabs in display order. Remote is the default tab.
enum AppTab: String, CaseIterable, Hashable, Identifiable {
    case remote
    case touchpad
    case apps

    var id: String { rawValue }
}

/// Modal sheets presented from the shared shell header.
enum ShellSheet: String, Identifiable {
    case tvManager
    case settings

    var id: String { rawValue }
}

/// 3-tab floating Liquid Glass shell: shared backdrop, shared header bar,
/// and a system-styled `TabView` with per-tab minimize behavior.
///
/// The TabView keeps the default iOS 27 floating Liquid Glass tab bar; it is
/// intentionally not restyled or wrapped in glass. Each placeholder tab root
/// also applies its own `.tabBarMinimizeBehavior` so standalone previews and
/// the tab content passed into `Tab` carry the same audited rule.
struct RootShellView: View {
    @Environment(WebOSStore.self) private var store
    @Environment(AppSettingsStore.self) private var appSettings
    @State private var selectedTab: AppTab = .remote
    @State private var presentedSheet: ShellSheet?

    var body: some View {
        ZStack {
            RemoteiOSBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ShellHeaderBar(
                    onOpenTVManager: { presentedSheet = .tvManager },
                    onOpenSettings: { presentedSheet = .settings }
                )
                .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                .padding(.top, RemoteiOSSpacing.sm)
                .padding(.bottom, RemoteiOSSpacing.xs)

                TabView(selection: $selectedTab) {
                    Tab("Remote", systemImage: "av.remote", value: AppTab.remote) {
                        RemoteTabView(onOpenTVManager: { presentedSheet = .tvManager })
                            .tabBarMinimizeBehavior(.never)
                    }
                    Tab("Touchpad", systemImage: "hand.draw.fill", value: AppTab.touchpad) {
                        TouchpadTabView()
                            .tabBarMinimizeBehavior(.never)
                    }
                    Tab("Apps", systemImage: "square.grid.2x2.fill", value: AppTab.apps) {
                        AppsTabView()
                            .tabBarMinimizeBehavior(.onScrollDown)
                    }
                }
            }
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .tvManager:
                TVManagerSheet()
            case .settings:
                SettingsSheet()
            }
        }
        .preferredColorScheme(appSettings.appearance.colorScheme)
        .accentChoice(appSettings.accent)
        .hapticsEnabled(appSettings.hapticsEnabled)
        .compactHeightLayout()
        .onAppear {
            store.wakeOnLANRetries = appSettings.wolRetries
        }
        .onChange(of: appSettings.wolRetries) { _, newValue in
            store.wakeOnLANRetries = newValue
        }
    }
}
