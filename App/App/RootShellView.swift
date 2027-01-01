// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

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
/// a system-styled `TabView` with per-tab minimize behavior, and a persistent
/// bottom error pill banner dismissed only by swipe (M4.16).
struct RootShellView: View {
    @Environment(WebOSStore.self) private var store
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedTab: AppTab = .remote
    @State private var presentedSheet: ShellSheet?

    var body: some View {
        ZStack(alignment: .bottom) {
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
                .zIndex(20)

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

            if let error = store.lastError, !store.isSilentForegroundReconnect {
                ShellErrorPillBanner(error: error) {
                    withAnimation(reduceMotion ? nil : RemoteMotion.quick) {
                        store.clearLastError()
                    }
                }
                .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                .padding(.bottom, 76)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .move(edge: .bottom).combined(with: .opacity)
                )
                .zIndex(30)
            }
        }
        .animation(reduceMotion ? nil : RemoteMotion.standard, value: store.lastError != nil)
        .onOpenURL(perform: handleHandoff)
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .tvManager:
                TVManagerSheet()
            case .settings:
                SettingsSheet()
            }
        }
        #if DEBUG
        .overlay(alignment: .topLeading) {
            if DebugAccessibilityConfiguration.current.exposesStateProbe {
                DebugAccessibilityStateProbe()
            }
        }
        #endif
        .preferredColorScheme(appSettings.appearance.colorScheme)
        .accentChoice(appSettings.accent)
        .hapticsEnabled(appSettings.hapticsEnabled)
        .compactHeightLayout()
        #if DEBUG
        .debugAccessibilityOverrides()
        #endif
        .onAppear {
            store.wakeOnLANRetries = appSettings.wolRetries
        }
        .onChange(of: appSettings.wolRetries) { _, newValue in
            store.wakeOnLANRetries = newValue
        }
    }

    private func handleHandoff(_ url: URL) {
        guard let route = AppHandoffRoute.parse(url) else { return }
        switch route {
        case .openRemote:
            selectedTab = .remote
        case .openTouchpad:
            selectedTab = .touchpad
        case .command(let action):
            selectedTab = .remote
            Task { @MainActor in
                await store.bootstrap()
                if store.connectionState != .connected {
                    await store.autoReconnectIfNeeded()
                }
                _ = await store.sendCommand(action.remoteCommand)
            }
        }
    }
}

extension AuthenticatedRemoteAction {
    var remoteCommand: RemoteCommand {
        switch self {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .ok: .ok
        case .back: .back
        case .home: .home
        case .menu: .menu
        case .info: .info
        case .volumeUp: .volumeUp
        case .volumeDown: .volumeDown
        case .channelUp: .channelUp
        case .channelDown: .channelDown
        case .play: .play
        case .pause: .pause
        case .stop: .stop
        case .screenOff: .screenOff
        case .screenOn: .screenOn
        }
    }
}
