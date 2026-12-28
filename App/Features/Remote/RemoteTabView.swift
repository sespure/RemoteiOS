// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// M4 placeholder for the Remote tab. Full D-pad, media, keypad, volume, and
/// channel controls arrive in Milestone 5; this screen demonstrates the shell
/// status card, error surface, and primary glass call-to-action states.
struct RemoteTabView: View {
    let onOpenTVManager: () -> Void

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
                    Text("Remote")
                        .font(RemoteiOSTypography.title)
                        .foregroundStyle(theme.colors.primaryText)
                        .accessibilityAddTraits(.isHeader)
                    Text("D-pad, media, keypad, volume, and channel controls arrive in Milestone 5.")
                        .font(RemoteiOSTypography.footnote)
                        .foregroundStyle(theme.colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let profile = store.activeProfile {
                    statusCard(for: profile, theme: theme)
                } else {
                    emptyStateCard(theme: theme)
                }

                if let error = store.lastError {
                    ShellErrorCard(error: error)
                }

                actions(theme: theme)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
            .padding(.top, RemoteiOSSpacing.sm)
            .padding(.bottom, RemoteiOSSpacing.xxxl)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .background {
            // TabView pages are hosted with an opaque system background; each
            // tab paints the shared backdrop itself so the gradient continues
            // seamlessly behind the floating tab bar.
            RemoteiOSBackdrop()
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("remoteTabContent")
        .tabBarMinimizeBehavior(.never)
    }

    // MARK: - Status cards

    private func statusCard(for profile: TVProfile, theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus(connectionState: store.connectionState)
        let statusTint = status.tint(in: theme)
        return VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            Text("Active TV")
                .font(RemoteiOSTypography.caption.weight(.semibold))
                .foregroundStyle(theme.colors.tertiaryText)
            Text(verbatim: profile.name)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(verbatim: "\(profile.host):\(profile.port)")
                .font(RemoteiOSTypography.numericBody)
                .foregroundStyle(theme.colors.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Rectangle()
                .fill(theme.colors.separator)
                .frame(height: 1)
                .accessibilityHidden(true)
            HStack(spacing: RemoteiOSSpacing.sm) {
                ShellStatusIndicator(status: status, tint: statusTint)
                Text(status.label)
                    .font(RemoteiOSTypography.subheadline.weight(.semibold))
                    .foregroundStyle(statusTint)
                Spacer(minLength: RemoteiOSSpacing.sm)
                Text(verbatim: profile.useTLS ? "wss" : "ws")
                    .font(RemoteiOSTypography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.secondaryText)
                    .padding(.horizontal, RemoteiOSSpacing.sm)
                    .padding(.vertical, RemoteiOSSpacing.xs)
                    .background(theme.colors.elevatedFill, in: Capsule())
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
                Text("No TV configured")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
            }
            Text("Add your LG webOS TV in TV Manager to get started.")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface()
        .accessibilityElement(children: .combine)
    }

    // MARK: - Actions

    private var hasWakeMAC: Bool {
        guard let mac = store.activeProfile?.macAddress else { return false }
        return !mac.isEmpty
    }

    private var stateNote: LocalizedStringKey {
        switch store.connectionState {
        case .connected:
            return "Remote controls are coming in Milestone 5."
        case .connecting:
            return "Connecting to the TV. Controls unlock once the session is ready."
        case .pairingPromptWaiting:
            return "Accept the pairing prompt on your TV to finish connecting."
        case .reconnecting:
            return "Reconnecting to the TV. Controls return once the session is restored."
        case .failed:
            return "The connection failed. Review the error above and try again."
        case .disconnected:
            return "Connect to the TV to prepare for remote controls."
        }
    }

    @ViewBuilder
    private func actions(theme: RemoteiOSTheme) -> some View {
        if store.activeProfile == nil {
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                Button(action: onOpenTVManager) {
                    ShellGlassActionLabel(
                        title: String(localized: "Add TV"),
                        systemImage: "plus",
                        theme: theme
                    )
                }
                .buttonStyle(.plain)
                .remoteHitTarget()
                .remoteGlass(.glassPrimary)
                .accessibilityHint(Text("Opens TV Manager"))
                .accessibilityIdentifier("remote.addTVButton")
            }
        } else {
            switch store.connectionState {
            case .disconnected, .failed:
                GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    connectButton(theme: theme)
                    if hasWakeMAC {
                        wakeButton(theme: theme)
                    }
                }
            case .connected, .connecting, .pairingPromptWaiting, .reconnecting:
                Text(stateNote)
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func connectButton(theme: RemoteiOSTheme) -> some View {
        Button {
            Task {
                await store.connect()
            }
        } label: {
            ShellGlassActionLabel(
                title: String(localized: "Connect"),
                systemImage: "wifi",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassPrimary)
        .accessibilityHint(Text("Connects to the active TV"))
        .accessibilityIdentifier("remote.connectButton")
    }

    private func wakeButton(theme: RemoteiOSTheme) -> some View {
        Button {
            Task {
                await store.wakeTV()
            }
        } label: {
            ShellGlassActionLabel(
                title: String(localized: "Wake TV"),
                systemImage: "dot.radiowaves.left.and.right",
                theme: theme,
                isLoading: store.isWakingTV
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassTintedStandby)
        .disabled(store.isWakingTV)
        .accessibilityHint(Text("Sends a Wake-on-LAN magic packet to the active TV"))
        .accessibilityIdentifier("remote.wakeButton")
    }
}
