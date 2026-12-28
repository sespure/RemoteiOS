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
