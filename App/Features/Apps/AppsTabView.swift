// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// M4 placeholder for the Apps tab. Renders the `WebOSStore.tvState` snapshot
/// as static semantic cards (never glass) inside a scrollable list with soft
/// scroll edges and scroll-to-minimize tab bar behavior. Launching apps,
/// switching inputs, and search arrive in Milestone 5.
struct AppsTabView: View {
    @Environment(WebOSStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @State private var isRefreshing = false

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        ScrollView {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xl) {
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    Text("Apps")
                        .font(RemoteiOSTypography.title)
                        .foregroundStyle(theme.colors.primaryText)
                        .accessibilityAddTraits(.isHeader)
                    Text("Installed apps and HDMI inputs reported by the active TV.")
                        .font(RemoteiOSTypography.footnote)
                        .foregroundStyle(theme.colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let error = store.lastError {
                    ShellErrorCard(error: error)
                }

                refreshRow(theme: theme)
                appsSection(theme: theme)
                inputsSection(theme: theme)
                placeholderNote(theme: theme)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
            .padding(.top, RemoteiOSSpacing.sm)
            .padding(.bottom, RemoteiOSSpacing.huge)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .background {
            RemoteiOSBackdrop()
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("appsTabContent")
        .tabBarMinimizeBehavior(.onScrollDown)
    }

    private var isConnected: Bool {
        store.connectionState == .connected
    }

    // MARK: - Refresh action

    private func refreshRow(theme: RemoteiOSTheme) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            Button {
                Task {
                    isRefreshing = true
                    await store.refreshAppsAndInputs()
                    isRefreshing = false
                }
            } label: {
                ShellGlassActionLabel(
                    title: String(localized: "Refresh"),
                    systemImage: "arrow.clockwise",
                    theme: theme,
                    isLoading: isRefreshing
                )
            }
            .buttonStyle(.plain)
            .remoteHitTarget()
            .remoteGlass(.glassControl)
            .disabled(!isConnected || isRefreshing)
            .accessibilityLabel(Text("Refresh Apps and Inputs"))
            .accessibilityHint(Text("Reloads installed apps and HDMI inputs from the TV"))
            .accessibilityIdentifier("apps.refreshButton")
        }
    }

    // MARK: - Sections

    private func appsSection(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            ShellSectionHeader(title: "Apps")
            if store.tvState.apps.isEmpty {
                emptyCard(
                    title: "No apps loaded",
                    message: "Connect to your TV and refresh to see installed apps and inputs.",
                    systemImage: "app.fill",
                    theme: theme
                )
            } else {
                VStack(spacing: RemoteiOSSpacing.sm) {
                    ForEach(store.tvState.apps) { app in
                        appCard(app, theme: theme)
                    }
                }
            }
        }
    }

    private func inputsSection(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            ShellSectionHeader(title: "Inputs")
            if store.tvState.inputs.isEmpty {
                emptyCard(
                    title: "No inputs loaded",
                    message: "Connect to your TV and refresh to see installed apps and inputs.",
                    systemImage: "cable.connector",
                    theme: theme
                )
            } else {
                VStack(spacing: RemoteiOSSpacing.sm) {
                    ForEach(store.tvState.inputs) { input in
                        inputCard(input, theme: theme)
                    }
                }
            }
        }
    }

    // MARK: - Cards

    private func appCard(_ app: AppInfo, theme: RemoteiOSTheme) -> some View {
        let isForeground = store.tvState.foregroundAppID == app.id
        return HStack(alignment: .center, spacing: RemoteiOSSpacing.md) {
            Image(systemName: "app.fill")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.accentColor)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text(verbatim: app.title)
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if isForeground {
                    foregroundBadge(theme: theme)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: RemoteiOSSpacing.md)
        .accessibilityElement(children: .combine)
    }

    private func inputCard(_ input: InputInfo, theme: RemoteiOSTheme) -> some View {
        let isForeground = input.appID != nil && input.appID == store.tvState.foregroundAppID
        let connectionLabel: LocalizedStringKey = input.isConnected ? "Connected" : "Not connected"
        let connectionTint = input.isConnected ? theme.colors.success : theme.colors.tertiaryText
        return HStack(alignment: .center, spacing: RemoteiOSSpacing.md) {
            Image(systemName: "cable.connector")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.accentColor)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text(verbatim: input.label)
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                HStack(spacing: RemoteiOSSpacing.xs) {
                    Circle()
                        .fill(connectionTint)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(connectionLabel)
                        .font(RemoteiOSTypography.caption)
                        .foregroundStyle(theme.colors.secondaryText)
                }
                if isForeground {
                    foregroundBadge(theme: theme)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: RemoteiOSSpacing.md)
        .accessibilityElement(children: .combine)
    }

    private func foregroundBadge(theme: RemoteiOSTheme) -> some View {
        HStack(spacing: RemoteiOSSpacing.xs) {
            Image(systemName: "play.fill")
                .font(RemoteiOSTypography.caption)
                .accessibilityHidden(true)
            Text("Foreground")
                .font(RemoteiOSTypography.caption.weight(.semibold))
        }
        .foregroundStyle(theme.accentColor)
        .padding(.horizontal, RemoteiOSSpacing.sm)
        .padding(.vertical, RemoteiOSSpacing.xs)
        .background(theme.colors.elevatedFill, in: Capsule())
        .overlay {
            Capsule()
                .stroke(theme.accentColor.opacity(0.6), lineWidth: 1)
        }
    }

    private func emptyCard(
        title: LocalizedStringKey,
        message: LocalizedStringKey,
        systemImage: String,
        theme: RemoteiOSTheme
    ) -> some View {
        HStack(alignment: .top, spacing: RemoteiOSSpacing.md) {
            Image(systemName: systemImage)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.tertiaryText)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text(title)
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                Text(message)
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: RemoteiOSSpacing.md)
        .accessibilityElement(children: .combine)
    }

    private func placeholderNote(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            Text("Placeholder")
                .font(RemoteiOSTypography.caption.weight(.semibold))
                .foregroundStyle(theme.colors.tertiaryText)
            Text("App launching and input switching arrive in Milestone 5.")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: RemoteiOSSpacing.md)
    }
}
