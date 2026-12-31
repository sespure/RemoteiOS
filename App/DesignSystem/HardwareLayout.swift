// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI

private struct IsCompactHeightEnvironmentKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// `true` when the viewport is shorter than `RemoteiOSLayout.compactHeightThreshold`.
    var isCompactHeight: Bool {
        get { self[IsCompactHeightEnvironmentKey.self] }
        set { self[IsCompactHeightEnvironmentKey.self] = newValue }
    }
}

/// Observes the viewport height and publishes `isCompactHeight` to descendants.
private struct CompactHeightLayoutModifier: ViewModifier {
    @State private var measuredIsCompactHeight = false

    private var isCompactHeight: Bool {
        #if DEBUG
        if DebugAccessibilityConfiguration.current.forcesCompactHeight {
            return true
        }
        #endif
        return measuredIsCompactHeight
    }

    func body(content: Content) -> some View {
        content
            .environment(\.isCompactHeight, isCompactHeight)
            .onGeometryChange(for: Bool.self) { proxy in
                let height = proxy.size.height
                return height > 0 && height < RemoteiOSLayout.compactHeightThreshold
            } action: { newValue in
                if newValue != measuredIsCompactHeight {
                    measuredIsCompactHeight = newValue
                }
            }
    }
}

extension View {
    /// Injects `isCompactHeight` based on the measured viewport height (`< 750pt`).
    func compactHeightLayout() -> some View {
        modifier(CompactHeightLayoutModifier())
    }

    /// Keeps spatial hardware clusters (D-pad, numpad, media playback, color keys,
    /// touchpad axes) left-to-right even when the surrounding chrome is RTL.
    func hardwareClusterDirection() -> some View {
        environment(\.layoutDirection, .leftToRight)
    }

    /// Caps Dynamic Type growth for compact hardware glyphs while keeping full
    /// VoiceOver labels. Lists, sheets, and status text remain uncapped.
    func hardwareGlyphDynamicTypeCap() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// Combined LTR + capped Dynamic Type treatment for physical-layout hardware clusters.
    func hardwareClusterLayout() -> some View {
        hardwareClusterDirection()
            .hardwareGlyphDynamicTypeCap()
    }
}
