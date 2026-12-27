// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Exponential backoff with full jitter (`0.5s` base → `15s` cap).
public struct ReconnectPolicy: Sendable, Equatable {
    public let baseDelaySeconds: Double
    public let maxDelaySeconds: Double
    public let maxAttempts: Int

    public init(
        baseDelaySeconds: Double = 0.5,
        maxDelaySeconds: Double = 15.0,
        maxAttempts: Int = 8
    ) {
        self.baseDelaySeconds = max(0.0, baseDelaySeconds)
        self.maxDelaySeconds = max(self.baseDelaySeconds, maxDelaySeconds)
        self.maxAttempts = max(0, maxAttempts)
    }

    /// Returns the uncapped/capped exponential ceiling for a 1-based attempt index.
    public func upperBound(forAttempt attempt: Int) -> Double {
        let exponent = Double(max(0, attempt - 1))
        return min(maxDelaySeconds, baseDelaySeconds * pow(2.0, exponent))
    }

    /// Computes full-jitter delay (`random * upperBound`), or `nil` when `maxAttempts` is exceeded.
    public func delay(forAttempt attempt: Int, randomUnit: Double) -> Double? {
        guard attempt >= 1, attempt <= maxAttempts else { return nil }
        let clampedRandom = max(0.0, min(1.0, randomUnit))
        return upperBound(forAttempt: attempt) * clampedRandom
    }
}
