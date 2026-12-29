// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI

#if DEBUG

// MARK: - Shared preview scaffolding

private struct PreviewCanvas<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ZStack {
            RemoteiOSBackdrop()
                .ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xl) {
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                .padding(.vertical, RemoteiOSSpacing.xl)
            }
        }
    }
}

private extension View {
    func previewAppearance(
        scheme: ColorScheme,
        accent: AccentChoice = .neutral
    ) -> some View {
        self
            .environment(\.colorScheme, scheme)
            .environment(\.accentChoice, accent)
            .preferredColorScheme(scheme)
    }
}

private struct PreviewSectionTitle: View {
    let title: LocalizedStringKey

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        let theme = RemoteiOSTheme(colorScheme: colorScheme, contrast: colorSchemeContrast)
        Text(title)
            .font(RemoteiOSTypography.title)
            .foregroundStyle(theme.colors.primaryText)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct AccessibilityFlagsText: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let theme = RemoteiOSTheme(colorScheme: colorScheme, contrast: colorSchemeContrast)
        let contrastLabel = colorSchemeContrast == .increased ? "Increased" : "Standard"
        let transparencyLabel = reduceTransparency ? "Reduced" : "Standard"
        let motionLabel = reduceMotion ? "Reduced" : "Standard"
        Text(
            verbatim: "Contrast: \(contrastLabel) | Transparency: \(transparencyLabel) | Motion: \(motionLabel)"
        )
        .font(RemoteiOSTypography.caption)
        .foregroundStyle(theme.colors.tertiaryText)
    }
}

// MARK: - Backdrop gallery

private struct BackdropGalleryView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        let theme = RemoteiOSTheme(colorScheme: colorScheme, contrast: colorSchemeContrast)
        PreviewCanvas {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text("Backdrop Gallery")
                    .font(RemoteiOSTypography.display)
                    .foregroundStyle(theme.colors.primaryText)
                Text("Pure solid black in dark mode and pure solid white in light mode, with no gradients or accent tint.")
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
            }
            ForEach(AccentChoice.allCases) { choice in
                ZStack(alignment: .bottomLeading) {
                    RemoteiOSBackdrop()
                        .environment(\.accentChoice, choice)
                    Text(choice.title)
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                        .padding(RemoteiOSSpacing.md)
                }
                .frame(height: 92)
                .clipShape(RemoteiOSShape.card)
                .overlay {
                    RemoteiOSShape.card.stroke(
                        theme.cardBorderColor,
                        lineWidth: colorSchemeContrast == .increased ? 2 : 1
                    )
                }
            }
        }
    }
}

// MARK: - Accent palette

private struct AccentPaletteRow: View {
    let choice: AccentChoice
    let colorScheme: ColorScheme
    let contrast: ColorSchemeContrast

    var body: some View {
        let theme = RemoteiOSTheme(colorScheme: colorScheme, contrast: contrast, accent: choice)
        HStack(spacing: RemoteiOSSpacing.md) {
            Circle()
                .fill(theme.accentColor)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text(choice.title)
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                HStack(spacing: RemoteiOSSpacing.xs) {
                    Capsule()
                        .fill(choice.color(for: colorScheme))
                        .frame(width: 24, height: 10)
                    Capsule()
                        .fill(choice.strongColor(for: colorScheme))
                        .frame(width: 24, height: 10)
                    Text("standard / strong")
                        .font(RemoteiOSTypography.caption)
                        .foregroundStyle(theme.colors.tertiaryText)
                }
            }
            Spacer(minLength: RemoteiOSSpacing.sm)
            Text("Accent")
                .font(RemoteiOSTypography.subheadline.weight(.semibold))
                .foregroundStyle(theme.accentColor)
        }
        .remoteCardSurface()
    }
}

private struct AccentPaletteSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            PreviewSectionTitle(title: "Accent Palette")
            ForEach(AccentChoice.allCases) { choice in
                AccentPaletteRow(
                    choice: choice,
                    colorScheme: colorScheme,
                    contrast: colorSchemeContrast
                )
            }
        }
    }
}

// MARK: - Glass tokens

private struct GlassTokenRow: View {
    let token: GlassToken
    let foregroundColor: Color

    var body: some View {
        Button {
        } label: {
            Text(label)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(foregroundColor)
                .padding(.horizontal, RemoteiOSSpacing.lg)
                .padding(.vertical, RemoteiOSSpacing.md)
                .frame(maxWidth: .infinity)
                .remoteHitTarget()
        }
        .buttonStyle(RemoteGlassButtonStyle(token: token))
    }

    private var label: String {
        switch token {
        case .glassControl:
            return "glassControl"
        case .glassPrimary:
            return "glassPrimary"
        case .glassTintedDestructive:
            return "glassTintedDestructive"
        case .glassTintedStandby:
            return "glassTintedStandby"
        case .glassClearOverlay:
            return "glassClearOverlay"
        }
    }
}

private struct GlassTokenSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            PreviewSectionTitle(title: "Glass Tokens")
            Text(
                verbatim: reduceTransparency
                    ? "Reduce Transparency: opaque fallback active (press to inspect border feedback)"
                    : "Liquid Glass active (press accented tokens to inspect same-color gradient)"
            )
            .font(RemoteiOSTypography.footnote)
            .foregroundStyle(theme.colors.secondaryText)
            GlassCluster {
                VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    ForEach(GlassToken.allCases, id: \.self) { token in
                        GlassTokenRow(
                            token: token,
                            foregroundColor: theme.colors.primaryText
                        )
                    }
                }
            }
        }
    }
}

// MARK: - Typography

private struct TypographySample: View {
    let label: String
    let sample: String
    let font: Font
    let labelColor: Color
    let textColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            Text(label)
                .font(RemoteiOSTypography.caption)
                .foregroundStyle(labelColor)
            Text(sample)
                .font(font)
                .foregroundStyle(textColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TypographySection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        let theme = RemoteiOSTheme(colorScheme: colorScheme, contrast: colorSchemeContrast)
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            PreviewSectionTitle(title: "Typography")
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.lg) {
                TypographySample(
                    label: "display",
                    sample: "Living Room",
                    font: RemoteiOSTypography.display,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.primaryText
                )
                TypographySample(
                    label: "title",
                    sample: "Remote",
                    font: RemoteiOSTypography.title,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.primaryText
                )
                TypographySample(
                    label: "headline",
                    sample: "Connected to Living Room TV",
                    font: RemoteiOSTypography.headline,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.primaryText
                )
                TypographySample(
                    label: "body",
                    sample: "Body text scales cleanly with Dynamic Type.",
                    font: RemoteiOSTypography.body,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.primaryText
                )
                TypographySample(
                    label: "callout",
                    sample: "Callout label",
                    font: RemoteiOSTypography.callout,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.primaryText
                )
                TypographySample(
                    label: "subheadline",
                    sample: "Subheadline label",
                    font: RemoteiOSTypography.subheadline,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.primaryText
                )
                TypographySample(
                    label: "footnote",
                    sample: "Footnote detail",
                    font: RemoteiOSTypography.footnote,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.secondaryText
                )
                TypographySample(
                    label: "caption",
                    sample: "Caption detail",
                    font: RemoteiOSTypography.caption,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.secondaryText
                )
                TypographySample(
                    label: "numericBody",
                    sample: "Volume 42",
                    font: RemoteiOSTypography.numericBody,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.primaryText
                )
                TypographySample(
                    label: "numericTitle",
                    sample: "Channel 12",
                    font: RemoteiOSTypography.numericTitle,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.primaryText
                )
                TypographySample(
                    label: "numericCaption",
                    sample: "192.168.1.24:3001",
                    font: RemoteiOSTypography.numericCaption,
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.secondaryText
                )
                TypographySample(
                    label: "numeric(.callout, weight: .bold)",
                    sample: "-12.5 dB",
                    font: RemoteiOSTypography.numeric(.callout, weight: .bold),
                    labelColor: theme.colors.tertiaryText,
                    textColor: theme.colors.primaryText
                )
            }
        }
    }
}

// MARK: - Static cards

private struct SemanticSwatch: View {
    let label: String
    let color: Color
    let textColor: Color

    var body: some View {
        HStack(spacing: RemoteiOSSpacing.xs) {
            Circle()
                .fill(color)
                .frame(width: 12, height: 12)
            Text(label)
                .font(RemoteiOSTypography.footnote)
                .foregroundStyle(textColor)
        }
    }
}

private struct StaticCardsSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        let theme = RemoteiOSTheme(colorScheme: colorScheme, contrast: colorSchemeContrast)
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            PreviewSectionTitle(title: "Static Cards")

            VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
                Text("Living Room TV")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                Text("Connected - 192.168.1.24:3001")
                    .font(RemoteiOSTypography.numericCaption)
                    .foregroundStyle(theme.colors.secondaryText)
                Rectangle()
                    .fill(theme.colors.separator)
                    .frame(height: 1)
                HStack(spacing: RemoteiOSSpacing.sm) {
                    Circle()
                        .fill(theme.colors.success)
                        .frame(width: 10, height: 10)
                    Text("Ready")
                        .font(RemoteiOSTypography.body)
                        .foregroundStyle(theme.colors.primaryText)
                    Spacer(minLength: RemoteiOSSpacing.sm)
                    Text("Signal 100%")
                        .font(RemoteiOSTypography.numericBody)
                        .foregroundStyle(theme.colors.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .remoteCardSurface()

            VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
                Text("Semantic Status Colors")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                LazyVGrid(
                    columns: [
                        GridItem(
                            .adaptive(minimum: 104),
                            spacing: RemoteiOSSpacing.sm,
                            alignment: .leading
                        )
                    ],
                    alignment: .leading,
                    spacing: RemoteiOSSpacing.sm
                ) {
                    SemanticSwatch(
                        label: "Success",
                        color: theme.colors.success,
                        textColor: theme.colors.primaryText
                    )
                    SemanticSwatch(
                        label: "Warning",
                        color: theme.colors.warning,
                        textColor: theme.colors.primaryText
                    )
                    SemanticSwatch(
                        label: "Error",
                        color: theme.colors.error,
                        textColor: theme.colors.primaryText
                    )
                    SemanticSwatch(
                        label: "Standby",
                        color: theme.colors.standby,
                        textColor: theme.colors.primaryText
                    )
                    SemanticSwatch(
                        label: "Separator",
                        color: theme.colors.separator,
                        textColor: theme.colors.primaryText
                    )
                }
                Text("Primary text")
                    .font(RemoteiOSTypography.body)
                    .foregroundStyle(theme.colors.primaryText)
                Text("Secondary text")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                Text("Tertiary text")
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.tertiaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .remoteCardSurface()

            HStack(spacing: RemoteiOSSpacing.md) {
                Button {
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.title3)
                        .foregroundStyle(theme.colors.primaryText)
                        .remoteHitTarget()
                }
                .buttonStyle(.plain)
                Text("Icon-only buttons enforce a 44x44pt hit target.")
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .remoteCardSurface()
        }
    }
}

// MARK: - Motion and haptics

private struct MotionDemoSection: View {
    @State private var isActive = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            PreviewSectionTitle(title: "Motion & Haptics")
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
                Text(verbatim: "Reduce Motion: \(reduceMotion ? "On" : "Off")")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                Button {
                    isActive.toggle()
                } label: {
                    Text("Toggle State")
                        .font(RemoteiOSTypography.headline)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accentColor)
                .remoteHitTarget()
                if isActive {
                    Text("Detail revealed with a subtle transition, or a cross-fade when Reduce Motion is enabled.")
                        .font(RemoteiOSTypography.body)
                        .foregroundStyle(theme.colors.secondaryText)
                        .remoteTransition()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .remoteCardSurface()
            .remoteAnimation(RemoteMotion.standard, value: isActive)
            .remoteSensoryFeedback(.selection, trigger: isActive)
        }
    }
}

// MARK: - Full overview

private struct DesignSystemOverviewView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        let theme = RemoteiOSTheme(colorScheme: colorScheme, contrast: colorSchemeContrast)
        PreviewCanvas {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text("RemoteiOS Design System")
                    .font(RemoteiOSTypography.display)
                    .foregroundStyle(theme.colors.primaryText)
                Text("Tokens, glass, typography, semantic surfaces, motion, and haptics.")
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
                AccessibilityFlagsText()
            }
            AccentPaletteSection()
            GlassTokenSection()
            TypographySection()
            StaticCardsSection()
            MotionDemoSection()
        }
    }
}

// MARK: - Previews

#Preview(
    "Design System - Dark - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    DesignSystemOverviewView()
        .previewAppearance(scheme: .dark)
}

#Preview(
    "Design System - Light - 393x852",
    traits: .fixedLayout(width: 393, height: 852)
) {
    DesignSystemOverviewView()
        .previewAppearance(scheme: .light)
}

#Preview(
    "Design System - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    DesignSystemOverviewView()
        .previewAppearance(scheme: .dark)
}

#Preview(
    "Design System - Dark - Large 440x956",
    traits: .fixedLayout(width: 440, height: 956)
) {
    DesignSystemOverviewView()
        .previewAppearance(scheme: .dark)
}

#Preview(
    "Backdrop Gallery - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    BackdropGalleryView()
        .previewAppearance(scheme: .dark)
}

#Preview(
    "Backdrop Gallery - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    BackdropGalleryView()
        .previewAppearance(scheme: .light)
}

#Preview(
    "Accent Palette - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        AccentPaletteSection()
    }
    .previewAppearance(scheme: .dark)
}

#Preview(
    "Accent Palette - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        AccentPaletteSection()
    }
    .previewAppearance(scheme: .light)
}

#Preview(
    "Glass Tokens - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        GlassTokenSection()
    }
    .previewAppearance(scheme: .dark)
}

#Preview(
    "Glass Tokens - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        GlassTokenSection()
    }
    .previewAppearance(scheme: .light)
}

#Preview(
    "Typography - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        TypographySection()
    }
    .previewAppearance(scheme: .dark)
}

#Preview(
    "Typography - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        TypographySection()
    }
    .previewAppearance(scheme: .light)
}

#Preview(
    "Static Cards - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        StaticCardsSection()
    }
    .previewAppearance(scheme: .dark)
}

#Preview(
    "Static Cards - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        StaticCardsSection()
    }
    .previewAppearance(scheme: .light)
}

// In the iOS 27 SDK, `colorSchemeContrast`, `accessibilityReduceTransparency`,
// and `accessibilityReduceMotion` are read-only `EnvironmentValues`. Their
// underscored writable entry points back those public values and let these
// previews drive every accessibility state directly.

#Preview(
    "Accessibility - Increased Contrast - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    DesignSystemOverviewView()
        .previewAppearance(scheme: .dark)
        .environment(\._colorSchemeContrast, .increased)
}

#Preview(
    "Accessibility - Reduce Transparency - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        GlassTokenSection()
        StaticCardsSection()
    }
    .previewAppearance(scheme: .dark)
    .environment(\._accessibilityReduceTransparency, true)
}

#Preview(
    "Accessibility - Reduce Transparency - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        GlassTokenSection()
        StaticCardsSection()
    }
    .previewAppearance(scheme: .light)
    .environment(\._accessibilityReduceTransparency, true)
}

#Preview(
    "Accessibility - Reduce Motion - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    PreviewCanvas {
        MotionDemoSection()
        GlassTokenSection()
    }
    .previewAppearance(scheme: .dark)
    .environment(\._accessibilityReduceMotion, true)
}

#Preview(
    "Accessibility - Combined Fallbacks - Light",
    traits: .fixedLayout(width: 393, height: 852)
) {
    DesignSystemOverviewView()
        .previewAppearance(scheme: .light)
        .environment(\._colorSchemeContrast, .increased)
        .environment(\._accessibilityReduceTransparency, true)
        .environment(\._accessibilityReduceMotion, true)
}

#endif
