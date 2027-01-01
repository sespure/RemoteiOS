// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import SwiftUI
import WebOSClient

/// Modal Settings sheet: appearance, accent palette, haptics, touchpad tuning,
/// connection and Wake-on-LAN preferences, remote controls, and About info.
/// All preferences are read from and written to `AppSettingsStore` in the
/// environment; no TV or Keychain secrets are displayed here.
struct SettingsSheet: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: appSettings.appearance.colorScheme ?? colorScheme,
            contrast: colorSchemeContrast,
            accent: appSettings.accent
        )
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()

                ScrollView(.vertical) {
                    VStack(
                        alignment: .leading,
                        spacing: SettingsMetrics.sectionSpacing(isCompactHeight: isCompactHeight)
                    ) {
                        SettingsAppearanceSection()
                        SettingsHapticsSection()
                        SettingsTouchpadSection()
                        SettingsConnectionSection()
                        SettingsPinnedAppsSection()
                        SettingsRemoteSection()
                        SettingsAboutSection()
                        SettingsResetSection()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                    .padding(.top, SettingsMetrics.sheetTopPadding(isCompactHeight: isCompactHeight))
                    .padding(.bottom, SettingsMetrics.sheetBottomPadding(isCompactHeight: isCompactHeight))
                    .containerRelativeFrame(.horizontal)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .scrollContentBackground(.hidden)
                .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
                .accessibilityIdentifier("settingsContent")
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("settings.doneButton")
                }
            }
        }
        .preferredColorScheme(appSettings.appearance.colorScheme)
        .accentChoice(appSettings.accent)
        .tint(theme.accentColor)
        #if DEBUG
        .debugAccessibilityOverrides()
        #endif
    }
}

#if DEBUG

#Preview("Settings - Dark", traits: .fixedLayout(width: 393, height: 852)) {
    let store = WebOSStore()
    let settings = AppSettingsStore.preview()
    return SettingsSheet()
        .environment(store)
        .environment(settings)
        .environment(\.colorScheme, .dark)
        .environment(\.accentChoice, .neutral)
        .environment(\.isCompactHeight, false)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.large)
}

#Preview("Settings - Light", traits: .fixedLayout(width: 393, height: 852)) {
    let store = WebOSStore()
    let settings = AppSettingsStore.preview()
    return SettingsSheet()
        .environment(store)
        .environment(settings)
        .environment(\.colorScheme, .light)
        .environment(\.accentChoice, .neutral)
        .environment(\.isCompactHeight, false)
        .preferredColorScheme(.light)
        .dynamicTypeSize(.large)
}

#Preview("Settings - Compact 375x667", traits: .fixedLayout(width: 375, height: 667)) {
    let store = WebOSStore()
    let settings = AppSettingsStore.preview()
    return SettingsSheet()
        .environment(store)
        .environment(settings)
        .environment(\.colorScheme, .dark)
        .environment(\.accentChoice, .neutral)
        .environment(\.isCompactHeight, true)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.large)
}

#Preview("Settings - Accessibility", traits: .fixedLayout(width: 393, height: 852)) {
    let store = WebOSStore()
    let settings = AppSettingsStore.preview()
    return SettingsSheet()
        .environment(store)
        .environment(settings)
        .environment(\.colorScheme, .dark)
        .environment(\.accentChoice, .neutral)
        .environment(\.isCompactHeight, false)
        .environment(\._colorSchemeContrast, .increased)
        .environment(\._accessibilityReduceTransparency, true)
        .environment(\._accessibilityReduceMotion, true)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.large)
}

#Preview("Settings - RTL", traits: .fixedLayout(width: 393, height: 852)) {
    let store = WebOSStore()
    let settings = AppSettingsStore.preview()
    return SettingsSheet()
        .environment(store)
        .environment(settings)
        .environment(\.colorScheme, .dark)
        .environment(\.accentChoice, .neutral)
        .environment(\.isCompactHeight, false)
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.large)
}

#Preview("Settings - AX5", traits: .fixedLayout(width: 393, height: 852)) {
    let store = WebOSStore()
    let settings = AppSettingsStore.preview()
    return SettingsSheet()
        .environment(store)
        .environment(settings)
        .environment(\.colorScheme, .dark)
        .environment(\.accentChoice, .neutral)
        .environment(\.isCompactHeight, false)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility5)
}

#Preview("Settings - Non-default", traits: .fixedLayout(width: 393, height: 852)) {
    let store = WebOSStore()
    let settings = AppSettingsStore.preview(
        AppSettings(
            appearance: .light,
            accent: .amber,
            hapticsEnabled: false,
            touchpadSensitivity: 1.6,
            invertTouchpadScroll: true,
            prefersTLSByDefault: false,
            autoReconnectToLastTV: false,
            wolRetries: 2,
            showScreenOffButton: false,
            pinnedAppTileCount: 4,
            pinnedAppIDs: ["netflix", "youtube.leanback.v4"]
        )
    )
    return SettingsSheet()
        .environment(store)
        .environment(settings)
        .environment(\.colorScheme, .light)
        .environment(\.accentChoice, .amber)
        .environment(\.isCompactHeight, false)
        .preferredColorScheme(.light)
        .dynamicTypeSize(.large)
}

#endif
