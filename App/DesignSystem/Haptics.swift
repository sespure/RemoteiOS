// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import QuartzCore
import SwiftUI
import UIKit

/// Impact weight for SwiftUI sensory feedback.
enum RemoteHapticWeight: Sendable, Equatable {
    case light
    case medium
    case heavy

    fileprivate var sensoryFeedbackWeight: SensoryFeedback.Weight {
        switch self {
        case .light: .light
        case .medium: .medium
        case .heavy: .heavy
        }
    }
}

/// Semantic haptic events mapped to SwiftUI `SensoryFeedback`.
enum RemoteHapticFeedback: Sendable, Equatable {
    case press
    case selection
    case release
    case success
    case error
    case impact(weight: RemoteHapticWeight = .light, intensity: Double = 1.0)

    var sensoryFeedback: SensoryFeedback {
        switch self {
        case .press:
            return .press(.button)
        case .selection:
            return .selection
        case .release:
            return .release(.slider)
        case .success:
            return .success
        case .error:
            return .error
        case .impact(let weight, let intensity):
            return .impact(weight: weight.sensoryFeedbackWeight, intensity: intensity)
        }
    }
}

private struct HapticsEnabledEnvironmentKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

extension EnvironmentValues {
    /// Whether haptic feedback is enabled. Defaults to on.
    var hapticsEnabled: Bool {
        get { self[HapticsEnabledEnvironmentKey.self] }
        set { self[HapticsEnabledEnvironmentKey.self] = newValue }
    }
}

extension View {
    /// Enables or disables all `remoteSensoryFeedback` responses below this view.
    func hapticsEnabled(_ enabled: Bool) -> some View {
        environment(\.hapticsEnabled, enabled)
    }
}

/// Emits SwiftUI sensory feedback when `trigger` changes, respecting the
/// `hapticsEnabled` environment value and an optional change condition.
struct RemoteSensoryFeedbackModifier<T: Equatable>: ViewModifier {
    let feedback: RemoteHapticFeedback
    let trigger: T
    let condition: (T, T) -> Bool

    @Environment(\.hapticsEnabled) private var hapticsEnabled

    /// Pure emission decision shared by the modifier and unit tests.
    nonisolated static func shouldEmit(
        isEnabled: Bool,
        oldValue: T,
        newValue: T,
        condition: (T, T) -> Bool
    ) -> Bool {
        isEnabled && condition(oldValue, newValue)
    }

    func body(content: Content) -> some View {
        content.sensoryFeedback(trigger: trigger) { oldValue, newValue in
            guard Self.shouldEmit(
                isEnabled: hapticsEnabled,
                oldValue: oldValue,
                newValue: newValue,
                condition: condition
            ) else {
                return nil
            }
            return feedback.sensoryFeedback
        }
    }
}

extension View {
    /// Emits sensory feedback for a semantic haptic event when `trigger` changes.
    func remoteSensoryFeedback<T: Equatable>(
        _ feedback: RemoteHapticFeedback,
        trigger: T,
        condition: @escaping (T, T) -> Bool = { _, _ in true }
    ) -> some View {
        modifier(
            RemoteSensoryFeedbackModifier(
                feedback: feedback,
                trigger: trigger,
                condition: condition
            )
        )
    }
}

/// Low-latency, reusable UIKit feedback engine for 30-60 Hz touchpad streams.
///
/// Generators are created lazily and reused until `end()` releases them,
/// avoiding per-tick allocation latency. Move ticks are throttled so they are
/// never closer than `minimumTickInterval`, measured with the injected `clock`
/// so tests can drive time deterministically.
@MainActor
final class TouchpadHapticEngine {
    private let minimumTickInterval: TimeInterval
    private let clock: @MainActor () -> TimeInterval
    private var lastMoveTickTime: TimeInterval?

    private var moveGenerator: UIImpactFeedbackGenerator?
    private var selectionGenerator: UISelectionFeedbackGenerator?
    private var releaseGenerator: UIImpactFeedbackGenerator?

    /// Number of move ticks accepted by the throttle. Read-only test seam.
    private(set) var emittedMoveTickCount: Int = 0

    /// Number of click cues emitted. Read-only test seam.
    private(set) var emittedClickCount: Int = 0

    /// Number of release cues emitted. Read-only test seam.
    private(set) var emittedReleaseCount: Int = 0

    /// Enables or suppresses feedback. Disabling ends prepared generators.
    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            if isEnabled {
                prepare()
            } else {
                end()
            }
        }
    }

    init(
        minimumTickInterval: TimeInterval = 0.045,
        isEnabled: Bool = true,
        clock: @escaping @MainActor () -> TimeInterval = { CACurrentMediaTime() }
    ) {
        self.minimumTickInterval = max(0, minimumTickInterval)
        self.isEnabled = isEnabled
        self.clock = clock
    }

    /// Warms up the reusable generators ahead of tactile interaction.
    func prepare() {
        guard isEnabled else { return }
        moveFeedbackGenerator().prepare()
        selectionFeedbackGenerator().prepare()
        releaseFeedbackGenerator().prepare()
    }

    /// Plays a throttled touchpad movement tick.
    func playMoveTick(intensity: CGFloat = 0.35) {
        guard isEnabled else { return }
        let now = clock()
        if let lastTick = lastMoveTickTime, now - lastTick < minimumTickInterval {
            return
        }
        lastMoveTickTime = now
        emittedMoveTickCount += 1
        let generator = moveFeedbackGenerator()
        generator.prepare()
        generator.impactOccurred(intensity: min(max(intensity, 0), 1))
    }

    /// Plays the tap-click selection cue.
    func playClick() {
        guard isEnabled else { return }
        emittedClickCount += 1
        let generator = selectionFeedbackGenerator()
        generator.prepare()
        generator.selectionChanged()
    }

    /// Plays the subtle release cue at the end of a gesture or slider drag.
    func playRelease() {
        guard isEnabled else { return }
        emittedReleaseCount += 1
        let generator = releaseFeedbackGenerator()
        generator.prepare()
        generator.impactOccurred(intensity: 0.55)
    }

    /// Releases the UIKit generators and clears throttle state.
    func end() {
        moveGenerator = nil
        selectionGenerator = nil
        releaseGenerator = nil
        lastMoveTickTime = nil
    }

    private func moveFeedbackGenerator() -> UIImpactFeedbackGenerator {
        if let moveGenerator {
            return moveGenerator
        }
        let generator = UIImpactFeedbackGenerator(style: .light)
        moveGenerator = generator
        return generator
    }

    private func selectionFeedbackGenerator() -> UISelectionFeedbackGenerator {
        if let selectionGenerator {
            return selectionGenerator
        }
        let generator = UISelectionFeedbackGenerator()
        selectionGenerator = generator
        return generator
    }

    private func releaseFeedbackGenerator() -> UIImpactFeedbackGenerator {
        if let releaseGenerator {
            return releaseGenerator
        }
        let generator = UIImpactFeedbackGenerator(style: .soft)
        releaseGenerator = generator
        return generator
    }
}
