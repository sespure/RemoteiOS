// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import CoreGraphics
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
