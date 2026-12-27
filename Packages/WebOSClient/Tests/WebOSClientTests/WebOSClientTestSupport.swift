// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Outcome of racing a task against a bounded wall-clock timeout.
enum BoundedTaskOutcome<T: Sendable>: Sendable {
    case completed(Result<T, any Error>)
    case timedOut
}

private final class BoundedTaskRaceState<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<BoundedTaskOutcome<T>, Never>?
    private var outcome: BoundedTaskOutcome<T>?
    private var timer: Task<Void, Never>?
    private var waiter: Task<Void, Never>?

    func install(_ continuation: CheckedContinuation<BoundedTaskOutcome<T>, Never>) {
        let immediate = lock.withLock { () -> BoundedTaskOutcome<T>? in
            if let outcome { return outcome }
            self.continuation = continuation
            return nil
        }
        if let immediate {
            continuation.resume(returning: immediate)
        }
    }

    func attach(waiter: Task<Void, Never>, timer: Task<Void, Never>) {
        let alreadyFinished = lock.withLock { () -> Bool in
            if outcome != nil { return true }
            self.waiter = waiter
            self.timer = timer
            return false
        }
        if alreadyFinished {
            timer.cancel()
            waiter.cancel()
        }
    }

    func finish(_ newOutcome: BoundedTaskOutcome<T>) {
        let (pending, timerTask, waiterTask) = lock.withLock {
            () -> (CheckedContinuation<BoundedTaskOutcome<T>, Never>?, Task<Void, Never>?, Task<Void, Never>?) in
            guard outcome == nil else { return (nil, nil, nil) }
            outcome = newOutcome
            let current = continuation
            continuation = nil
            let t = timer
            timer = nil
            let w = waiter
            waiter = nil
            return (current, t, w)
        }
        timerTask?.cancel()
        waiterTask?.cancel()
        pending?.resume(returning: newOutcome)
    }
}

/// Awaits `task` with a bounded fallback so regression failures surface promptly instead of hanging.
func awaitBounded<T: Sendable>(
    _ task: Task<T, any Error>,
    timeoutSeconds: Double = 2.0
) async -> BoundedTaskOutcome<T> {
    let state = BoundedTaskRaceState<T>()
    return await withCheckedContinuation { continuation in
        state.install(continuation)
        let timer = Task {
            do {
                try await Task.sleep(for: .seconds(timeoutSeconds))
                task.cancel()
                state.finish(.timedOut)
            } catch {
                // Timer was cancelled because the awaited task finished first.
            }
        }
        let waiter = Task {
            let result = await task.result
            state.finish(.completed(result))
        }
        state.attach(waiter: waiter, timer: timer)
    }
}

/// Polls `condition` by yielding the executor without wall-clock sleeps.
func pollUntil(
    yields: Int = 20_000,
    _ condition: @Sendable () async -> Bool
) async -> Bool {
    for _ in 0..<yields {
        if await condition() { return true }
        await Task.yield()
    }
    return await condition()
}

/// Gives already-enqueued tasks a bounded number of scheduling turns to run.
func drainScheduler(yields: Int = 100) async {
    for _ in 0..<yields {
        await Task.yield()
    }
}

/// Manually resolved suspension gate for deterministic ping/cancellation tests.
actor AsyncGate {
    private var continuation: CheckedContinuation<Void, any Error>?
    private var pendingResult: Result<Void, any Error>?

    func wait() async throws {
        try await withCheckedThrowingContinuation { continuation in
            if let pendingResult {
                continuation.resume(with: pendingResult)
            } else {
                self.continuation = continuation
            }
        }
    }

    func resolve(_ result: Result<Void, any Error>) {
        if let continuation {
            self.continuation = nil
            continuation.resume(with: result)
        } else {
            pendingResult = result
        }
    }
}
