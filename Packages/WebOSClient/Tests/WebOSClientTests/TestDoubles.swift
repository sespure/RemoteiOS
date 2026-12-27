// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import WebOSClient

final class MockWebSocketTransport: WebSocketTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var inboundQueue: [Result<String, any Error>] = []
    private var receiveWaiters: [CheckedContinuation<String, any Error>] = []
    private var staleReceiveWaiters: [CheckedContinuation<String, any Error>] = []
    private var connectErrorQueue: [any Error] = []

    private(set) var connectedURLs: [(URL, String)] = []
    private(set) var sentFrames: [String] = []
    private(set) var pingCount = 0
    private(set) var disconnectCount = 0

    var pingError: (any Error)?
    var connectError: (any Error)?
    var cancelsPendingReceivesOnDisconnect = true
    var pingHandler: (@Sendable () async throws -> Void)?
    var onSend: (@Sendable (String, MockWebSocketTransport) -> Void)?

    var pendingReceiveWaiterCount: Int {
        lock.withLock { receiveWaiters.count + staleReceiveWaiters.count }
    }

    func enqueueConnectFailure(_ error: any Error) {
        lock.withLock { connectErrorQueue.append(error) }
    }

    @discardableResult
    func deliverStaleFrame(_ frame: String) -> Bool {
        let waiter = lock.withLock {
            staleReceiveWaiters.isEmpty ? nil : staleReceiveWaiters.removeFirst()
        }
        guard let waiter else { return false }
        waiter.resume(returning: frame)
        return true
    }

    @discardableResult
    func deliverStaleFailure(_ error: any Error) -> Bool {
        let waiter = lock.withLock {
            staleReceiveWaiters.isEmpty ? nil : staleReceiveWaiters.removeFirst()
        }
        guard let waiter else { return false }
        waiter.resume(throwing: error)
        return true
    }

    func enqueueInbound(_ frame: String) {
        let waiter: CheckedContinuation<String, any Error>? = lock.withLock {
            if !receiveWaiters.isEmpty {
                return receiveWaiters.removeFirst()
            }
            inboundQueue.append(.success(frame))
            return nil
        }
        waiter?.resume(returning: frame)
    }

    func enqueueFailure(_ error: any Error) {
        let waiter: CheckedContinuation<String, any Error>? = lock.withLock {
            if !receiveWaiters.isEmpty {
                return receiveWaiters.removeFirst()
            }
            inboundQueue.append(.failure(error))
            return nil
        }
        waiter?.resume(throwing: error)
    }

    func connect(to url: URL, allowedLocalHost: String) async throws {
        let err = lock.withLock { () -> (any Error)? in
            connectedURLs.append((url, allowedLocalHost))
            if !connectErrorQueue.isEmpty {
                return connectErrorQueue.removeFirst()
            }
            return connectError
        }
        if let err { throw err }
    }

    func send(_ text: String) async throws {
        let callback = lock.withLock { () -> (@Sendable (String, MockWebSocketTransport) -> Void)? in
            sentFrames.append(text)
            return onSend
        }
        callback?(text, self)
    }

    func receive() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let next: Result<String, any Error>? = lock.withLock {
                if !inboundQueue.isEmpty {
                    return inboundQueue.removeFirst()
                }
                receiveWaiters.append(continuation)
                return nil
            }
            if let next {
                continuation.resume(with: next)
            }
        }
    }

    func ping() async throws {
        let (handler, err) = lock.withLock { () -> ((@Sendable () async throws -> Void)?, (any Error)?) in
            pingCount += 1
            return (pingHandler, pingError)
        }
        if let handler {
            try await handler()
        }
        if let err { throw err }
    }

    func disconnect() async {
        let waiters = lock.withLock { () -> [CheckedContinuation<String, any Error>] in
            disconnectCount += 1
            if cancelsPendingReceivesOnDisconnect {
                let pending = receiveWaiters + staleReceiveWaiters
                receiveWaiters.removeAll()
                staleReceiveWaiters.removeAll()
                return pending
            }
            staleReceiveWaiters.append(contentsOf: receiveWaiters)
            receiveWaiters.removeAll()
            return []
        }
        for waiter in waiters {
            waiter.resume(throwing: CancellationError())
        }
    }

    var lastSentEnvelope: SSAPEnvelope? {
        guard let last = lock.withLock({ sentFrames.last }) else { return nil }
        return try? SSAPCodec.decode(last)
    }

    var allSentEnvelopes: [SSAPEnvelope] {
        lock.withLock { sentFrames }.compactMap { try? SSAPCodec.decode($0) }
    }

    func resetSentFrames() {
        lock.withLock { sentFrames.removeAll() }
    }
}

final class InMemoryKeychainStore: KeychainStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String] = [:]

    func readString(forAccount account: String) throws -> String? {
        lock.withLock { storage[account] }
    }

    func saveString(_ value: String, forAccount account: String) throws {
        lock.withLock { storage[account] = value }
    }

    func deleteValue(forAccount account: String) throws {
        lock.withLock { _ = storage.removeValue(forKey: account) }
    }
}

final class RecordingSleeper: TaskSleeper, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var recordedDurations: [Double] = []
    private var activeSleeps = 0
    private var activeSleepsByDuration: [Double: Int] = [:]
    private let immediateThresholds: Double

    /// Durations <= `immediateThresholds` return immediately; larger ones wait until cancelled
    /// so request timeouts do not prematurely fire during happy-path unit tests.
    init(immediateThresholds: Double = 0.0) {
        self.immediateThresholds = immediateThresholds
    }

    func sleep(seconds: Double) async throws {
        lock.withLock {
            recordedDurations.append(seconds)
            activeSleeps += 1
            activeSleepsByDuration[seconds, default: 0] += 1
        }
        defer {
            lock.withLock {
                activeSleeps -= 1
                let remaining = (activeSleepsByDuration[seconds] ?? 1) - 1
                if remaining > 0 {
                    activeSleepsByDuration[seconds] = remaining
                } else {
                    activeSleepsByDuration.removeValue(forKey: seconds)
                }
            }
        }
        if seconds <= immediateThresholds {
            return
        }
        try await Task.sleep(for: .seconds(60))
    }

    var durations: [Double] {
        lock.withLock { recordedDurations }
    }

    var activeSleepCount: Int {
        lock.withLock { activeSleeps }
    }

    func activeSleepCount(forSeconds seconds: Double) -> Int {
        lock.withLock { activeSleepsByDuration[seconds, default: 0] }
    }
}

struct FixedRandomSource: RandomUnitSource {
    let value: Double
    func nextUnit() -> Double { value }
}
