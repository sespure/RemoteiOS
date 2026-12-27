// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Testing
@testable import WebOSClient

@Suite("ReconnectPolicy")
struct ReconnectPolicyTests {
    @Test func computesExponentialUpperBoundsWithCap() {
        let policy = ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 8)
        #expect(policy.upperBound(forAttempt: 1) == 0.5)
        #expect(policy.upperBound(forAttempt: 2) == 1.0)
        #expect(policy.upperBound(forAttempt: 3) == 2.0)
        #expect(policy.upperBound(forAttempt: 4) == 4.0)
        #expect(policy.upperBound(forAttempt: 5) == 8.0)
        #expect(policy.upperBound(forAttempt: 6) == 15.0)
        #expect(policy.upperBound(forAttempt: 7) == 15.0)
    }

    @Test func appliesFullJitterAndRespectsMaxAttempts() {
        let policy = ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
        #expect(policy.delay(forAttempt: 1, randomUnit: 0.0) == 0.0)
        #expect(policy.delay(forAttempt: 2, randomUnit: 0.5) == 0.5)
        #expect(policy.delay(forAttempt: 3, randomUnit: 1.0) == 2.0)
        #expect(policy.delay(forAttempt: 4, randomUnit: 0.5) == nil)
        #expect(policy.delay(forAttempt: 0, randomUnit: 0.5) == nil)
    }
}
