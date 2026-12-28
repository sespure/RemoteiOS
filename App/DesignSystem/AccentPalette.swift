// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import UIKit

/// User-selectable accent palette: neutral monochrome by default plus four
/// living-room-friendly optional accents.
enum AccentChoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case neutral
    case blue
    case violet
    case amber
    case green

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .neutral: "Neutral"
        case .blue: "Blue"
        case .violet: "Violet"
        case .amber: "Amber"
        case .green: "Green"
        }
    }

    private var lightHex: UInt32 {
        switch self {
        case .neutral: 0x3A404A
        case .blue: 0x1D63E0
        case .violet: 0x6D45D9
        case .amber: 0xA85600
        case .green: 0x157F4A
        }
    }

    private var darkHex: UInt32 {
        switch self {
        case .neutral: 0xC9D0DB
        case .blue: 0x6FA8FF
        case .violet: 0xB79CFF
        case .amber: 0xFFB65C
        case .green: 0x58D68D
        }
    }

    private var lightStrongHex: UInt32 {
        switch self {
        case .neutral: 0x171B22
        case .blue: 0x0F47B5
        case .violet: 0x4C2BB0
        case .amber: 0x7A3D00
        case .green: 0x0B5C33
        }
    }

    private var darkStrongHex: UInt32 {
        switch self {
        case .neutral: 0xFFFFFF
        case .blue: 0x9EC4FF
        case .violet: 0xD7C8FF
        case .amber: 0xFFD08A
        case .green: 0x8CEEB4
        }
    }

    /// Standard accent tint for the given appearance.
    func color(for colorScheme: ColorScheme) -> Color {
        Color(hex: colorScheme == .dark ? darkHex : lightHex)
    }

    /// Higher-contrast accent tint used when Increased Contrast is enabled.
    func strongColor(for colorScheme: ColorScheme) -> Color {
        Color(hex: colorScheme == .dark ? darkStrongHex : lightStrongHex)
    }

    /// Opaque accent-tinted surface used as the Reduce Transparency fallback
    /// for `glassPrimary`. Dark fills assume light primary text; light fills
    /// assume dark primary text.
    func opaquePrimaryFill(for colorScheme: ColorScheme, increasedContrast: Bool) -> Color {
        switch (colorScheme == .dark, increasedContrast) {
        case (true, false):
            switch self {
            case .neutral: return Color(hex: 0x262B34)
            case .blue: return Color(hex: 0x153A78)
            case .violet: return Color(hex: 0x3A277A)
            case .amber: return Color(hex: 0x5C3908)
            case .green: return Color(hex: 0x154D30)
            }
        case (true, true):
            switch self {
            case .neutral: return Color(hex: 0x1B1F27)
            case .blue: return Color(hex: 0x10326A)
            case .violet: return Color(hex: 0x2F1E68)
            case .amber: return Color(hex: 0x4C2E05)
            case .green: return Color(hex: 0x0F4128)
            }
        case (false, false):
            switch self {
            case .neutral: return Color(hex: 0xE8ECF2)
            case .blue: return Color(hex: 0xDCE8FF)
            case .violet: return Color(hex: 0xEAE2FF)
            case .amber: return Color(hex: 0xFFE8CC)
            case .green: return Color(hex: 0xDCF5E7)
            }
        case (false, true):
            switch self {
            case .neutral: return Color(hex: 0xDCE2EB)
            case .blue: return Color(hex: 0xC9DCFF)
            case .violet: return Color(hex: 0xDED1FF)
            case .amber: return Color(hex: 0xFFDDB0)
            case .green: return Color(hex: 0xC7EFD9)
            }
        }
    }
}

extension Color {
    /// Creates an sRGB color from a packed `0xRRGGBB` value.
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }

    /// Creates a color that resolves to `lightHex` or `darkHex` based on the
    /// active UIKit interface style.
    static func adaptive(lightHex: UInt32, darkHex: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? darkHex : lightHex
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1.0
            )
        })
    }

    /// Creates a color that resolves to the light or dark SwiftUI color based
    /// on the active UIKit interface style.
    static func adaptive(light: Color, dark: Color) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

private struct AccentChoiceEnvironmentKey: EnvironmentKey {
    static let defaultValue: AccentChoice = .neutral
}

extension EnvironmentValues {
    /// Active user-selected accent. Defaults to neutral monochrome.
    var accentChoice: AccentChoice {
        get { self[AccentChoiceEnvironmentKey.self] }
        set { self[AccentChoiceEnvironmentKey.self] = newValue }
    }
}

extension View {
    /// Injects the selected accent into the environment.
    func accentChoice(_ accent: AccentChoice) -> some View {
        environment(\.accentChoice, accent)
    }
}
