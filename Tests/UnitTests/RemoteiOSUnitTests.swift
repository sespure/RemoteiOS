// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import CoreGraphics
import Foundation
import Testing
import WebOSClient
@testable import RemoteiOS

@Test func appLinksWebOSClient() {
    #expect(WebOSClientModule.version == "0.1.0")
}

@Suite("Remote vertical slider interaction")
struct RemoteVerticalSliderInteractionTests {
    @Test func distinguishesTapsFromDragsAtThreshold() {
        #expect(RemoteVerticalSliderInteraction.dragThreshold == 6)
        #expect(!RemoteVerticalSliderInteraction.isDrag(translation: .zero))
        #expect(!RemoteVerticalSliderInteraction.isDrag(translation: CGSize(width: 3, height: 3)))
        #expect(!RemoteVerticalSliderInteraction.isDrag(translation: CGSize(width: 0, height: 5.9)))
        #expect(RemoteVerticalSliderInteraction.isDrag(translation: CGSize(width: 6, height: 0)))
        #expect(RemoteVerticalSliderInteraction.isDrag(translation: CGSize(width: 0, height: -6)))
        #expect(RemoteVerticalSliderInteraction.isDrag(translation: CGSize(width: 5, height: 5)))
    }

    @Test func classifiesUpperAndLowerHalfTaps() {
        #expect(RemoteVerticalSliderInteraction.tapStep(locationY: 0, trackHeight: 240) == 1)
        #expect(RemoteVerticalSliderInteraction.tapStep(locationY: 119, trackHeight: 240) == 1)
        // The exact midpoint counts as the lower half.
        #expect(RemoteVerticalSliderInteraction.tapStep(locationY: 120, trackHeight: 240) == -1)
        #expect(RemoteVerticalSliderInteraction.tapStep(locationY: 239, trackHeight: 240) == -1)
    }
}

@Suite("Touchpad haptic engine")
@MainActor
struct TouchpadHapticEngineTests {
    @Test func throttlesMoveTicksWithInjectedClock() {
        var now: TimeInterval = 0
        let engine = TouchpadHapticEngine(
            minimumTickInterval: 0.045,
            clock: { now }
        )

        engine.playMoveTick()
        #expect(engine.emittedMoveTickCount == 1)

        // Below the 45 ms interval: suppressed.
        now = 0.044
        engine.playMoveTick()
        #expect(engine.emittedMoveTickCount == 1)

        // At the interval boundary: accepted.
        now = 0.045
        engine.playMoveTick()
        #expect(engine.emittedMoveTickCount == 2)

        // Still within 45 ms of the accepted tick: suppressed.
        now = 0.089
        engine.playMoveTick()
        #expect(engine.emittedMoveTickCount == 2)

        // Second interval elapsed: accepted again.
        now = 0.090
        engine.playMoveTick()
        #expect(engine.emittedMoveTickCount == 3)
    }

    @Test func disabledEngineSuppressesAllCuesAndReenablingRestoresThem() {
        var now: TimeInterval = 0
        let engine = TouchpadHapticEngine(
            minimumTickInterval: 0.045,
            isEnabled: false,
            clock: { now }
        )

        engine.prepare()
        engine.playMoveTick()
        engine.playClick()
        engine.playRelease()
        #expect(engine.emittedMoveTickCount == 0)
        #expect(engine.emittedClickCount == 0)
        #expect(engine.emittedReleaseCount == 0)

        engine.isEnabled = true
        engine.playMoveTick()
        engine.playClick()
        engine.playRelease()
        #expect(engine.emittedMoveTickCount == 1)
        #expect(engine.emittedClickCount == 1)
        #expect(engine.emittedReleaseCount == 1)

        // Disabling ends generators and clears throttle state.
        engine.isEnabled = false
        now = 0.010
        engine.playMoveTick()
        engine.playClick()
        engine.playRelease()
        #expect(engine.emittedMoveTickCount == 1)
        #expect(engine.emittedClickCount == 1)
        #expect(engine.emittedReleaseCount == 1)

        // Re-enabling prepares and accepts a tick immediately at the same timestamp.
        engine.isEnabled = true
        engine.playMoveTick()
        #expect(engine.emittedMoveTickCount == 2)
        #expect(engine.emittedClickCount == 1)
        #expect(engine.emittedReleaseCount == 1)
    }

    @Test func endClearsThrottleStateSoSameTimestampTickIsAccepted() {
        var now: TimeInterval = 0
        let engine = TouchpadHapticEngine(
            minimumTickInterval: 0.045,
            clock: { now }
        )

        engine.playMoveTick()
        #expect(engine.emittedMoveTickCount == 1)

        // Suppressed while the throttle window is active.
        engine.playMoveTick()
        #expect(engine.emittedMoveTickCount == 1)

        engine.end()

        // Throttle state cleared, so the same timestamp is accepted again.
        engine.playMoveTick()
        #expect(engine.emittedMoveTickCount == 2)
    }
}

@Suite("Remote sensory feedback gating")
struct RemoteSensoryFeedbackGatingTests {
    @Test func suppressesEmissionWhenHapticsDisabled() {
        let always: (Int, Int) -> Bool = { _, _ in true }
        #expect(
            !RemoteSensoryFeedbackModifier<Int>.shouldEmit(
                isEnabled: false,
                oldValue: 0,
                newValue: 1,
                condition: always
            )
        )
        #expect(
            RemoteSensoryFeedbackModifier<Int>.shouldEmit(
                isEnabled: true,
                oldValue: 0,
                newValue: 1,
                condition: always
            )
        )
    }

    @Test func passesOldAndNewValuesToCondition() {
        let increasing: (Int, Int) -> Bool = { oldValue, newValue in
            newValue > oldValue
        }

        #expect(
            RemoteSensoryFeedbackModifier<Int>.shouldEmit(
                isEnabled: true,
                oldValue: 0,
                newValue: 1,
                condition: increasing
            )
        )
        #expect(
            !RemoteSensoryFeedbackModifier<Int>.shouldEmit(
                isEnabled: true,
                oldValue: 1,
                newValue: 0,
                condition: increasing
            )
        )
        #expect(
            !RemoteSensoryFeedbackModifier<Int>.shouldEmit(
                isEnabled: true,
                oldValue: 2,
                newValue: 2,
                condition: increasing
            )
        )
        #expect(
            !RemoteSensoryFeedbackModifier<Int>.shouldEmit(
                isEnabled: false,
                oldValue: 0,
                newValue: 1,
                condition: increasing
            )
        )
    }
}
