// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// M4 placeholder for the Settings modal sheet. Shows static semantic cards
/// only; appearance, accent, haptics, touchpad tuning, Wake-on-LAN retries,
/// and persisted settings arrive in Milestone 5.
struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        NavigationStack {
            ZStack {
                RemoteiOSBackdrop()
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: RemoteiOSSpacing.xl) {
                        placeholderCard(theme: theme)
                        aboutSection(theme: theme)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                    .padding(.top, RemoteiOSSpacing.md)
                    .padding(.bottom, RemoteiOSSpacing.xxxl)
                }
                .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
                .accessibilityIdentifier("settingsContent")
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("settings.doneButton")
                }
            }
        }
    }

    // MARK: - Cards

    private func placeholderCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Image(systemName: "gearshape.fill")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .accessibilityHidden(true)
                Text("Placeholder")
                    .font(RemoteiOSTypography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.tertiaryText)
            }
            Text("Appearance, accent color, haptics, touchpad tuning, Wake-on-LAN retries, and more About details arrive in Milestone 5.")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface()
        .accessibilityElement(children: .combine)
    }

    private func aboutSection(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            ShellSectionHeader(title: "About")
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
                infoRow(
                    label: "Version",
                    value: WebOSClientModule.version,
                    theme: theme
                )
                Rectangle()
                    .fill(theme.colors.separator)
                    .frame(height: 1)
                    .accessibilityHidden(true)
                infoRow(
                    label: "License",
                    value: String(localized: "GNU AGPL-3.0-or-later"),
                    theme: theme
                )
                Rectangle()
                    .fill(theme.colors.separator)
                    .frame(height: 1)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    HStack(spacing: RemoteiOSSpacing.xs) {
                        Image(systemName: "lock.shield")
                            .font(RemoteiOSTypography.caption)
                            .foregroundStyle(theme.colors.secondaryText)
                            .accessibilityHidden(true)
                        Text("Privacy")
                            .font(RemoteiOSTypography.subheadline.weight(.semibold))
                            .foregroundStyle(theme.colors.primaryText)
                    }
                    Text("RemoteiOS talks directly to your TV on the local network. No accounts, analytics, tracking, or telemetry.")
                        .font(RemoteiOSTypography.footnote)
                        .foregroundStyle(theme.colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .remoteCardSurface()
            .accessibilityElement(children: .combine)
        }
    }

    private func infoRow(
        label: LocalizedStringKey,
        value: String,
        theme: RemoteiOSTheme
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.md) {
            Text(label)
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
            Spacer(minLength: RemoteiOSSpacing.sm)
            Text(verbatim: value)
                .font(RemoteiOSTypography.numericBody)
                .foregroundStyle(theme.colors.primaryText)
                .multilineTextAlignment(.trailing)
        }
    }
}
