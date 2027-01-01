// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import SwiftUI
import WebOSClient
import WidgetKit

/// Shared top bar for the 3-tab shell: Liquid Glass TV switcher `Menu` (native
/// SwiftUI morphing pop-up that never shifts underlying layout; M4.17, M4.18),
/// Settings button, and Power / Wake button (swapped positions; M4.20).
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
        GlassCluster(spacing: RemoteiOSSpacing.sm) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                tvSwitcherMenu(theme: theme)
                Spacer(minLength: RemoteiOSSpacing.sm)
                settingsButton(theme: theme)
                powerButton(theme: theme)
            }
            .padding(.horizontal, RemoteiOSSpacing.xs)
            .background(.ultraThinMaterial, in: ConcentricRectangle(corners: .concentric(minimum: .fixed(22)), isUniform: true))
            .hardwareGlyphDynamicTypeCap()
        }
    }

    // MARK: - Native SwiftUI TV switcher Menu (M4.17, M4.18)

    private func tvSwitcherMenu(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus(connectionState: store.connectionState)
        let tvName = store.activeProfile?.name ?? String(localized: "No TV")
        let statusTint = status.tint(in: theme)
        let pillShape = RemoteiOSShape.concentric

        return Menu {
            if !store.profiles.isEmpty {
                Section("Switch TV") {
                    ForEach(store.profiles) { profile in
                        let isSelected = profile.id == store.activeProfile?.id
                        Button {
                            Task {
                                await store.selectProfile(id: profile.id)
                            }
                        } label: {
                            if isSelected {
                                Label {
                                    Text(verbatim: profile.name)
                                } icon: {
                                    Image(systemName: "checkmark")
                                }
                            } else {
                                Text(verbatim: profile.name)
                            }
                        }
                    }
                }

                Divider()
            }

            Button {
                onOpenTVManager()
            } label: {
                Label("Manage TVs…", systemImage: "tv.and.mediabox")
            }
            .accessibilityIdentifier("shell.tvPill.manageTVs")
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
            .padding(.horizontal, RemoteiOSSpacing.sm)
            .frame(minHeight: RemoteiOSLayout.minimumHitTarget, alignment: .leading)
            .contentShape(pillShape)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(tvName), \(status.plainLabel)"))
        .accessibilityHint(Text("Opens a quick-switch menu for saved TVs and TV Manager"))
        .accessibilityIdentifier("shell.tvPill")
    }

    // MARK: - Settings (M4.17, M4.20)

    private func settingsButton(theme: RemoteiOSTheme) -> some View {
        Button {
            onOpenSettings()
        } label: {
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

    // MARK: - Power / Wake (M4.17, M4.20)

    private var hasWakeMAC: Bool {
        guard let mac = store.activeProfile?.macAddress else { return false }
        return !mac.isEmpty
    }

    private func powerToken() -> GlassToken {
        if store.connectionState == .connected {
            return .glassTintedDestructive
        }
        if hasWakeMAC {
            return .glassTintedStandby
        }
        return .glassControl
    }

    private func powerIconTint(theme: RemoteiOSTheme) -> Color {
        if store.connectionState == .connected {
            return theme.colors.error
        }
        if hasWakeMAC {
            return theme.colors.standby
        }
        return theme.colors.primaryText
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
                        .foregroundStyle(powerIconTint(theme: theme))
                }
            }
            .remoteHitTarget()
            .contentShape(Circle())
        }
        .buttonStyle(RemoteGlassButtonStyle(token: powerToken(), shape: Circle(), isEnabled: !store.isWakingTV))
        .contentShape(Circle())
        .disabled(store.isWakingTV)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityHint(Text(verbatim: hint))
        .accessibilityIdentifier("shell.powerButton")
    }
}
