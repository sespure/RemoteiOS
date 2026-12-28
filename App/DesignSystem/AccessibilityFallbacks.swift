// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI

/// Motion tokens honoring Reduce Motion.
///
/// Accessibility fallback ownership:
/// - Reduce Transparency is handled by `remoteGlass`, which swaps in opaque
///   semantic fills, a hairline border, and `.glassEffect(.identity)`.
/// - Increased Contrast is handled by `RemoteiOSTheme`, `remoteGlass`, and
///   `remoteCardSurface`, which strengthen labels, borders, and tints.
/// - Reduce Motion is handled here by `RemoteMotion`, `remoteAnimation`, and
///   `remoteTransition`, which disable decorative motion and use cross-fades.
enum RemoteMotion {
    /// Subtle snappy spring for standard state changes.
    static let standard: Animation = .snappy(duration: 0.28, extraBounce: 0.08)

    /// Faster snappy spring for small, immediate state changes.
    static let quick: Animation = .snappy(duration: 0.16, extraBounce: 0.04)

    static func animation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : standard
    }

    /// Subtle opacity and scale transition for entering or leaving content.
    @MainActor
    static let standardTransition: AnyTransition = .opacity.combined(
        with: .scale(scale: 0.98, anchor: .center)
    )

    /// Returns a cross-fade when Reduce Motion is enabled.
    @MainActor
    static func transition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : standardTransition
    }
}

/// Applies an animation unless Reduce Motion is enabled.
struct RemoteAnimationModifier<V: Equatable>: ViewModifier {
    let animation: Animation
    let value: V

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

/// Applies a transition, substituting a crisp cross-fade under Reduce Motion.
struct RemoteTransitionModifier: ViewModifier {
    let transition: AnyTransition

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transition(reduceMotion ? .opacity : transition)
    }
}

extension View {
    /// Animates changes to `value`, disabling the animation for Reduce Motion.
    func remoteAnimation<V: Equatable>(
        _ animation: Animation = RemoteMotion.standard,
        value: V
    ) -> some View {
        modifier(RemoteAnimationModifier(animation: animation, value: value))
    }

    /// Applies a transition that becomes an opacity cross-fade for Reduce Motion.
    func remoteTransition(
        _ transition: AnyTransition = RemoteMotion.standardTransition
    ) -> some View {
        modifier(RemoteTransitionModifier(transition: transition))
    }
}
