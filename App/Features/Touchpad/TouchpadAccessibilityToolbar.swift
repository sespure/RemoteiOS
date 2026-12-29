// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// Always-visible VoiceOver-friendly fallback controls for the Touchpad tab.
/// Two non-nested `GlassCluster`s (directional + utility) wrap into two rows
/// when the viewport is too narrow for a single row, keeping all seven 44pt
/// targets reachable at compact heights and accessibility text sizes.
struct TouchpadAccessibilityToolbar: View {
    let isConnected: Bool
    let onMoveUp: @MainActor () -> Void
    let onMoveDown: @MainActor () -> Void
    let onMoveLeft: @MainActor () -> Void
    let onMoveRight: @MainActor () -> Void
    let onClick: @MainActor () -> Void
    let onBack: @MainActor () -> Void
    let onHome: @MainActor () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(alignment: .leading, spacing: isCompactHeight ? RemoteiOSSpacing.xs : RemoteiOSSpacing.sm) {
            Text("Accessible Controls")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("touchpad.toolbarHeader")

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: RemoteiOSSpacing.md) {
                    directionalCluster
                    utilityCluster
                }
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
                    directionalCluster
                    utilityCluster
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var directionalCluster: some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            TouchpadActionButton(
                systemImage: "arrow.up",
                token: .glassControl,
                label: "Move Up",
                hint: "Moves the pointer up",
                identifier: "touchpad.moveUp",
                isEnabled: isConnected,
                action: onMoveUp
            )
            TouchpadActionButton(
                systemImage: "arrow.down",
                token: .glassControl,
                label: "Move Down",
                hint: "Moves the pointer down",
                identifier: "touchpad.moveDown",
                isEnabled: isConnected,
                action: onMoveDown
            )
            TouchpadActionButton(
                systemImage: "arrow.left",
                token: .glassControl,
                label: "Move Left",
                hint: "Moves the pointer left",
                identifier: "touchpad.moveLeft",
                isEnabled: isConnected,
                action: onMoveLeft
            )
            TouchpadActionButton(
                systemImage: "arrow.right",
                token: .glassControl,
                label: "Move Right",
                hint: "Moves the pointer right",
                identifier: "touchpad.moveRight",
                isEnabled: isConnected,
                action: onMoveRight
            )
            TouchpadActionButton(
                systemImage: "hand.tap.fill",
                token: .glassPrimary,
                label: "Click",
                hint: "Clicks at the pointer position",
                identifier: "touchpad.click",
                isEnabled: isConnected,
                action: onClick
            )
        }
        .hardwareClusterLayout()
    }

    private var utilityCluster: some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            TouchpadActionButton(
                systemImage: "chevron.backward",
                token: .glassControl,
                label: "Back",
                hint: "Goes back on the TV",
                identifier: "touchpad.back",
                isEnabled: isConnected,
                action: onBack
            )
            TouchpadActionButton(
                systemImage: "house.fill",
                token: .glassControl,
                label: "Home",
                hint: "Opens the TV home screen",
                identifier: "touchpad.home",
                isEnabled: isConnected,
                action: onHome
            )
        }
        .hardwareGlyphDynamicTypeCap()
    }
}
