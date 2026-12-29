// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

#if DEBUG

import SwiftUI
import WebOSClient

// Preview environment helper. `WebOSStore()` is inert until `bootstrap()` is
// called, so previews never start observation tasks or network connections.
private extension View {
    @MainActor
    func shellPreview(
        scheme: ColorScheme,
        accent: AccentChoice = .neutral,
        increasedContrast: Bool = false,
        reduceTransparency: Bool = false,
        reduceMotion: Bool = false
    ) -> some View {
        let settingsStore = AppSettingsStore.preview(AppSettings(accent: accent))
        return self
            .environment(WebOSStore())
            .environment(settingsStore)
            .environment(\.colorScheme, scheme)
            .environment(\.accentChoice, accent)
            .preferredColorScheme(scheme)
            .environment(\._colorSchemeContrast, increasedContrast ? .increased : .standard)
            .environment(\._accessibilityReduceTransparency, reduceTransparency)
            .environment(\._accessibilityReduceMotion, reduceMotion)
    }
}

/// Canvas for previewing a single tab screen over the shared backdrop.
private struct TabPreviewCanvas<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ZStack {
            RemoteiOSBackdrop()
                .ignoresSafeArea()
            content
        }
    }
}

// MARK: - Shell previews

#Preview(
    "Shell - Dark - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    RootShellView()
        .shellPreview(scheme: .dark)
}

#Preview(
    "Shell - Light - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    RootShellView()
        .shellPreview(scheme: .light)
}

#Preview(
    "Shell - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    RootShellView()
        .shellPreview(scheme: .dark)
}

#Preview(
    "Shell - Light - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    RootShellView()
        .shellPreview(scheme: .light)
}

#Preview(
    "Shell - Dark - Large 440x956",
    traits: .fixedLayout(width: 440, height: 956)
) {
    RootShellView()
        .shellPreview(scheme: .dark)
}

#Preview(
    "Shell - Light - Large 440x956",
    traits: .fixedLayout(width: 440, height: 956)
) {
    RootShellView()
        .shellPreview(scheme: .light)
}

#Preview(
    "Shell - Accessibility - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    RootShellView()
        .shellPreview(
            scheme: .dark,
            increasedContrast: true,
            reduceTransparency: true,
            reduceMotion: true
        )
}

#Preview(
    "Shell - Accessibility - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    RootShellView()
        .shellPreview(
            scheme: .light,
            increasedContrast: true,
            reduceTransparency: true,
            reduceMotion: true
        )
}

#Preview(
    "Shell - Amber Accent - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    RootShellView()
        .shellPreview(scheme: .dark, accent: .amber)
}

// MARK: - Tab placeholder previews

#Preview(
    "Remote Tab - Dark - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TabPreviewCanvas {
        RemoteTabView(onOpenTVManager: {})
    }
    .shellPreview(scheme: .dark)
}

#Preview(
    "Remote Tab - Light - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TabPreviewCanvas {
        RemoteTabView(onOpenTVManager: {})
    }
    .shellPreview(scheme: .light)
}

#Preview(
    "Remote Tab - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    TabPreviewCanvas {
        RemoteTabView(onOpenTVManager: {})
    }
    .shellPreview(scheme: .dark)
}

#Preview(
    "Touchpad Tab - Dark - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TabPreviewCanvas {
        TouchpadTabView()
    }
    .shellPreview(scheme: .dark)
}

#Preview(
    "Touchpad Tab - Light - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TabPreviewCanvas {
        TouchpadTabView()
    }
    .shellPreview(scheme: .light)
}

#Preview(
    "Apps Tab - Dark - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TabPreviewCanvas {
        AppsTabView()
    }
    .shellPreview(scheme: .dark)
}

#Preview(
    "Apps Tab - Light - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TabPreviewCanvas {
        AppsTabView()
    }
    .shellPreview(scheme: .light)
}

#Preview(
    "Apps Tab - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    TabPreviewCanvas {
        AppsTabView()
    }
    .shellPreview(scheme: .dark)
}

// MARK: - Sheet previews

#Preview(
    "TV Manager - Dark - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .shellPreview(scheme: .dark)
}

#Preview(
    "TV Manager - Light - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    TVManagerSheet()
        .shellPreview(scheme: .light)
}

#Preview(
    "TV Manager - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    TVManagerSheet()
        .shellPreview(scheme: .dark)
}

#Preview(
    "Settings - Dark - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    SettingsSheet()
        .shellPreview(scheme: .dark)
}

#Preview(
    "Settings - Light - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    SettingsSheet()
        .shellPreview(scheme: .light)
}

#Preview(
    "Settings - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    SettingsSheet()
        .shellPreview(scheme: .dark)
}

#endif
