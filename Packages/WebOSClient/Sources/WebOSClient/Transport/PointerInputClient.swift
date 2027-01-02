// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation

/// SSAP session seam required by `PointerInputClient` to fetch a fresh pointer socket
/// path, know the selected TV host, and observe primary connection transitions.
public protocol PointerSocketProviding: Sendable {
    func requestPointerSocketPath() async throws -> String
    func activeTVHost() async -> String?
    func connectionStates() async -> AsyncStream<ConnectionState>
}

extension WebOSClient: PointerSocketProviding {
    public func activeTVHost() async -> String? {
        activeProfile?.host
    }
}

/// Coalescing cadence for pointer movement frames plus idle pointer-socket liveness settings.
public struct PointerInputConfiguration: Sendable, Equatable {
    public static let minimumUpdateRateHz: Double = 30
    public static let maximumUpdateRateHz: Double = 60
    public static let defaultIdlePingIntervalSeconds: Double = 10
    public static let defaultPingTimeoutSeconds: Double = 5

    private var storedUpdateRateHz: Double
    private var storedIdlePingIntervalSeconds: Double
    private var storedPingTimeoutSeconds: Double

    /// Clamped to `30...60`; non-finite input defaults to `60`.
    public var updateRateHz: Double {
        get { storedUpdateRateHz }
        set { storedUpdateRateHz = Self.normalizedUpdateRate(newValue) }
    }

    /// Idle interval before sending a pointer-socket liveness ping; non-finite or
    /// non-positive values default to `10` seconds.
    public var idlePingIntervalSeconds: Double {
        get { storedIdlePingIntervalSeconds }
        set {
            storedIdlePingIntervalSeconds = Self.normalizedPositiveDuration(
                newValue,
                default: Self.defaultIdlePingIntervalSeconds
            )
        }
    }

    /// Timeout applied to each pointer-socket liveness ping; non-finite or
    /// non-positive values default to `5` seconds.
    public var pingTimeoutSeconds: Double {
        get { storedPingTimeoutSeconds }
        set {
            storedPingTimeoutSeconds = Self.normalizedPositiveDuration(
                newValue,
                default: Self.defaultPingTimeoutSeconds
            )
        }
    }

    public init(
        updateRateHz: Double = 60,
        idlePingIntervalSeconds: Double = 10,
        pingTimeoutSeconds: Double = 5
    ) {
        self.storedUpdateRateHz = Self.normalizedUpdateRate(updateRateHz)
        self.storedIdlePingIntervalSeconds = Self.normalizedPositiveDuration(
            idlePingIntervalSeconds,
            default: Self.defaultIdlePingIntervalSeconds
        )
        self.storedPingTimeoutSeconds = Self.normalizedPositiveDuration(
            pingTimeoutSeconds,
            default: Self.defaultPingTimeoutSeconds
        )
    }

    /// Coalescing interval in seconds derived from the clamped update rate.
    public var moveIntervalSeconds: Double {
        1.0 / storedUpdateRateHz
    }

    private static func normalizedUpdateRate(_ value: Double) -> Double {
        guard value.isFinite else { return maximumUpdateRateHz }
        return min(max(value, minimumUpdateRateHz), maximumUpdateRateHz)
    }

    private static func normalizedPositiveDuration(_ value: Double, default defaultValue: Double) -> Double {
        guard value.isFinite, value > 0 else { return defaultValue }
        return value
    }
}

/// Manages the secondary webOS plain-text pointer input socket with 30...60 Hz move
/// coalescing, flush-before-discrete ordering, and reconnect handling tied to the
/// primary SSAP session.
public actor PointerInputClient {
    private struct OutboundFrame: Sendable {
        let id: UInt64
        let text: String
    }

    private let provider: any PointerSocketProviding
    private let transport: any WebSocketTransport
    private let sleeper: any TaskSleeper
    private let heartbeatSleeper: any TaskSleeper
    private let configuration: PointerInputConfiguration
    private let transportGate = TransportOperationGate()

    // MARK: Connection state

    private var connected = false
    private var isActive = false
    private var needsRefresh = false
    private var generation: UInt64 = 0

    private var connectWaiters: [UUID: CheckedContinuation<Void, any Error>] = [:]
    private var connectTask: Task<Void, Never>?
    private var activeConnectAttemptToken: UInt64?
    private var connectAttemptCounter: UInt64 = 0
    private var transportOwnerToken: UInt64?

    // MARK: Observation / auto-refresh

    private var observationTask: Task<Void, Never>?
    private var observationToken: UUID?
    private var lastPrimaryState: ConnectionState?
    private var autoReconnectTask: Task<Void, Never>?
    private var autoReconnectToken: UInt64 = 0

    // MARK: Idle heartbeat

    private var heartbeatTask: Task<Void, Never>?
    private var heartbeatToken: UInt64 = 0

    // MARK: Coalescing

    private var pendingDX = 0
    private var pendingDY = 0
    private var pendingDown = false
    private var hasPendingMove = false
    private var lastSentDown = false
    private var flushTimerTask: Task<Void, Never>?
    private var flushToken: UInt64 = 0

    // MARK: FIFO outbound writer

    private var outboundQueue: [OutboundFrame] = []
    private var outboundWaiters: [UInt64: CheckedContinuation<Void, any Error>] = [:]
    private var nextOutboundFrameID: UInt64 = 0
    private var writerTask: Task<Void, Never>?
    private var writerToken: UInt64 = 0

    public init(
        provider: any PointerSocketProviding,
        transport: any WebSocketTransport,
        sleeper: any TaskSleeper = ContinuousClockSleeper(),
        configuration: PointerInputConfiguration = PointerInputConfiguration(),
        heartbeatSleeper: (any TaskSleeper)? = nil
    ) {
        self.provider = provider
        self.transport = transport
        self.sleeper = sleeper
        self.heartbeatSleeper = heartbeatSleeper ?? sleeper
        self.configuration = configuration
    }

    /// Whether the secondary pointer socket is currently open.
    public var isConnected: Bool {
        connected
    }

    /// Whether the primary connection-state observer is running.
    public var isObservingConnection: Bool {
        observationTask != nil
    }

    // MARK: - Observation

    /// Starts consuming `provider.connectionStates()` (idempotent while observing).
    public func startObservingConnection() {
        guard observationTask == nil else { return }

        let token = UUID()
        let provider = self.provider
        lastPrimaryState = nil
        observationToken = token
        observationTask = Task { [weak self, provider] in
            let stream = await provider.connectionStates()
            for await state in stream {
                if Task.isCancelled { break }
                guard let self else { break }
                let shouldContinue = await self.handlePrimaryState(state, token: token)
                if !shouldContinue { break }
            }
            await self?.handleObservationEnded(token: token)
        }
    }

    /// Stops observing, cancels pending work, tears down the pointer socket, and clears
    /// activity/reconnect intent.
    public func stop() async {
        isActive = false
        needsRefresh = false
        lastPrimaryState = nil

        let autoTask = cancelAutoReconnectTask()
        let observation = cancelObservationTask()

        await invalidateSocket(error: .disconnected)
        await autoTask?.value
        await observation?.value
    }

    private func cancelObservationTask() -> Task<Void, Never>? {
        let task = observationTask
        observationTask = nil
        observationToken = nil
        task?.cancel()
        return task
    }

    private func handleObservationEnded(token: UUID) async {
        guard observationToken == token else { return }
        observationToken = nil
        observationTask = nil
        lastPrimaryState = nil
        if isActive {
            needsRefresh = true
            await invalidateSocket(error: .disconnected)
        }
    }

    private func handlePrimaryState(_ state: ConnectionState, token: UUID) async -> Bool {
        guard observationToken == token, !Task.isCancelled else { return false }
        lastPrimaryState = state

        switch state {
        case .connected:
            if needsRefresh && isActive {
                startAutoReconnectIfNeeded()
            }
            return true
        case .connecting, .disconnected, .pairingPromptWaiting, .reconnecting, .failed:
            if isActive {
                needsRefresh = true
                await invalidateSocket(error: .disconnected)
            }
            return true
        }
    }

    private func startAutoReconnectIfNeeded() {
        guard isActive, needsRefresh, autoReconnectTask == nil else { return }
        needsRefresh = false
        autoReconnectToken &+= 1
        let token = autoReconnectToken
        autoReconnectTask = Task { [weak self] in
            do {
                try await self?.ensureConnected()
            } catch {
                await self?.handleAutoReconnectFailure(token: token)
            }
            await self?.finishAutoReconnect(token: token)
        }
    }

    private func handleAutoReconnectFailure(token: UInt64) {
        guard autoReconnectToken == token, isActive, !connected else { return }
        needsRefresh = true
    }

    private func finishAutoReconnect(token: UInt64) {
        guard autoReconnectToken == token else { return }
        autoReconnectTask = nil
    }

    @discardableResult
    private func cancelAutoReconnectTask() -> Task<Void, Never>? {
        autoReconnectToken &+= 1
        let task = autoReconnectTask
        autoReconnectTask = nil
        task?.cancel()
        return task
    }

    // MARK: - Public socket control

    /// Eagerly fetches a fresh pointer socket path and opens the secondary socket.
    /// No-op if already connected.
    public func connect() async throws {
        try await ensureConnected()
    }

    /// Tears down the pointer socket, drops pending moves, and disables automatic
    /// reconnect until used again; observation stays active.
    public func disconnect() async {
        isActive = false
        needsRefresh = false
        let autoTask = cancelAutoReconnectTask()
        await invalidateSocket(error: .disconnected)
        await autoTask?.value
    }

    // MARK: - Pointer messages

    /// Queues a move delta for coalesced delivery at the configured 30...60 Hz interval.
    public func move(dx: Int, dy: Int, down: Bool) {
        pendingDX = Self.saturatingAdd(pendingDX, dx)
        pendingDY = Self.saturatingAdd(pendingDY, dy)
        pendingDown = down
        hasPendingMove = true
        scheduleFlushTimerIfNeeded()
    }

    /// Flushes pending coalesced move(s), then sends `type:click`.
    public func click() async throws {
        let frame = try PointerMessageCodec.encode(.click)
        try await sendDiscreteFrame(frame)
    }

    /// Flushes pending coalesced move(s), then sends `type:scroll`.
    public func scroll(dx: Int, dy: Int) async throws {
        let frame = try PointerMessageCodec.encode(.scroll(dx: dx, dy: dy))
        try await sendDiscreteFrame(frame)
    }

    /// Flushes pending coalesced move(s), then sends `type:button` with the given validated name.
    public func button(name: String) async throws {
        let frame = try PointerMessageCodec.encode(.button(name: name))
        try await sendDiscreteFrame(frame)
    }

    /// Convenience: maps `RemoteCommand.pointerButtonName`; throws `WebOSError.pointerSocketUnavailable`
    /// when the command has no pointer button name.
    public func button(for command: RemoteCommand) async throws {
        guard let name = command.pointerButtonName else {
            throw WebOSError.pointerSocketUnavailable
        }
        try await button(name: name)
    }

    // MARK: - Shared connect path

    private func ensureConnected() async throws {
        if connected { return }
        if Task.isCancelled { throw WebOSError.cancelled }

        let requestedGeneration = generation
        let waiterID = UUID()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: WebOSError.cancelled)
                    return
                }
                guard requestedGeneration == generation else {
                    continuation.resume(throwing: WebOSError.cancelled)
                    return
                }
                if connected {
                    continuation.resume()
                    return
                }
                connectWaiters[waiterID] = continuation
                if connectTask == nil {
                    startConnectAttempt()
                }
            }
        } onCancel: { [weak self] in
            Task {
                await self?.cancelConnectWaiter(waiterID)
            }
        }
    }

    private func cancelConnectWaiter(_ id: UUID) {
        guard let continuation = connectWaiters.removeValue(forKey: id) else { return }
        continuation.resume(throwing: WebOSError.cancelled)
    }

    private func startConnectAttempt() {
        isActive = true
        connectAttemptCounter &+= 1
        let token = connectAttemptCounter
        activeConnectAttemptToken = token
        let attemptGeneration = generation
        connectTask = Task { [weak self] in
            await self?.runConnectAttempt(token: token, generation: attemptGeneration)
        }
    }

    private func runConnectAttempt(token: UInt64, generation attemptGeneration: UInt64) async {
        do {
            let provider = self.provider
            let path = try await provider.requestPointerSocketPath()
            try checkConnectAttemptCurrent(token: token, generation: attemptGeneration)

            guard let url = Self.parsePointerURL(path) else {
                throw WebOSError.pointerSocketUnavailable
            }

            let host = await provider.activeTVHost()
            try checkConnectAttemptCurrent(token: token, generation: attemptGeneration)
            guard let host, !host.isEmpty else {
                throw WebOSError.notConnected
            }

            try checkConnectAttemptCurrent(token: token, generation: attemptGeneration)
            transportOwnerToken = token
            let transport = self.transport
            do {
                try await transportGate.run {
                    try await transport.connect(to: url, allowedLocalHost: host)
                }
            } catch {
                if transportOwnerToken == token {
                    transportOwnerToken = nil
                }
                throw error
            }

            try checkConnectAttemptCurrent(token: token, generation: attemptGeneration)
            connected = true
            if transportOwnerToken == token {
                transportOwnerToken = nil
            }
            startHeartbeat()
            finishConnectAttempt(token: token, error: nil)
        } catch {
            let mapped = Self.mapError(error)
            if !isConnectAttemptCurrent(token: token, generation: attemptGeneration) {
                await cleanUpStaleConnectAttempt(token: token)
                finishConnectAttempt(token: token, error: mapped)
                return
            }
            finishConnectAttempt(token: token, error: mapped)
        }
    }

    private func checkConnectAttemptCurrent(token: UInt64, generation expected: UInt64) throws {
        guard isConnectAttemptCurrent(token: token, generation: expected) else {
            throw WebOSError.cancelled
        }
    }

    private func isConnectAttemptCurrent(token: UInt64, generation expected: UInt64) -> Bool {
        !Task.isCancelled && activeConnectAttemptToken == token && generation == expected
    }

    private func cleanUpStaleConnectAttempt(token: UInt64) async {
        guard transportOwnerToken == token else { return }
        transportOwnerToken = nil
        let transport = self.transport
        try? await transportGate.run {
            await transport.disconnect()
        }
    }

    private func finishConnectAttempt(token: UInt64, error: WebOSError?) {
        guard activeConnectAttemptToken == token else { return }
        activeConnectAttemptToken = nil
        connectTask = nil
        let waiters = connectWaiters
        connectWaiters.removeAll()
        if let error {
            for continuation in waiters.values {
                continuation.resume(throwing: error)
            }
        } else {
            for continuation in waiters.values {
                continuation.resume()
            }
        }
    }

    // MARK: - Coalescing

    private func scheduleFlushTimerIfNeeded() {
        guard flushTimerTask == nil else { return }
        flushToken &+= 1
        let token = flushToken
        let interval = configuration.moveIntervalSeconds
        let sleeper = self.sleeper
        flushTimerTask = Task { [weak self, sleeper] in
            do {
                try await sleeper.sleep(seconds: interval)
            } catch {
                await self?.clearFlushTimer(token: token)
                return
            }
            guard !Task.isCancelled else {
                await self?.clearFlushTimer(token: token)
                return
            }
            await self?.handleFlushTimer(token: token)
        }
    }

    private func clearFlushTimer(token: UInt64) {
        guard token == flushToken, flushTimerTask != nil else { return }
        flushTimerTask = nil
    }

    private func cancelFlushTimer() {
        flushToken &+= 1
        flushTimerTask?.cancel()
        flushTimerTask = nil
    }

    private func handleFlushTimer(token: UInt64) {
        guard token == flushToken, !Task.isCancelled else { return }
        flushTimerTask = nil
        guard let batch = takePendingBatch() else { return }
        appendMoveFrameIfNeeded(dx: batch.dx, dy: batch.dy, down: batch.down)
    }

    private func takePendingBatch() -> (dx: Int, dy: Int, down: Bool)? {
        guard hasPendingMove else { return nil }
        let batch = (dx: pendingDX, dy: pendingDY, down: pendingDown)
        pendingDX = 0
        pendingDY = 0
        pendingDown = false
        hasPendingMove = false
        return batch
    }

    private func resetPendingMoves() {
        pendingDX = 0
        pendingDY = 0
        pendingDown = false
        hasPendingMove = false
    }

    private func flushPendingMoveSynchronously() {
        cancelFlushTimer()
        guard let batch = takePendingBatch() else { return }
        appendMoveFrameIfNeeded(dx: batch.dx, dy: batch.dy, down: batch.down)
    }

    private func appendMoveFrameIfNeeded(dx: Int, dy: Int, down: Bool) {
        guard !(dx == 0 && dy == 0 && down == lastSentDown) else { return }
        guard let frame = try? PointerMessageCodec.encode(.move(dx: dx, dy: dy, down: down)) else { return }
        lastSentDown = down
        enqueueFireAndForgetFrame(frame)
    }

    private static func saturatingAdd(_ lhs: Int, _ rhs: Int) -> Int {
        let (sum, overflow) = lhs.addingReportingOverflow(rhs)
        guard overflow else { return sum }
        return rhs >= 0 ? Int.max : Int.min
    }

    // MARK: - FIFO outbound writer

    private func sendDiscreteFrame(_ text: String) async throws {
        if Task.isCancelled {
            throw WebOSError.cancelled
        }
        flushPendingMoveSynchronously()
        try await enqueueDiscreteFrame(text)
    }

    private func makeOutboundFrameID() -> UInt64 {
        nextOutboundFrameID &+= 1
        return nextOutboundFrameID
    }

    private func enqueueFireAndForgetFrame(_ text: String) {
        let frame = OutboundFrame(id: makeOutboundFrameID(), text: text)
        outboundQueue.append(frame)
        noteOutboundActivity()
        startWriterIfNeeded()
    }

    private func enqueueDiscreteFrame(_ text: String) async throws {
        if Task.isCancelled {
            throw WebOSError.cancelled
        }
        let frameID = makeOutboundFrameID()
        noteOutboundActivity()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: WebOSError.cancelled)
                    return
                }
                outboundQueue.append(OutboundFrame(id: frameID, text: text))
                outboundWaiters[frameID] = continuation
                startWriterIfNeeded()
            }
        } onCancel: { [weak self] in
            Task {
                await self?.cancelOutboundWaiter(frameID)
            }
        }
    }

    private func startWriterIfNeeded() {
        guard writerTask == nil, !outboundQueue.isEmpty else { return }
        writerToken &+= 1
        let token = writerToken
        writerTask = Task { [weak self] in
            await self?.runWriter(token: token)
        }
    }

    private func runWriter(token: UInt64) async {
        while true {
            guard writerToken == token, !Task.isCancelled else { break }
            guard !outboundQueue.isEmpty else { break }

            if !connected {
                do {
                    try await ensureConnected()
                } catch {
                    guard writerToken == token, !Task.isCancelled else { break }
                    failAllOutboundFrames(with: Self.mapError(error))
                    break
                }
            }

            guard writerToken == token, !Task.isCancelled, connected else { break }
            guard !outboundQueue.isEmpty else { break }

            let frame = outboundQueue.removeFirst()
            let sendGeneration = generation
            do {
                try await transport.send(frame.text)
                guard writerToken == token, !Task.isCancelled, sendGeneration == generation else { break }
                completeOutboundFrame(id: frame.id)
            } catch {
                guard writerToken == token, !Task.isCancelled, sendGeneration == generation else { break }
                let mapped = Self.mapError(error)
                await invalidateSocket(error: mapped)
                break
            }
        }
        finishWriter(token: token)
    }

    private func finishWriter(token: UInt64) {
        guard writerToken == token else { return }
        writerTask = nil
    }

    private func completeOutboundFrame(id: UInt64) {
        guard let continuation = outboundWaiters.removeValue(forKey: id) else { return }
        continuation.resume()
    }

    private func cancelOutboundWaiter(_ id: UInt64) {
        guard let continuation = outboundWaiters.removeValue(forKey: id) else { return }
        if let index = outboundQueue.firstIndex(where: { $0.id == id }) {
            outboundQueue.remove(at: index)
        }
        continuation.resume(throwing: WebOSError.cancelled)
    }

    private func failAllOutboundFrames(with error: WebOSError) {
        outboundQueue.removeAll()
        let waiters = outboundWaiters
        outboundWaiters.removeAll()
        for continuation in waiters.values {
            continuation.resume(throwing: error)
        }
    }

    // MARK: - Idle pointer heartbeat

    private func startHeartbeat() {
        guard connected, isActive else { return }
        cancelHeartbeat()
        let token = heartbeatToken
        let connectionGeneration = generation
        let interval = configuration.idlePingIntervalSeconds
        let timeout = configuration.pingTimeoutSeconds
        let sleeper = heartbeatSleeper
        let transport = self.transport
        heartbeatTask = Task { [weak self] in
            await self?.runHeartbeat(
                token: token,
                connectionGeneration: connectionGeneration,
                interval: interval,
                timeout: timeout,
                sleeper: sleeper,
                transport: transport
            )
        }
    }

    private func cancelHeartbeat() {
        heartbeatToken &+= 1
        heartbeatTask?.cancel()
        heartbeatTask = nil
    }

    private func finishHeartbeat(token: UInt64) {
        guard token == heartbeatToken else { return }
        heartbeatTask = nil
    }

    private func noteOutboundActivity() {
        guard connected, isActive else { return }
        startHeartbeat()
    }

    private func runHeartbeat(
        token: UInt64,
        connectionGeneration: UInt64,
        interval: Double,
        timeout: Double,
        sleeper: any TaskSleeper,
        transport: any WebSocketTransport
    ) async {
        while true {
            do {
                try await sleeper.sleep(seconds: interval)
            } catch {
                finishHeartbeat(token: token)
                return
            }
            guard token == heartbeatToken,
                  !Task.isCancelled,
                  connected,
                  isActive,
                  generation == connectionGeneration
            else {
                finishHeartbeat(token: token)
                return
            }

            let outcome = await Self.runPing(
                transport: transport,
                timeoutSeconds: timeout,
                sleeper: sleeper
            )
            guard token == heartbeatToken,
                  !Task.isCancelled,
                  connected,
                  isActive,
                  generation == connectionGeneration
            else {
                finishHeartbeat(token: token)
                return
            }

            switch outcome {
            case .success:
                continue
            case .failure, .timedOut:
                await handleHeartbeatFailure(token: token, generation: connectionGeneration)
                return
            case .cancelled:
                finishHeartbeat(token: token)
                return
            }
        }
    }

    private func handleHeartbeatFailure(token: UInt64, generation expectedGeneration: UInt64) async {
        guard token == heartbeatToken,
              connected,
              isActive,
              generation == expectedGeneration
        else { return }

        await invalidateSocket(error: .disconnected)
        guard isActive, !connected else { return }

        switch lastPrimaryState {
        case .some(.connecting), .some(.disconnected), .some(.pairingPromptWaiting),
             .some(.reconnecting), .some(.failed):
            // Primary is unavailable; wait for an observed `.connected` transition
            // (or the next lazy pointer operation) instead of reconnecting in a loop.
            needsRefresh = true
        case .some(.connected), .none:
            // Primary appears usable (or state is unknown without observation): attempt
            // a single reconnect, falling back to lazy/observed recovery on failure.
            needsRefresh = true
            startAutoReconnectIfNeeded()
        }
    }

    private static func runPing(
        transport: any WebSocketTransport,
        timeoutSeconds: Double,
        sleeper: any TaskSleeper
    ) async -> PingOutcome {
        let state = PingRaceState()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<PingOutcome, Never>) in
                if let immediate = state.install(continuation) {
                    continuation.resume(returning: immediate)
                    return
                }
                let pingTask = Task.detached {
                    if Task.isCancelled {
                        state.finish(.cancelled)
                        return
                    }
                    do {
                        try await transport.ping()
                        state.finish(.success)
                    } catch {
                        state.finish(.failure)
                    }
                }
                let timeoutTask = Task.detached {
                    if Task.isCancelled { return }
                    do {
                        try await sleeper.sleep(seconds: timeoutSeconds)
                    } catch {
                        return
                    }
                    if Task.isCancelled { return }
                    state.finish(.timedOut)
                }
                if state.attach(pingTask: pingTask, timeoutTask: timeoutTask) {
                    pingTask.cancel()
                    timeoutTask.cancel()
                }
            }
        } onCancel: {
            state.cancel()
        }
    }

    // MARK: - Invalidation

    private func invalidateSocket(error: WebOSError) async {
        cancelHeartbeat()
        generation &+= 1

        activeConnectAttemptToken = nil
        connectTask?.cancel()
        connectTask = nil
        let pendingConnectWaiters = connectWaiters
        connectWaiters.removeAll()
        for continuation in pendingConnectWaiters.values {
            continuation.resume(throwing: error)
        }

        cancelAutoReconnectTask()

        writerToken &+= 1
        writerTask?.cancel()
        writerTask = nil
        failAllOutboundFrames(with: error)

        cancelFlushTimer()
        resetPendingMoves()
        lastSentDown = false

        connected = false
        transportOwnerToken = nil

        let transport = self.transport
        try? await transportGate.run {
            await transport.disconnect()
        }
    }

    // MARK: - Helpers

    private static func parsePointerURL(_ rawPath: String) -> URL? {
        guard !rawPath.isEmpty, let url = URL(string: rawPath) else { return nil }
        guard let scheme = url.scheme, !scheme.isEmpty else { return nil }
        guard let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    private static func mapError(_ error: any Error) -> WebOSError {
        if let webOSError = error as? WebOSError {
            return webOSError
        }
        if error is CancellationError {
            return .cancelled
        }
        return .connectionFailed(underlying: error.localizedDescription)
    }
}

private enum PingOutcome: Sendable {
    case success
    case failure
    case timedOut
    case cancelled
}

/// Coordinates a single ping/timeout race so the first outcome wins and the other task is cancelled.
private final class PingRaceState: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<PingOutcome, Never>?
    private var outcome: PingOutcome?
    private var isCancelled = false
    private var pingTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?

    func install(_ continuation: CheckedContinuation<PingOutcome, Never>) -> PingOutcome? {
        lock.withLock {
            if let outcome { return outcome }
            if isCancelled {
                outcome = .cancelled
                return .cancelled
            }
            self.continuation = continuation
            return nil
        }
    }

    func attach(pingTask: Task<Void, Never>, timeoutTask: Task<Void, Never>) -> Bool {
        lock.withLock {
            if outcome != nil || isCancelled {
                return true
            }
            self.pingTask = pingTask
            self.timeoutTask = timeoutTask
            return false
        }
    }

    func finish(_ newOutcome: PingOutcome) {
        let pending: (CheckedContinuation<PingOutcome, Never>?, Task<Void, Never>?, Task<Void, Never>?) = lock.withLock {
            guard outcome == nil else { return (nil, nil, nil) }
            outcome = newOutcome
            let current = continuation
            continuation = nil
            let ping = pingTask
            pingTask = nil
            let timeout = timeoutTask
            timeoutTask = nil
            return (current, ping, timeout)
        }
        pending.1?.cancel()
        pending.2?.cancel()
        pending.0?.resume(returning: newOutcome)
    }

    func cancel() {
        let pending: (CheckedContinuation<PingOutcome, Never>?, Task<Void, Never>?, Task<Void, Never>?) = lock.withLock {
            guard outcome == nil else { return (nil, nil, nil) }
            outcome = .cancelled
            isCancelled = true
            let current = continuation
            continuation = nil
            let ping = pingTask
            pingTask = nil
            let timeout = timeoutTask
            timeoutTask = nil
            return (current, ping, timeout)
        }
        pending.1?.cancel()
        pending.2?.cancel()
        pending.0?.resume(returning: .cancelled)
    }
}

/// Serializes pointer socket transport connect/disconnect calls in call order so a stale
/// connect cleanup can never race with a newer connection attempt.
private actor TransportOperationGate {
    private var tail: Task<Void, Never>?

    func run<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        let previous = tail
        let resultTask = Task<Result<T, any Error>, Never> {
            if let previous {
                await previous.value
            }
            do {
                return .success(try await operation())
            } catch {
                return .failure(error)
            }
        }
        tail = Task {
            _ = await resultTask.value
        }
        return try await resultTask.value.get()
    }
}
