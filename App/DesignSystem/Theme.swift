// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI

/// Semantic colors tuned for dark living-room viewing and a fully supported
/// light appearance, with stronger variants for Increased Contrast.
struct RemoteiOSSemanticColors: Sendable, Equatable {
    let colorScheme: ColorScheme
    let contrast: ColorSchemeContrast

    init(colorScheme: ColorScheme, contrast: ColorSchemeContrast = .standard) {
        self.colorScheme = colorScheme
        self.contrast = contrast
    }

    private var isDark: Bool { colorScheme == .dark }
    private var isIncreased: Bool { contrast == .increased }

    var primaryText: Color {
        if isDark {
            return Color(hex: isIncreased ? 0xFFFFFF : 0xF4F6FA)
        }
        return Color(hex: isIncreased ? 0x000000 : 0x14171D)
    }

    var secondaryText: Color {
        if isDark {
            return Color(hex: isIncreased ? 0xDDE2EC : 0xC5CCD8)
        }
        return Color(hex: isIncreased ? 0x1C2027 : 0x3D4450)
    }

    var tertiaryText: Color {
        if isDark {
            return Color(hex: isIncreased ? 0xB5BDCC : 0x99A3B3)
        }
        return Color(hex: isIncreased ? 0x3A414D : 0x5A6372)
    }

    var cardFill: Color {
        if isDark {
            return Color(hex: isIncreased ? 0x0F1218 : 0x181C24)
        }
        return Color(hex: 0xFFFFFF)
    }

    var elevatedFill: Color {
        if isDark {
            return Color(hex: isIncreased ? 0x1C212B : 0x232833)
        }
        return Color(hex: isIncreased ? 0xE4E9F1 : 0xF0F3F8)
    }

    var separator: Color {
        let opacity: Double = isIncreased ? 0.42 : (isDark ? 0.14 : 0.12)
        return Color(hex: isDark ? 0xFFFFFF : 0x000000, opacity: opacity)
    }

    var success: Color {
        if isDark {
            return Color(hex: isIncreased ? 0x7CE8A8 : 0x45D483)
        }
        return Color(hex: isIncreased ? 0x0B5730 : 0x147A43)
    }

    var warning: Color {
        if isDark {
            return Color(hex: isIncreased ? 0xFFD778 : 0xF5BD4E)
        }
        return Color(hex: isIncreased ? 0x734200 : 0x9A5A00)
    }

    var error: Color {
        if isDark {
            return Color(hex: isIncreased ? 0xFF918B : 0xFF5F57)
        }
        return Color(hex: isIncreased ? 0x8F100C : 0xC4211B)
    }

    var standby: Color {
        if isDark {
            return Color(hex: isIncreased ? 0xFFC078 : 0xFF9F43)
        }
        return Color(hex: isIncreased ? 0x7D3D00 : 0xA85200)
    }
}

/// Visual theme composed from the active appearance, contrast, and accent.
struct RemoteiOSTheme: Sendable, Equatable {
    let colorScheme: ColorScheme
    let contrast: ColorSchemeContrast
    let accent: AccentChoice

    init(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast = .standard,
        accent: AccentChoice = .neutral
    ) {
        self.colorScheme = colorScheme
        self.contrast = contrast
        self.accent = accent
    }

    private var isDark: Bool { colorScheme == .dark }
    private var isIncreasedContrast: Bool { contrast == .increased }

    var colors: RemoteiOSSemanticColors {
        RemoteiOSSemanticColors(colorScheme: colorScheme, contrast: contrast)
    }

    /// Stronger accent tint when Increased Contrast is active.
    var accentColor: Color {
        if isIncreasedContrast {
            return accent.strongColor(for: colorScheme)
        }
        return accent.color(for: colorScheme)
    }

    var cardBorderColor: Color {
        let opacity: Double
        if isIncreasedContrast {
            opacity = isDark ? 0.55 : 0.48
        } else {
            opacity = isDark ? 0.14 : 0.10
        }
        return Color(hex: isDark ? 0xFFFFFF : 0x000000, opacity: opacity)
    }

    var backdropStyle: RemoteiOSBackdropStyle {
        RemoteiOSBackdropStyle(colorScheme: colorScheme, accent: accent)
    }

    /// Maps each named glass token to its Liquid Glass material.
    ///
    /// Tinted tokens use partial-alpha tints so the underlying Liquid Glass
    /// refraction stays visible and label contrast remains legible over both
    /// dark and light backdrops. Increased Contrast raises tint strength.
    func glass(_ token: GlassToken) -> Glass {
        let tintOpacity: Double = isIncreasedContrast ? 0.58 : 0.38
        switch token {
        case .glassControl:
            return .regular.interactive()
        case .glassPrimary:
            return .regular.tint(accentColor.opacity(tintOpacity)).interactive()
        case .glassTintedDestructive:
            return .regular.tint(colors.error.opacity(tintOpacity)).interactive()
        case .glassTintedStandby:
            return .regular.tint(colors.standby.opacity(tintOpacity)).interactive()
        case .glassClearOverlay:
            return .clear
        }
    }

    /// Opaque semantic fill used instead of translucent glass when Reduce
    /// Transparency is enabled. Dark fills assume light primary text and
    /// light fills assume dark primary text.
    func opaqueGlassFill(_ token: GlassToken) -> Color {
        switch token {
        case .glassControl:
            if isDark {
                return Color(hex: isIncreasedContrast ? 0x0E1116 : 0x242932)
            }
            return Color(hex: isIncreasedContrast ? 0xFFFFFF : 0xF1F4F8)
        case .glassPrimary:
            return accent.opaquePrimaryFill(
                for: colorScheme,
                increasedContrast: isIncreasedContrast
            )
        case .glassTintedDestructive:
            if isDark {
                return Color(hex: isIncreasedContrast ? 0x450D0D : 0x5C1414)
            }
            return Color(hex: isIncreasedContrast ? 0xFFD0CA : 0xFFE3DF)
        case .glassTintedStandby:
            if isDark {
                return Color(hex: isIncreasedContrast ? 0x442905 : 0x5A3708)
            }
            return Color(hex: isIncreasedContrast ? 0xFFDBAA : 0xFFE9C9)
        case .glassClearOverlay:
            if isDark {
                return Color(hex: isIncreasedContrast ? 0x0E1116 : 0x1E222B)
            }
            return Color(hex: isIncreasedContrast ? 0xFFFFFF : 0xF4F6FA)
        }
    }

    /// Adaptive hairline or contrast border matching a glass token.
    func glassBorderColor(_ token: GlassToken) -> Color {
        switch token {
        case .glassControl:
            let opacity: Double
            if isIncreasedContrast {
                opacity = isDark ? 0.62 : 0.50
            } else {
                opacity = isDark ? 0.20 : 0.14
            }
            return Color(hex: isDark ? 0xFFFFFF : 0x000000, opacity: opacity)
        case .glassPrimary:
            return accentColor.opacity(isIncreasedContrast ? 1.0 : 0.80)
        case .glassTintedDestructive:
            return colors.error.opacity(isIncreasedContrast ? 1.0 : 0.80)
        case .glassTintedStandby:
            return colors.standby.opacity(isIncreasedContrast ? 1.0 : 0.80)
        case .glassClearOverlay:
            let opacity: Double
            if isIncreasedContrast {
                opacity = isDark ? 0.68 : 0.55
            } else {
                opacity = isDark ? 0.26 : 0.18
            }
            return Color(hex: isDark ? 0xFFFFFF : 0x000000, opacity: opacity)
        }
    }
}

/// Plain data describing the backdrop gradient and glow for a theme.
struct RemoteiOSBackdropStyle: Equatable, Sendable {
    let gradientStopColors: [Color]
    let glowColor: Color

    init(gradientStopColors: [Color], glowColor: Color) {
        self.gradientStopColors = gradientStopColors
        self.glowColor = glowColor
    }

    init(colorScheme: ColorScheme, accent: AccentChoice) {
        if colorScheme == .dark {
            gradientStopColors = [
                Color(hex: 0x141925),
                Color(hex: 0x0D1017),
                Color(hex: 0x07090D)
            ]
            glowColor = accent.color(for: .dark).opacity(0.16)
        } else {
            gradientStopColors = [
                Color(hex: 0xF4F7FC),
                Color(hex: 0xEBF0F7),
                Color(hex: 0xE1E7F1)
            ]
            glowColor = accent.color(for: .light).opacity(0.10)
        }
    }
}

/// Full-bleed backdrop canvas: a subtle multi-stop vertical gradient with a
/// faint accent radial glow. Reads `colorScheme` and `accentChoice` from the
/// environment; callers apply `.ignoresSafeArea()`. Contains no glass.
struct RemoteiOSBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accentChoice) private var accentChoice

    var body: some View {
        let style = RemoteiOSBackdropStyle(colorScheme: colorScheme, accent: accentChoice)
        ZStack {
            LinearGradient(
                colors: style.gradientStopColors,
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [
                    style.glowColor,
                    style.glowColor.opacity(0)
                ],
                center: UnitPoint(x: 0.5, y: 0.18),
                startRadius: 0,
                endRadius: 420
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}
