// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI

/// Spacing tokens on the strict 4pt layout grid.
enum RemoteiOSSpacing {
    static let grid: CGFloat = 4
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
    static let xxxl: CGFloat = 32
    static let huge: CGFloat = 40

    /// Snaps an arbitrary length to the nearest 4pt grid multiple.
    static func snapped(_ value: CGFloat) -> CGFloat {
        (value / grid).rounded() * grid
    }
}

/// Layout constants shared by the iPhone-only portrait interface.
enum RemoteiOSLayout {
    /// Minimum interactive width and height in points.
    static let minimumHitTarget: CGFloat = 44
    /// Viewports shorter than this threshold use compact vertical layouts.
    static let compactHeightThreshold: CGFloat = 750
    /// Baseline iPhone portrait viewport width.
    static let baselineWidth: CGFloat = 393
    /// Baseline iPhone portrait viewport height.
    static let baselineHeight: CGFloat = 852
    /// Standard horizontal screen margin.
    static let screenHorizontalPadding: CGFloat = 20
    /// Standard internal padding for static cards.
    static let cardPadding: CGFloat = 16
    /// Default spacing between glass controls inside one cluster.
    static let glassClusterSpacing: CGFloat = 8
}

/// Concentric shape tokens aligned to the device bezel and container radii.
///
/// Both shapes use `.concentric(minimum:)` so they keep a rounded, Apple TV
/// Remote-like silhouette even when no parent container supplies a corner
/// radius (for example a control floating directly over the backdrop). A
/// 22pt minimum turns 44pt-tall controls into capsules/circles, while cards use
/// a calmer 20pt minimum. Inside rounded containers the concentric radius
/// still adapts to the parent.
enum RemoteiOSShape {
    static var concentric: ConcentricRectangle {
        .rect(corners: .concentric(minimum: .fixed(22)), isUniform: true)
    }

    static var card: ConcentricRectangle {
        .rect(corners: .concentric(minimum: .fixed(20)), isUniform: true)
    }
}

/// Dynamic Type-safe SF Pro typography tokens.
enum RemoteiOSTypography {
    static let display: Font = .system(.largeTitle, design: .default, weight: .bold)
    static let title: Font = .system(.title, design: .default, weight: .semibold)
    static let headline: Font = .system(.headline, design: .default, weight: .semibold)
    static let body: Font = .system(.body, design: .default)
    static let callout: Font = .system(.callout, design: .default)
    static let subheadline: Font = .system(.subheadline, design: .default)
    static let footnote: Font = .system(.footnote, design: .default)
    static let caption: Font = .system(.caption, design: .default)

    static let numericBody: Font = numeric(.body, weight: .medium)
    static let numericTitle: Font = numeric(.title, weight: .semibold)
    static let numericCaption: Font = numeric(.caption, weight: .medium)

    /// Returns a Dynamic Type-safe SF Pro font with tabular digits.
    static func numeric(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .default, weight: weight).monospacedDigit()
    }
}

extension View {
    /// Enforces the 44x44pt minimum hit target and a rectangular hit shape.
    func remoteHitTarget() -> some View {
        frame(
            minWidth: RemoteiOSLayout.minimumHitTarget,
            minHeight: RemoteiOSLayout.minimumHitTarget
        )
        .contentShape(Rectangle())
    }
}
