// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Injectable sleeper for deterministic timeout, keepalive, and reconnect tests.
public protocol TaskSleeper: Sendable {
    func sleep(seconds: Double) async throws
}

/// Default production sleeper backed by `Task.sleep`.
public struct ContinuousClockSleeper: TaskSleeper {
    public init() {}

    public func sleep(seconds: Double) async throws {
        guard seconds > 0 else { return }
        try await Task.sleep(for: .seconds(seconds))
    }
}

/// Injectable unit-interval random source (`0.0...1.0`) for deterministic full-jitter backoff tests.
public protocol RandomUnitSource: Sendable {
    func nextUnit() -> Double
}

public struct SystemRandomUnitSource: RandomUnitSource {
    public init() {}

    public func nextUnit() -> Double {
        Double.random(in: 0.0...1.0)
    }
}
