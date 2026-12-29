// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient
import WidgetKit

/// Shared top bar for the 3-tab shell: TV status pill, Power / Wake button,
/// and Settings button, grouped in exactly one `GlassCluster`.
///
/// Anti-misuse: every interactive control applies its own `.remoteGlass`
/// token directly to the `GlassCluster`; no other glass is nested here.
struct ShellHeaderBar: View {
    let onOpenTVManager: () -> Void
    let onOpenSettings: () -> Void

    @Environment(WebOSStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isDynamicIslandLimitedInWidth) private var isDynamicIslandLimitedInWidth

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                tvPill(theme: theme)
                Spacer(minLength: RemoteiOSSpacing.sm)
                powerButton(theme: theme)
                settingsButton(theme: theme)
            }
        }
    }

    // MARK: - TV pill (quick-switch dropdown menu + Manage TVs)

    private func tvPill(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus(connectionState: store.connectionState)
        let tvName = store.activeProfile?.name ?? String(localized: "No TV")
        let statusTint = status.tint(in: theme)

        return Menu {
            if !store.profiles.isEmpty {
                Section("Switch TV") {
                    ForEach(store.profiles) { profile in
                        Button {
                            Task {
                                await store.selectProfile(id: profile.id)
                            }
                        } label: {
                            if profile.id == store.activeProfile?.id {
                                Label(profile.name, systemImage: "checkmark")
                            } else {
                                Text(verbatim: profile.name)
                            }
                        }
                    }
                }
                Divider()
            }
            Button(action: onOpenTVManager) {
                Label("Manage TVs…", systemImage: "tv.and.mediabox")
            }
        } label: {
            HStack(spacing: RemoteiOSSpacing.sm) {
                ShellStatusIndicator(status: status, tint: statusTint)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: tvName)
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if !isDynamicIslandLimitedInWidth {
                        Text(status.label)
                            .font(RemoteiOSTypography.caption)
                            .foregroundStyle(statusTint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                Image(systemName: "chevron.down")
                    .font(RemoteiOSTypography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.tertiaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, RemoteiOSSpacing.md)
            .frame(minHeight: RemoteiOSLayout.minimumHitTarget, alignment: .leading)
            .contentShape(RemoteiOSShape.concentric)
            .remoteGlass(.glassControl)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(tvName), \(status.plainLabel)"))
        .accessibilityHint(Text("Opens a quick-switch menu for saved TVs and TV Manager"))
        .accessibilityIdentifier("shell.tvPill")
    }

    // MARK: - Power / Wake

    private var hasWakeMAC: Bool {
        guard let mac = store.activeProfile?.macAddress else { return false }
        return !mac.isEmpty
    }

    /// Red destructive tint while connected (Power Off), standby tint while a
    /// wake target is configured, and the neutral control tint otherwise. The
    /// action itself always follows the store state.
    private var powerGlassToken: GlassToken {
        if store.connectionState == .connected {
            return .glassTintedDestructive
        }
        if hasWakeMAC {
            return .glassTintedStandby
        }
        return .glassControl
    }

    private func powerButton(theme: RemoteiOSTheme) -> some View {
        let isConnected = store.connectionState == .connected
        let label = isConnected
            ? String(localized: "Power Off")
            : String(localized: "Wake TV")
        let hint = isConnected
            ? String(localized: "Turns off the TV")
            : String(localized: "Sends a Wake-on-LAN magic packet to the active TV")

        return Button {
            if store.connectionState == .connected {
                Task {
                    await store.sendCommand(.powerOff)
                }
            } else {
                Task {
                    await store.wakeTV()
                }
            }
        } label: {
            Group {
                if store.isWakingTV {
                    ProgressView()
                        .controlSize(.small)
                        .tint(theme.colors.primaryText)
                } else {
                    Image(systemName: "power")
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                }
            }
            .remoteHitTarget()
            .contentShape(Circle())
        }
        .buttonStyle(RemoteGlassButtonStyle(token: powerGlassToken, shape: Circle(), isEnabled: !store.isWakingTV))
        .contentShape(Circle())
        .disabled(store.isWakingTV)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityHint(Text(verbatim: hint))
        .accessibilityIdentifier("shell.powerButton")
    }

    // MARK: - Settings

    private func settingsButton(theme: RemoteiOSTheme) -> some View {
        Button(action: onOpenSettings) {
            Image(systemName: "gearshape.fill")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .remoteHitTarget()
                .contentShape(Circle())
        }
        .buttonStyle(RemoteGlassButtonStyle(token: .glassControl, shape: Circle()))
        .contentShape(Circle())
        .accessibilityLabel(Text("Settings"))
        .accessibilityHint(Text("Opens Settings"))
        .accessibilityIdentifier("shell.settingsButton")
    }
}
