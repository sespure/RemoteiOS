// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// M4 placeholder for the TV Manager modal sheet. Lists saved profiles from
/// `WebOSStore` using static semantic cards (no glass). Adding, editing,
/// pairing, Bonjour scan, and privacy-safe diagnostics arrive in Milestone 5.
struct TVManagerSheet: View {
    @Environment(WebOSStore.self) private var store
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
                        if store.profiles.isEmpty {
                            emptyStateCard(theme: theme)
                        } else {
                            VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
                                ShellSectionHeader(title: "Saved TVs")
                                VStack(spacing: RemoteiOSSpacing.sm) {
                                    ForEach(store.profiles) { profile in
                                        profileCard(
                                            profile,
                                            isActive: profile.id == store.activeProfile?.id,
                                            theme: theme
                                        )
                                    }
                                }
                            }
                        }

                        placeholderNote(theme: theme)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                    .padding(.top, RemoteiOSSpacing.md)
                    .padding(.bottom, RemoteiOSSpacing.xxxl)
                }
                .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
                .accessibilityIdentifier("tvManagerContent")
            }
            .navigationTitle("TV Manager")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("tvManager.doneButton")
                }
            }
        }
    }

    // MARK: - Cards

    private func profileCard(
        _ profile: TVProfile,
        isActive: Bool,
        theme: RemoteiOSTheme
    ) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.sm) {
                Text(verbatim: profile.name)
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: RemoteiOSSpacing.sm)
                if isActive {
                    Text("Active")
                        .font(RemoteiOSTypography.caption.weight(.semibold))
                        .foregroundStyle(theme.accentColor)
                        .padding(.horizontal, RemoteiOSSpacing.sm)
                        .padding(.vertical, RemoteiOSSpacing.xs)
                        .background(theme.colors.elevatedFill, in: Capsule())
                        .overlay {
                            Capsule()
                                .stroke(theme.accentColor.opacity(0.6), lineWidth: 1)
                        }
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.sm) {
                Text(verbatim: "\(profile.host):\(profile.port)")
                    .font(RemoteiOSTypography.numericBody)
                    .foregroundStyle(theme.colors.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: RemoteiOSSpacing.sm)
                Text(verbatim: profile.useTLS ? "wss" : "ws")
                    .font(RemoteiOSTypography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.secondaryText)
                    .padding(.horizontal, RemoteiOSSpacing.sm)
                    .padding(.vertical, RemoteiOSSpacing.xs)
                    .background(theme.colors.elevatedFill, in: Capsule())
            }

            if let mac = profile.macAddress, !mac.isEmpty {
                HStack(spacing: RemoteiOSSpacing.xs) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(RemoteiOSTypography.caption)
                        .foregroundStyle(theme.colors.secondaryText)
                        .accessibilityHidden(true)
                    Text("Wake-on-LAN")
                        .font(RemoteiOSTypography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.secondaryText)
                    Text(verbatim: mac)
                        .font(RemoteiOSTypography.numericCaption)
                        .foregroundStyle(theme.colors.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface()
        .accessibilityElement(children: .combine)
    }

    private func emptyStateCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Image(systemName: "tv")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .accessibilityHidden(true)
                Text("No TVs saved")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
            }
            Text("Add your LG webOS TV to get started.")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface()
        .accessibilityElement(children: .combine)
    }

    private func placeholderNote(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            Text("Placeholder")
                .font(RemoteiOSTypography.caption.weight(.semibold))
                .foregroundStyle(theme.colors.tertiaryText)
            Text("Adding, editing, pairing, Bonjour scan, and diagnostics arrive in Milestone 5.")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: RemoteiOSSpacing.md)
    }
}
