// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient
import WidgetKit

/// Shared top bar for the 3-tab shell: TV status pill, Power / Wake button,
/// and Settings button using a restrained blur material matching Settings (M4.13).
/// The TV pill smoothly morphs/expands in place into a quick-switch menu (M4.12).
struct ShellHeaderBar: View {
    let onOpenTVManager: () -> Void
    let onOpenSettings: () -> Void

    @Environment(WebOSStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isDynamicIslandLimitedInWidth) private var isDynamicIslandLimitedInWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var isSwitcherExpanded = false
    @Namespace private var switcherNamespace

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        ZStack(alignment: .topLeading) {
            if isSwitcherExpanded {
                // Invisible tap catcher covering the header area; main dismissal
                // backdrop is handled via overlay anchor expansion below.
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        collapseSwitcher()
                    }
            }

            HStack(spacing: RemoteiOSSpacing.sm) {
                tvSwitcherButton(theme: theme)
                Spacer(minLength: RemoteiOSSpacing.sm)
                powerButton(theme: theme)
                settingsButton(theme: theme)
            }
            .zIndex(1)
        }
        .overlay(alignment: .topLeading) {
            if isSwitcherExpanded {
                expandedTVSwitcher(theme: theme)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .scale(scale: 0.92, anchor: .topLeading).combined(with: .opacity)
                    )
                    .zIndex(10)
            }
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82),
            value: isSwitcherExpanded
        )
    }

    // MARK: - Blur material helper (M4.13)

    private func headerSurface<S: Shape>(shape: S, theme: RemoteiOSTheme) -> some View {
        let borderOpacity: Double = colorSchemeContrast == .increased ? 0.5 : (colorScheme == .dark ? 0.16 : 0.12)
        return Group {
            if reduceTransparency {
                shape.fill(theme.colors.cardFill)
            } else {
                shape.fill(.ultraThinMaterial)
            }
        }
        .overlay {
            shape.stroke(
                theme.colors.primaryText.opacity(borderOpacity),
                lineWidth: colorSchemeContrast == .increased ? 1.5 : 0.75
            )
        }
    }

    // MARK: - TV pill (M4.12 morphing quick-switch menu + Manage TVs)

    private func tvSwitcherButton(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus(connectionState: store.connectionState)
        let tvName = store.activeProfile?.name ?? String(localized: "No TV")
        let statusTint = status.tint(in: theme)
        let pillShape = RemoteiOSShape.concentric

        return Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82)) {
                isSwitcherExpanded.toggle()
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
                    .rotationEffect(.degrees(isSwitcherExpanded ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, RemoteiOSSpacing.md)
            .frame(minHeight: RemoteiOSLayout.minimumHitTarget, alignment: .leading)
            .background {
                headerSurface(shape: pillShape, theme: theme)
                    .matchedGeometryEffect(id: "tvSwitcherSurface", in: switcherNamespace)
            }
            .contentShape(pillShape)
        }
        .buttonStyle(.plain)
        .opacity(isSwitcherExpanded ? 0 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(tvName), \(status.plainLabel)"))
        .accessibilityHint(Text("Opens a quick-switch menu for saved TVs and TV Manager"))
        .accessibilityIdentifier("shell.tvPill")
    }

    private func expandedTVSwitcher(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus(connectionState: store.connectionState)
        let tvName = store.activeProfile?.name ?? String(localized: "No TV")
        let statusTint = status.tint(in: theme)
        let cardShape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                collapseSwitcher()
            } label: {
                HStack(spacing: RemoteiOSSpacing.sm) {
                    ShellStatusIndicator(status: status, tint: statusTint)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: tvName)
                            .font(RemoteiOSTypography.headline)
                            .foregroundStyle(theme.colors.primaryText)
                            .lineLimit(1)
                        if !isDynamicIslandLimitedInWidth {
                            Text(status.label)
                                .font(RemoteiOSTypography.caption)
                                .foregroundStyle(statusTint)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: RemoteiOSSpacing.sm)
                    Image(systemName: "chevron.up")
                        .font(RemoteiOSTypography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.tertiaryText)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, RemoteiOSSpacing.md)
                .frame(minHeight: RemoteiOSLayout.minimumHitTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(theme.colors.separator)
                .frame(height: 0.75)
                .padding(.horizontal, RemoteiOSSpacing.md)

            if !store.profiles.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Switch TV")
                        .font(RemoteiOSTypography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.tertiaryText)
                        .padding(.horizontal, RemoteiOSSpacing.md)
                        .padding(.top, RemoteiOSSpacing.sm)
                        .padding(.bottom, RemoteiOSSpacing.xs)

                    ForEach(store.profiles) { profile in
                        let isSelected = profile.id == store.activeProfile?.id
                        Button {
                            collapseSwitcher()
                            Task {
                                await store.selectProfile(id: profile.id)
                            }
                        } label: {
                            HStack(spacing: RemoteiOSSpacing.sm) {
                                Text(verbatim: profile.name)
                                    .font(RemoteiOSTypography.body)
                                    .foregroundStyle(theme.colors.primaryText)
                                    .lineLimit(1)
                                Spacer(minLength: RemoteiOSSpacing.sm)
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(RemoteiOSTypography.subheadline.weight(.semibold))
                                        .foregroundStyle(theme.accentColor)
                                        .accessibilityHidden(true)
                                }
                            }
                            .padding(.horizontal, RemoteiOSSpacing.md)
                            .frame(minHeight: RemoteiOSLayout.minimumHitTarget, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Rectangle()
                    .fill(theme.colors.separator)
                    .frame(height: 0.75)
                    .padding(.horizontal, RemoteiOSSpacing.md)
            }

            Button {
                collapseSwitcher()
                onOpenTVManager()
            } label: {
                HStack(spacing: RemoteiOSSpacing.sm) {
                    Image(systemName: "tv.and.mediabox")
                        .font(RemoteiOSTypography.subheadline.weight(.semibold))
                        .foregroundStyle(theme.accentColor)
                        .accessibilityHidden(true)
                    Text("Manage TVs…")
                        .font(RemoteiOSTypography.body.weight(.medium))
                        .foregroundStyle(theme.colors.primaryText)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, RemoteiOSSpacing.md)
                .frame(minHeight: RemoteiOSLayout.minimumHitTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("shell.tvPill.manageTVs")
        }
        .frame(width: 248, alignment: .leading)
        .background {
            headerSurface(shape: cardShape, theme: theme)
                .matchedGeometryEffect(id: "tvSwitcherSurface", in: switcherNamespace)
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.14), radius: 18, x: 0, y: 10)
        }
        .clipShape(cardShape)
    }

    private func collapseSwitcher() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.86)) {
            isSwitcherExpanded = false
        }
    }

    // MARK: - Power / Wake

    private var hasWakeMAC: Bool {
        guard let mac = store.activeProfile?.macAddress else { return false }
        return !mac.isEmpty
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
            if isSwitcherExpanded { collapseSwitcher() }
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
            .background {
                headerSurface(shape: Circle(), theme: theme)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(store.isWakingTV)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityHint(Text(verbatim: hint))
        .accessibilityIdentifier("shell.powerButton")
    }

    // MARK: - Settings

    private func settingsButton(theme: RemoteiOSTheme) -> some View {
        Button {
            if isSwitcherExpanded { collapseSwitcher() }
            onOpenSettings()
        } label: {
            Image(systemName: "gearshape.fill")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .remoteHitTarget()
                .background {
                    headerSurface(shape: Circle(), theme: theme)
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Settings"))
        .accessibilityHint(Text("Opens Settings"))
        .accessibilityIdentifier("shell.settingsButton")
    }
}
