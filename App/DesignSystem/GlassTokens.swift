// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI

/// Named Liquid Glass surface tokens.
enum GlassToken: String, CaseIterable, Sendable {
    case glassControl
    case glassPrimary
    case glassTintedDestructive
    case glassTintedStandby
    case glassClearOverlay
}

/// Groups adjacent Liquid Glass controls into one `GlassEffectContainer`.
///
/// Anti-misuse rule: use exactly one `GlassCluster` per logical control
/// cluster (for example the D-pad, the media transport row, or the
/// volume/channel block). Never nest `GlassCluster` values and never place a
/// `.remoteGlass` view inside another glass surface or nested
/// `.glassEffect`. `GlassEffectContainer` coordinates sampling and morphing
/// for its children; duplicate or nested containers break that coordination.
struct GlassCluster<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    init(
        spacing: CGFloat = RemoteiOSLayout.glassClusterSpacing,
        @ViewBuilder content: () -> Content
    ) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        GlassEffectContainer(spacing: spacing) {
            content
        }
    }
}

/// Applies a glass token together with its accessibility fallbacks.
///
/// The modifier reads the environment directly:
/// - Normal: `.glassEffect(theme.glass(token), in: shape)`, plus a crisp
///   border overlay for Increased Contrast.
/// - Reduce Transparency: an opaque semantic fill, a 1pt hairline (2pt for
///   Increased Contrast) border, and `.glassEffect(.identity, in: shape)`
///   so no translucent material is rendered.
/// Never nest glass effects inside this modifier.
struct RemoteGlassModifier<S: Shape>: ViewModifier {
    let token: GlassToken
    let shape: S

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accentChoice) private var accentChoice

    func body(content: Content) -> some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        let isIncreasedContrast = colorSchemeContrast == .increased

        if reduceTransparency {
            content
                .background(theme.opaqueGlassFill(token), in: shape)
                .overlay {
                    shape.stroke(
                        theme.glassBorderColor(token),
                        lineWidth: isIncreasedContrast ? 2 : 1
                    )
                }
                .glassEffect(.identity, in: shape)
        } else {
            content
                .glassEffect(theme.glass(token), in: shape)
                .overlay {
                    if isIncreasedContrast {
                        shape.stroke(
                            theme.glassBorderColor(token),
                            lineWidth: 2
                        )
                    }
                }
        }
    }
}

/// Grouped semantic surface for static informational content. Uses a solid
/// semantic fill rather than glass, clips to a concentric rectangle, and adds
/// an adaptive border that strengthens for Increased Contrast.
struct RemoteCardSurfaceModifier: ViewModifier {
    let padding: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice

    func body(content: Content) -> some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        let shape = RemoteiOSShape.card
        content
            .padding(padding)
            .background(theme.colors.cardFill, in: shape)
            .clipShape(shape)
            .overlay {
                shape.stroke(
                    theme.cardBorderColor,
                    lineWidth: colorSchemeContrast == .increased ? 2 : 1
                )
            }
    }
}

/// Glass button style that wraps a label in `.remoteGlass(_:in:)` and isolates
/// press highlights strictly to the pressed button.
///
/// For colored buttons (either an explicit `paintSpillColor` or an accented
/// token such as `.glassPrimary` / `.glassTintedDestructive` /
/// `.glassTintedStandby`), pressing reveals a same-color tint clipped to the
/// button's shape and, when `allowsPaintSpill` is true, a crisp inner
/// glint/rim clipped inside that same shape (never bleeding into adjacent
/// controls such as neighboring D-pad segments; `paintSpillScale` is retained
/// for API compatibility only).
///
/// State transitions between glass tokens crossfade smoothly without
/// animating layout. Honors Reduce Transparency (border and opacity feedback
/// without a translucent glow halo) and Reduce Motion (instant state changes
/// without scaling or tint animation). Never nest another `.glassEffect`
/// inside the button label.
struct RemoteGlassButtonStyle<S: Shape>: ButtonStyle {
    let token: GlassToken
    let shape: S
    var isEnabled: Bool = true
    var paintSpillColor: Color? = nil
    var paintSpillScale: CGFloat = 1.5
    var allowsPaintSpill: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        RemoteGlassButtonBody(
            configuration: configuration,
            token: token,
            shape: shape,
            isEnabled: isEnabled,
            paintSpillColor: paintSpillColor,
            paintSpillScale: paintSpillScale,
            allowsPaintSpill: allowsPaintSpill
        )
    }
}

extension RemoteGlassButtonStyle where S == ConcentricRectangle {
    init(
        token: GlassToken,
        isEnabled: Bool = true,
        paintSpillColor: Color? = nil,
        paintSpillScale: CGFloat = 1.5,
        allowsPaintSpill: Bool = true
    ) {
        self.init(
            token: token,
            shape: RemoteiOSShape.concentric,
            isEnabled: isEnabled,
            paintSpillColor: paintSpillColor,
            paintSpillScale: paintSpillScale,
            allowsPaintSpill: allowsPaintSpill
        )
    }
}

private struct RemoteGlassButtonBody<S: Shape>: View {
    let configuration: ButtonStyleConfiguration
    let token: GlassToken
    let shape: S
    let isEnabled: Bool
    let paintSpillColor: Color?
    let paintSpillScale: CGFloat
    let allowsPaintSpill: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.isEnabled) private var envIsEnabled

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        let isPressed = configuration.isPressed && isEnabled && envIsEnabled
        let isDark = theme.colorScheme == .dark

        // Press glow and paint-spill bleed remain disabled globally (M4.15);
        // keep crisp, strictly clipped per-button highlights for M5.39–M5.41/M5.48.
        // `paintSpillScale` is retained for API compatibility; glints never scale
        // outside the pressed button's shape.
        let _ = paintSpillScale
        let accentTint = theme.accentGradientColor(for: token) ?? paintSpillColor
        let pressColor = accentTint ?? theme.colors.primaryText
        let pressTint: Color? = {
            guard isPressed, !reduceTransparency else { return nil }
            if let accentTint {
                return accentTint.opacity(isDark ? 0.24 : 0.16)
            }
            return theme.colors.primaryText.opacity(isDark ? 0.12 : 0.08)
        }()
        let showsGlint = isPressed && allowsPaintSpill && !reduceTransparency
        let glintFill = pressColor.opacity(isDark ? 0.10 : 0.07)
        let glintRim = pressColor.opacity(isDark ? 0.45 : 0.32)

        configuration.label
            .remoteGlass(token, in: shape)
            .overlay {
                if let pressTint {
                    shape
                        .fill(pressTint)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if showsGlint {
                    ZStack {
                        shape
                            .fill(glintFill)
                            .clipShape(shape)
                        shape
                            .stroke(glintRim, lineWidth: 1.5)
                            .clipShape(shape)
                    }
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                if isPressed && reduceTransparency {
                    shape
                        .stroke(
                            theme.glassBorderColor(token),
                            lineWidth: colorSchemeContrast == .increased ? 2.5 : 1.5
                        )
                        .allowsHitTesting(false)
                }
            }
            .opacity(reduceTransparency && isPressed ? 0.85 : 1.0)
            .scaleEffect(isPressed && !reduceMotion ? 0.96 : 1.0)
            .animation(reduceMotion ? nil : RemoteMotion.quick, value: isPressed)
            .animation(
                reduceMotion ? nil : .smooth(duration: 0.24),
                value: token
            )
    }
}

extension View {
    /// Applies a named glass token in the default concentric shape.
    func remoteGlass(_ token: GlassToken) -> some View {
        modifier(RemoteGlassModifier(token: token, shape: RemoteiOSShape.concentric))
    }

    /// Applies a named glass token in a custom shape.
    func remoteGlass<S: Shape>(_ token: GlassToken, in shape: S) -> some View {
        modifier(RemoteGlassModifier(token: token, shape: shape))
    }

    /// Applies the grouped semantic surface used by static informational cards.
    func remoteCardSurface(padding: CGFloat = RemoteiOSLayout.cardPadding) -> some View {
        modifier(RemoteCardSurfaceModifier(padding: padding))
    }
}
