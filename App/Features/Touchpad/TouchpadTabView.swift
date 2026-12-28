// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// M4 placeholder for the Touchpad tab. The pointer gesture surface,
/// coalescing bridge, quick-action strip, and accessible VoiceOver toolbar
/// arrive in Milestone 5; this screen stays intentionally static.
struct TouchpadTabView: View {
    @Environment(WebOSStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        ScrollView {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.lg) {
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    Text("Touchpad")
                        .font(RemoteiOSTypography.title)
                        .foregroundStyle(theme.colors.primaryText)
                        .accessibilityAddTraits(.isHeader)
                    Text("Swipe to move, tap to click, and scroll with two fingers on the TV screen.")
                        .font(RemoteiOSTypography.footnote)
                        .foregroundStyle(theme.colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let error = store.lastError {
                    ShellErrorCard(error: error)
                }

                placeholderSurface(theme: theme)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
            .padding(.top, RemoteiOSSpacing.sm)
            .padding(.bottom, RemoteiOSSpacing.xxxl)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .background {
            RemoteiOSBackdrop()
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("touchpadTabContent")
        .tabBarMinimizeBehavior(.never)
    }

    private func placeholderSurface(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            HStack(spacing: RemoteiOSSpacing.md) {
                Image(systemName: "rectangle.and.hand.point.up.left.fill")
                    .font(RemoteiOSTypography.title)
                    .foregroundStyle(theme.colors.secondaryText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    Text("Gesture Surface")
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                    Text("Placeholder")
                        .font(RemoteiOSTypography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.tertiaryText)
                }
            }
            Text("The pointer surface, quick-action strip, and accessible VoiceOver toolbar arrive in Milestone 5.")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading)
        .remoteCardSurface()
        .accessibilityElement(children: .combine)
    }
}
