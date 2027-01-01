// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation

/// Configuration knobs for `WebOSClient` timing and reconnection behavior.
public struct WebOSClientConfiguration: Sendable, Equatable {
    public var commandTimeoutSeconds: Double
    public var pairingTimeoutSeconds: Double
    public var keepaliveIntervalSeconds: Double
    public var keepaliveTimeoutSeconds: Double
    public var reconnectPolicy: ReconnectPolicy
    public var appVersion: String

    public init(
        commandTimeoutSeconds: Double = 6.0,
        pairingTimeoutSeconds: Double = 60.0,
        keepaliveIntervalSeconds: Double = 15.0,
        keepaliveTimeoutSeconds: Double = 5.0,
        reconnectPolicy: ReconnectPolicy = ReconnectPolicy(),
        appVersion: String = "0.1.0"
    ) {
        self.commandTimeoutSeconds = commandTimeoutSeconds
        self.pairingTimeoutSeconds = pairingTimeoutSeconds
        self.keepaliveIntervalSeconds = keepaliveIntervalSeconds
        self.keepaliveTimeoutSeconds = keepaliveTimeoutSeconds
        self.reconnectPolicy = reconnectPolicy
        self.appVersion = appVersion
    }
}

/// Core LG webOS SSAP client state machine isolated to an `actor`.
public actor WebOSClient {
    private let transport: any WebSocketTransport
    private let keychain: any KeychainStoring
    private let sleeper: any TaskSleeper
    private let randomSource: any RandomUnitSource
    private let configuration: WebOSClientConfiguration

    public private(set) var connectionState: ConnectionState = .disconnected
    public private(set) var tvState: TVState = TVState()
    public private(set) var activeProfile: TVProfile?
    /// Measured duration of the most recent successful connect or reconnect, in seconds.
    public private(set) var lastConnectLatencySeconds: Double?

    private var nextMessageSequence = 1
    private var pendingRequests: [String: CheckedContinuation<SSAPEnvelope, any Error>] = [:]
    private var pendingTimeouts: [String: Task<Void, Never>] = [:]
    private var subscriptionsByID: [String: String] = [:]
    private var registeredURIs: Set<String> = Set(SSAPURI.defaultSubscriptions)

    private var receiveTask: Task<Void, Never>?
    private var keepaliveTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var reconnectToken: UUID?
    private var connectionGeneration: UInt64 = 0
    private var isManualDisconnect = false
    private var hasReceivedPairingResponse = false

    private var stateListeners: [UUID: AsyncStream<ConnectionState>.Continuation] = [:]
    private var tvStateListeners: [UUID: AsyncStream<TVState>.Continuation] = [:]

    public init(
        transport: any WebSocketTransport,
        keychain: any KeychainStoring,
        sleeper: any TaskSleeper = ContinuousClockSleeper(),
        randomSource: any RandomUnitSource = SystemRandomUnitSource(),
        configuration: WebOSClientConfiguration = WebOSClientConfiguration()
    ) {
        self.transport = transport
        self.keychain = keychain
        self.sleeper = sleeper
        self.randomSource = randomSource
        self.configuration = configuration
    }

    // MARK: - Streams

    public func connectionStates() -> AsyncStream<ConnectionState> {
        let id = UUID()
        let initial = connectionState
        return AsyncStream { continuation in
            continuation.yield(initial)
            stateListeners[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeStateListener(id) }
            }
        }
    }

    public func tvStates() -> AsyncStream<TVState> {
        let id = UUID()
        let initial = tvState
        return AsyncStream { continuation in
            continuation.yield(initial)
            tvStateListeners[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeTVStateListener(id) }
            }
        }
    }

    private func removeStateListener(_ id: UUID) {
        stateListeners.removeValue(forKey: id)
    }

    private func removeTVStateListener(_ id: UUID) {
        tvStateListeners.removeValue(forKey: id)
    }

    // MARK: - Lifecycle

    /// Validates `profile`, opens the WebSocket, performs SSAP registration, and subscribes to default URIs.
    public func connect(to profile: TVProfile) async throws {
        let validatedHost = try IPAddressValidator.validateLocalIPv4(profile.host)
        _ = try IPAddressValidator.validatePort(profile.port)
        guard let url = profile.webSocketURL else {
            throw WebOSError.invalidAddress(profile.host)
        }
        if Task.isCancelled {
            throw WebOSError.cancelled
        }

        cancelReconnect()
        isManualDisconnect = false
        let teardownGeneration = await tearDownSocket()

        if isManualDisconnect {
            setConnectionState(.disconnected)
            throw WebOSError.disconnected
        }
        guard connectionGeneration == teardownGeneration else {
            throw WebOSError.cancelled
        }
        if Task.isCancelled {
            setConnectionState(.disconnected)
            throw WebOSError.cancelled
        }

        activeProfile = profile
        hasReceivedPairingResponse = false
        let generation = advanceGeneration()
        setConnectionState(.connecting)

        let connectStart = ContinuousClock.now
        do {
            try await transport.connect(to: url, allowedLocalHost: validatedHost)
            try checkConnectAttemptCurrent(generation: generation)
            startReceiveLoop(generation: generation)
            try await performRegistration(for: profile)
            try checkConnectAttemptCurrent(generation: generation)
            setConnectionState(.connected)
            lastConnectLatencySeconds = Self.seconds(connectStart.duration(to: ContinuousClock.now))
            startKeepaliveLoop(generation: generation)
            await restoreSubscriptions(generation: generation)
            try checkConnectAttemptCurrent(generation: generation)
        } catch let error as WebOSError {
            if Task.isCancelled {
                throw await handleConnectCancellation(generation: generation)
            }
            await handleConnectFailure(error, generation: generation)
            throw error
        } catch is CancellationError {
            throw await handleConnectCancellation(generation: generation)
        } catch {
            let wrapped = WebOSError.connectionFailed(underlying: error.localizedDescription)
            await handleConnectFailure(wrapped, generation: generation)
            throw wrapped
        }
    }

    /// Cleanly disconnects and cancels keepalive and pending reconnection attempts.
    public func disconnect() async {
        isManualDisconnect = true
        cancelReconnect()
        let tornGeneration = await tearDownSocket()
        if isManualDisconnect, connectionGeneration == tornGeneration {
            setConnectionState(.disconnected)
        }
    }

    /// Sends a typed SSAP command and awaits the correlated response frame.
    @discardableResult
    public func sendRequest(
        uri: String,
        payload: [String: JSONValue]? = nil,
        timeoutSeconds: Double? = nil
    ) async throws -> SSAPEnvelope {
        guard connectionState == .connected || connectionState == .connecting || connectionState == .pairingPromptWaiting else {
            throw WebOSError.notConnected
        }

        let id = nextID()
        let envelope = SSAPEnvelope(id: id, type: .request, uri: uri, payload: payload)
        let response: SSAPEnvelope
        do {
            response = try await sendAndAwait(
                envelope: envelope,
                timeoutSeconds: timeoutSeconds ?? configuration.commandTimeoutSeconds,
                timeoutError: .requestTimedOut(uri: uri)
            )
        } catch WebOSError.requestTimedOut {
            // A timed-out request on an active session may indicate a silently
            // dropped idle socket; probe health immediately so reconnect kicks in.
            if connectionState == .connected && !isManualDisconnect {
                let generation = connectionGeneration
                Task { [weak self] in
                    _ = await self?.performKeepalivePing(generation: generation)
                }
            }
            throw WebOSError.requestTimedOut(uri: uri)
        }
        if uri == SSAPURI.getVolume {
            applyStateUpdate(from: response, uri: uri)
        }
        return response
    }

    /// Sends a `subscribe` request and registers the URI for automatic re-subscription after reconnect.
    @discardableResult
    public func subscribe(uri: String) async throws -> SSAPEnvelope {
        registeredURIs.insert(uri)
        guard connectionState == .connected else {
            throw WebOSError.notConnected
        }
        let id = nextID()
        subscriptionsByID[id] = uri
        let envelope = SSAPEnvelope(id: id, type: .subscribe, uri: uri)
        do {
            let response = try await sendAndAwait(
                envelope: envelope,
                timeoutSeconds: configuration.commandTimeoutSeconds,
                timeoutError: .requestTimedOut(uri: uri)
            )
            applyStateUpdate(from: response, uri: uri)
            return response
        } catch {
            subscriptionsByID.removeValue(forKey: id)
            throw error
        }
    }

    /// Requests a secondary pointer input socket path for the Touchpad feature (M3).
    public func requestPointerSocketPath() async throws -> String {
        let response = try await sendRequest(uri: SSAPURI.getPointerInputSocket)
        guard let socketPath = response.payload?["socketPath"]?.stringValue, !socketPath.isEmpty else {
            throw WebOSError.pointerSocketUnavailable
        }
        return socketPath
    }

    /// Dispatches high-level SSAP remote commands (pointer-button commands are routed in M3).
    @discardableResult
    public func sendCommand(_ command: RemoteCommand) async throws -> SSAPEnvelope {
        switch command {
        case .volumeUp:
            return try await sendRequest(uri: SSAPURI.volumeUp)
        case .volumeDown:
            return try await sendRequest(uri: SSAPURI.volumeDown)
        case .setVolume(let volume):
            let clamped = max(0, min(100, volume))
            return try await sendRequest(uri: SSAPURI.setVolume, payload: ["volume": .int(clamped)])
        case .setMute(let muted):
            return try await sendRequest(uri: SSAPURI.setMute, payload: ["mute": .bool(muted)])
        case .channelUp:
            return try await sendRequest(uri: SSAPURI.channelUp)
        case .channelDown:
            return try await sendRequest(uri: SSAPURI.channelDown)
        case .play:
            return try await sendRequest(uri: SSAPURI.mediaPlay)
        case .pause:
            return try await sendRequest(uri: SSAPURI.mediaPause)
        case .stop:
            return try await sendRequest(uri: SSAPURI.mediaStop)
        case .rewind:
            return try await sendRequest(uri: SSAPURI.mediaRewind)
        case .fastForward:
            return try await sendRequest(uri: SSAPURI.mediaFastForward)
        case .listLaunchPoints:
            let response = try await sendRequest(uri: SSAPURI.listLaunchPoints)
            applyStateUpdate(from: response, uri: SSAPURI.listLaunchPoints)
            return response
        case .launchApp(let id):
            return try await sendRequest(uri: SSAPURI.launchApp, payload: ["id": .string(id)])
        case .listExternalInputs:
            let response = try await sendRequest(uri: SSAPURI.getExternalInputList)
            applyStateUpdate(from: response, uri: SSAPURI.getExternalInputList)
            return response
        case .switchInput(let id):
            return try await sendRequest(uri: SSAPURI.switchInput, payload: ["inputId": .string(id)])
        case .powerOff:
            return try await sendRequest(uri: SSAPURI.turnOff)
        case .screenOff:
            return try await sendScreenCommand(
                uri: SSAPURI.turnOffScreen,
                resultingPowerState: .screenOff
            )
        case .screenOn:
            return try await sendScreenCommand(
                uri: SSAPURI.turnOnScreen,
                resultingPowerState: .active
            )
        case .setBrightness(let brightness):
            let clamped = max(0, min(100, brightness))
            return try await sendSettingsUpdate([
                "category": .string("picture"),
                "settings": .object(["brightness": .string(String(clamped))])
            ])
        case .setPictureMode(let mode):
            let response = try await sendSettingsUpdate([
                "category": .string("picture"),
                "settings": .object(["pictureMode": .string(mode.rawValue)])
            ])
            var updated = tvState
            updated.pictureMode = mode
            if updated != tvState {
                tvState = updated
                for listener in tvStateListeners.values {
                    listener.yield(updated)
                }
            }
            return response
        case .showToast(let message):
            return try await sendRequest(uri: SSAPURI.createToast, payload: ["message": .string(message)])
        default:
            throw WebOSError.pointerSocketUnavailable
        }
    }

    /// Sends a screen power command, mapping TV `401` denials to
    /// `authorizationRequired` and publishing the new power state only on success.
    private func sendScreenCommand(
        uri: String,
        resultingPowerState: PowerState
    ) async throws -> SSAPEnvelope {
        do {
            let response = try await sendRequest(
                uri: uri,
                payload: ["standbyMode": .string("active")]
            )
            publishPowerState(resultingPowerState)
            return response
        } catch let error as WebOSError {
            if case .tvError(let code, let message) = error, code == 401 {
                throw WebOSError.authorizationRequired(code: 401, message: message)
            }
            throw error
        }
    }

    /// Publishes a confirmed panel power transition so `WebOSStore` keeps the
    /// optimistic screen state even when the TV does not push `getPowerState`.
    private func publishPowerState(_ state: PowerState) {
        var updated = tvState
        updated.powerState = state
        guard updated != tvState else { return }
        tvState = updated
        for listener in tvStateListeners.values {
            listener.yield(updated)
        }
    }

    private func sendSettingsUpdate(_ payload: [String: JSONValue]) async throws -> SSAPEnvelope {
        do {
            return try await sendRequest(uri: SSAPURI.setSystemSettings, payload: payload)
        } catch let error as WebOSError {
            if case .tvError(let code, let message) = error, code == 401 {
                throw WebOSError.authorizationRequired(code: code, message: message)
            }
            guard case .tvError(let code, let message) = error,
                  code == 404 || message.localizedCaseInsensitiveContains("no such service") else {
                throw error
            }
            do {
                return try await sendRequest(uri: SSAPURI.setSystemSettingsFallback, payload: payload)
            } catch let fallbackError as WebOSError {
                if case .tvError(let fallbackCode, let fallbackMessage) = fallbackError,
                   fallbackCode == 404 || fallbackMessage.localizedCaseInsensitiveContains("no such service") {
                    throw WebOSError.unsupportedOnModel(command: SSAPURI.setSystemSettings)
                }
                if case .tvError(let fallbackCode, let fallbackMessage) = fallbackError, fallbackCode == 401 {
                    throw WebOSError.authorizationRequired(code: fallbackCode, message: fallbackMessage)
                }
                throw fallbackError
            }
        }
    }

    /// Executes a single ping/pong keepalive cycle with timeout; triggers reconnect on failure.
    public func sendKeepalivePing() async -> Bool {
        let generation = connectionGeneration
        return await performKeepalivePing(generation: generation)
    }

    private func performKeepalivePing(generation: UInt64) async -> Bool {
        guard generation == connectionGeneration, !isManualDisconnect else {
            return false
        }
        do {
            try await withTimeout(seconds: configuration.keepaliveTimeoutSeconds, timeoutError: .disconnected) { [transport] in
                try await transport.ping()
            }
            guard !Task.isCancelled, generation == connectionGeneration else {
                return false
            }
            return true
        } catch is CancellationError {
            if Task.isCancelled || generation != connectionGeneration {
                return false
            }
            await handleUnexpectedDisconnect(.cancelled, generation: generation)
            return false
        } catch let error as WebOSError where error == .cancelled {
            if Task.isCancelled || generation != connectionGeneration {
                return false
            }
            await handleUnexpectedDisconnect(.cancelled, generation: generation)
            return false
        } catch {
            if Task.isCancelled || generation != connectionGeneration {
                return false
            }
            await handleUnexpectedDisconnect(.disconnected, generation: generation)
            return false
        }
    }

    // MARK: - Registration & Framing

    private func performRegistration(for profile: TVProfile) async throws {
        let savedKey = try readSavedClientKey(for: profile)
        let id = nextID()
        let envelope = RegistrationPayload.makeRegisterEnvelope(
            id: id,
            clientKey: savedKey,
            appVersion: configuration.appVersion
        )

        let response = try await sendAndAwait(
            envelope: envelope,
            timeoutSeconds: configuration.pairingTimeoutSeconds,
            timeoutError: .pairingTimedOut
        )

        if response.type == .error {
            if isPairingRejection(response) {
                if savedKey != nil {
                    try? keychain.deleteValue(forAccount: profile.keychainAccount)
                    throw WebOSError.clientKeyExpired
                }
                throw WebOSError.pairingRejected
            }
            throw WebOSError.tvError(code: response.parsedErrorCode, message: response.error ?? "Registration failed")
        }

        guard response.type == .registered else {
            throw WebOSError.malformedMessage("Expected registered response, got \(response.type.rawValue)")
        }

        if let newKey = response.payload?["client-key"]?.stringValue, !newKey.isEmpty {
            try saveClientKey(newKey, for: profile)
        }
    }

    private func readSavedClientKey(for profile: TVProfile) throws -> String? {
        do {
            return try keychain.readString(forAccount: profile.keychainAccount)
        } catch let error as WebOSError {
            throw error
        } catch {
            throw WebOSError.keychainError(status: -1)
        }
    }

    private func saveClientKey(_ key: String, for profile: TVProfile) throws {
        do {
            try keychain.saveString(key, forAccount: profile.keychainAccount)
        } catch let error as WebOSError {
            throw error
        } catch {
            throw WebOSError.keychainError(status: -1)
        }
    }

    private func isPairingRejection(_ envelope: SSAPEnvelope) -> Bool {
        guard let code = envelope.parsedErrorCode else {
            return (envelope.error ?? "").localizedCaseInsensitiveContains("rejected")
                || (envelope.error ?? "").localizedCaseInsensitiveContains("denied")
        }
        return code == 403 || code == 401
    }

    private func sendAndAwait(
        envelope: SSAPEnvelope,
        timeoutSeconds: Double,
        timeoutError: WebOSError
    ) async throws -> SSAPEnvelope {
        guard let id = envelope.id else {
            throw WebOSError.malformedMessage("Missing request id")
        }
        let encoded = try SSAPCodec.encode(envelope)
        if Task.isCancelled {
            throw WebOSError.cancelled
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(throwing: WebOSError.cancelled)
                    return
                }
                pendingRequests[id] = continuation
                pendingTimeouts[id] = Task { [weak self, sleeper] in
                    do {
                        try await sleeper.sleep(seconds: timeoutSeconds)
                        await self?.failPendingRequest(id: id, error: timeoutError)
                    } catch {
                        // Timeout cancelled when response arrived first.
                    }
                }
                Task { [weak self, transport] in
                    do {
                        try await transport.send(encoded)
                    } catch let error as WebOSError {
                        await self?.failPendingRequest(id: id, error: error)
                    } catch {
                        await self?.failPendingRequest(
                            id: id,
                            error: WebOSError.connectionFailed(underlying: error.localizedDescription)
                        )
                    }
                }
            }
        } onCancel: { [weak self] in
            Task {
                await self?.failPendingRequest(id: id, error: WebOSError.cancelled)
            }
        }
    }

    private func failPendingRequest(id: String, error: any Error) {
        pendingTimeouts.removeValue(forKey: id)?.cancel()
        guard let continuation = pendingRequests.removeValue(forKey: id) else { return }
        continuation.resume(throwing: error)
    }

    private func failAllPendingRequests(with error: any Error) {
        for task in pendingTimeouts.values {
            task.cancel()
        }
        pendingTimeouts.removeAll()
        let continuations = pendingRequests
        pendingRequests.removeAll()
        for continuation in continuations.values {
            continuation.resume(throwing: error)
        }
    }

    // MARK: - Receive & Keepalive Loops

    private func startReceiveLoop(generation: UInt64) {
        receiveTask?.cancel()
        receiveTask = Task { [weak self, transport] in
            while !Task.isCancelled {
                do {
                    let frame = try await transport.receive()
                    guard !Task.isCancelled else { break }
                    guard let self else { break }
                    let isCurrent = await self.handleInboundFrame(frame, generation: generation)
                    if !isCurrent { break }
                } catch is CancellationError {
                    if Task.isCancelled { break }
                    await self?.handleReceiveFailure(.cancelled, generation: generation)
                    break
                } catch let error as WebOSError {
                    if Task.isCancelled { break }
                    await self?.handleReceiveFailure(error, generation: generation)
                    break
                } catch {
                    if Task.isCancelled { break }
                    await self?.handleReceiveFailure(.disconnected, generation: generation)
                    break
                }
            }
        }
    }

    private func startKeepaliveLoop(generation: UInt64) {
        keepaliveTask?.cancel()
        keepaliveTask = Task { [weak self, sleeper, configuration] in
            while !Task.isCancelled {
                do {
                    try await sleeper.sleep(seconds: configuration.keepaliveIntervalSeconds)
                } catch {
                    break
                }
                guard !Task.isCancelled, let self else { break }
                let isCurrent = await self.isGenerationCurrent(generation)
                guard isCurrent else { break }
                let alive = await self.performKeepalivePing(generation: generation)
                if !alive { break }
            }
        }
    }

    private func handleReceiveFailure(_ error: WebOSError, generation: UInt64) async {
        guard !Task.isCancelled, generation == connectionGeneration else { return }
        await handleUnexpectedDisconnect(error, generation: generation)
    }

    @discardableResult
    private func handleInboundFrame(_ text: String, generation: UInt64) -> Bool {
        guard !Task.isCancelled, generation == connectionGeneration else {
            return false
        }
        guard let envelope = try? SSAPCodec.decode(text) else {
            return true
        }

        // Pairing prompt acknowledgment precedes the final `registered` frame with the same id.
        if envelope.type == .response,
           envelope.payload?["pairingType"]?.stringValue == "PROMPT",
           !hasReceivedPairingResponse {
            hasReceivedPairingResponse = true
            setConnectionState(.pairingPromptWaiting)
            return true
        }

        if let id = envelope.id, let continuation = pendingRequests.removeValue(forKey: id) {
            pendingTimeouts.removeValue(forKey: id)?.cancel()
            if envelope.type == .error {
                if Self.isHandshakeState(connectionState) {
                    continuation.resume(returning: envelope)
                } else {
                    continuation.resume(throwing: WebOSError.tvError(
                        code: envelope.parsedErrorCode,
                        message: envelope.error ?? "TV error"
                    ))
                }
            } else {
                continuation.resume(returning: envelope)
            }
            if let uri = subscriptionsByID[id] ?? envelope.uri {
                applyStateUpdate(from: envelope, uri: uri)
            }
            return true
        }

        if let id = envelope.id, let uri = subscriptionsByID[id] {
            applyStateUpdate(from: envelope, uri: uri)
        } else if let uri = envelope.uri {
            applyStateUpdate(from: envelope, uri: uri)
        }
        return true
    }

    private func restoreSubscriptions(generation: UInt64) async {
        for uri in registeredURIs.sorted() {
            guard connectionState == .connected,
                  !Task.isCancelled,
                  generation == connectionGeneration else { return }
            _ = try? await subscribe(uri: uri)
        }
        // Explicitly fetch initial volume on connect in case the TV sends an empty subscribe ack.
        if tvState.volume == nil,
           connectionState == .connected,
           !Task.isCancelled,
           generation == connectionGeneration {
            _ = try? await sendRequest(uri: SSAPURI.getVolume)
        }
    }

    // MARK: - State Parsing

    private func applyStateUpdate(from envelope: SSAPEnvelope, uri: String) {
        guard let payload = envelope.payload else { return }
        var updated = tvState
        var didChange = false

        switch uri {
        case SSAPURI.getVolume:
            let volumeStatus = payload["volumeStatus"]?.objectValue
            let rawLevel = payload["volume"]?.intValue
                ?? volumeStatus?["volume"]?.intValue
            let rawMuted = payload["muted"]?.boolValue
                ?? payload["muteStatus"]?.boolValue
                ?? volumeStatus?["muteStatus"]?.boolValue
                ?? volumeStatus?["muted"]?.boolValue
            if rawLevel != nil || rawMuted != nil {
                let level = rawLevel ?? updated.volume?.level ?? 0
                let muted = rawMuted ?? updated.volume?.isMuted ?? false
                updated.volume = VolumeState(level: level, isMuted: muted)
                didChange = true
            }

        case SSAPURI.getForegroundAppInfo:
            if let appID = payload["appId"]?.stringValue {
                updated.foregroundAppID = appID
                didChange = true
            }

        case SSAPURI.getPowerState:
            updated.powerState = PowerState(rawValueOrUnknown: payload["state"]?.stringValue)
            didChange = true

        case SSAPURI.getCurrentChannel:
            updated.currentChannelNumber = payload["channelNumber"]?.stringValue
            updated.currentChannelName = payload["channelName"]?.stringValue
            didChange = true

        case SSAPURI.listLaunchPoints:
            if let rawPoints = payload["launchPoints"]?.arrayValue {
                updated.apps = rawPoints.compactMap { entry in
                    guard let obj = entry.objectValue,
                          let id = obj["id"]?.stringValue,
                          let title = obj["title"]?.stringValue else {
                        return nil
                    }
                    return AppInfo(id: id, title: title, iconURL: obj["icon"]?.stringValue)
                }
                didChange = true
            }

        case SSAPURI.getExternalInputList:
            if let rawDevices = payload["devices"]?.arrayValue {
                updated.inputs = rawDevices.compactMap { entry in
                    guard let obj = entry.objectValue,
                          let id = obj["id"]?.stringValue,
                          let label = obj["label"]?.stringValue else {
                        return nil
                    }
                    return InputInfo(
                        id: id,
                        label: label,
                        appID: obj["appId"]?.stringValue,
                        isConnected: obj["connected"]?.boolValue ?? false
                    )
                }
                didChange = true
            }

        default:
            break
        }

        if didChange && updated != tvState {
            tvState = updated
            for listener in tvStateListeners.values {
                listener.yield(updated)
            }
        }
    }

    // MARK: - Reconnection & Cleanup

    private enum TimeoutOutcome<T: Sendable>: Sendable {
        case value(T)
        case failure(any Error)
        case timedOut
    }

    private func advanceGeneration() -> UInt64 {
        connectionGeneration &+= 1
        return connectionGeneration
    }

    private func isGenerationCurrent(_ generation: UInt64) -> Bool {
        connectionGeneration == generation
    }

    private func cancelReconnect() {
        reconnectTask?.cancel()
        reconnectTask = nil
        reconnectToken = nil
    }

    private func checkConnectAttemptCurrent(generation: UInt64) throws {
        if isManualDisconnect {
            throw WebOSError.disconnected
        }
        if Task.isCancelled {
            throw WebOSError.cancelled
        }
        guard generation == connectionGeneration else {
            throw WebOSError.cancelled
        }
    }

    private func handleConnectFailure(_ error: WebOSError, generation: UInt64) async {
        if isManualDisconnect {
            setConnectionState(.disconnected)
            return
        }
        guard generation == connectionGeneration else { return }
        let tornGeneration = await tearDownSocket()
        if isManualDisconnect {
            setConnectionState(.disconnected)
            return
        }
        guard connectionGeneration == tornGeneration else { return }
        setConnectionState(.failed(error))
    }

    private func handleConnectCancellation(generation: UInt64) async -> WebOSError {
        if isManualDisconnect {
            setConnectionState(.disconnected)
            return .disconnected
        }
        guard generation == connectionGeneration else {
            return .cancelled
        }
        let tornGeneration = await tearDownSocket()
        if isManualDisconnect {
            setConnectionState(.disconnected)
            return .disconnected
        }
        if connectionGeneration == tornGeneration {
            setConnectionState(.disconnected)
        }
        return .cancelled
    }

    private func handleUnexpectedDisconnect(_ error: WebOSError, generation: UInt64) async {
        guard !Task.isCancelled, !isManualDisconnect, generation == connectionGeneration else { return }
        let tornGeneration = await tearDownSocket()
        if isManualDisconnect {
            setConnectionState(.disconnected)
            return
        }
        guard connectionGeneration == tornGeneration else { return }
        guard error.isRetryable, let profile = activeProfile else {
            cancelReconnect()
            setConnectionState(.failed(error))
            return
        }
        scheduleReconnect(for: profile, lastError: error)
    }

    private static func isHandshakeState(_ state: ConnectionState) -> Bool {
        switch state {
        case .connecting, .pairingPromptWaiting:
            return true
        case .reconnecting:
            return true
        case .disconnected, .connected, .failed:
            return false
        }
    }

    private func scheduleReconnect(for profile: TVProfile, lastError: WebOSError) {
        cancelReconnect()
        guard let initialDelay = configuration.reconnectPolicy.delay(
            forAttempt: 1,
            randomUnit: randomSource.nextUnit()
        ) else {
            setConnectionState(.failed(lastError))
            return
        }

        let token = UUID()
        reconnectToken = token
        // Transition out of `.connected` synchronously before the detached Task runs.
        setConnectionState(.reconnecting(attempt: 1, nextDelaySeconds: initialDelay))

        reconnectTask = Task { [weak self, configuration, sleeper, randomSource] in
            var attempt = 1
            var pendingDelay = initialDelay
            while !Task.isCancelled {
                guard let self else { break }
                if await self.isCurrentReconnect(token) == false { break }
                if attempt > 1 {
                    guard let delay = configuration.reconnectPolicy.delay(
                        forAttempt: attempt,
                        randomUnit: randomSource.nextUnit()
                    ) else {
                        await self.finishReconnectAttempt(token: token, error: lastError, shouldRetry: false)
                        break
                    }
                    pendingDelay = delay
                    await self.publishReconnectAttempt(token: token, attempt: attempt, delay: pendingDelay)
                    if await self.isCurrentReconnect(token) == false { break }
                }

                do {
                    try await sleeper.sleep(seconds: pendingDelay)
                } catch {
                    break
                }

                guard !Task.isCancelled else { break }
                if await self.isCurrentReconnect(token) == false { break }

                do {
                    try await self.attemptReconnect(to: profile, token: token)
                    await self.completeReconnect(token: token)
                    break
                } catch let error as WebOSError where !error.isRetryable {
                    await self.finishReconnectAttempt(token: token, error: error, shouldRetry: false)
                    break
                } catch {
                    await self.finishReconnectAttempt(token: token, error: .disconnected, shouldRetry: true)
                    if Task.isCancelled { break }
                    attempt += 1
                }
            }
        }
    }

    private func isCurrentReconnect(_ token: UUID) -> Bool {
        reconnectToken == token && !isManualDisconnect && !Task.isCancelled
    }

    private func publishReconnectAttempt(token: UUID, attempt: Int, delay: Double) {
        guard isCurrentReconnect(token) else { return }
        setConnectionState(.reconnecting(attempt: attempt, nextDelaySeconds: delay))
    }

    private func completeReconnect(token: UUID) {
        guard isCurrentReconnect(token) else { return }
        reconnectToken = nil
        reconnectTask = nil
    }

    private func finishReconnectAttempt(token: UUID, error: WebOSError, shouldRetry: Bool) async {
        guard isCurrentReconnect(token) else { return }
        let tornGeneration = await tearDownSocket()
        if isManualDisconnect {
            setConnectionState(.disconnected)
            return
        }
        guard !Task.isCancelled, isCurrentReconnect(token), connectionGeneration == tornGeneration else { return }
        if !shouldRetry {
            reconnectToken = nil
            reconnectTask = nil
            setConnectionState(.failed(error))
        }
    }

    private func checkReconnectAttemptCurrent(token: UUID, generation: UInt64) throws {
        if isManualDisconnect || !isCurrentReconnect(token) {
            throw WebOSError.cancelled
        }
        if Task.isCancelled {
            throw WebOSError.cancelled
        }
        guard generation == connectionGeneration else {
            throw WebOSError.cancelled
        }
    }

    private func attemptReconnect(to profile: TVProfile, token: UUID) async throws {
        guard isCurrentReconnect(token), !Task.isCancelled else {
            throw WebOSError.cancelled
        }
        let validatedHost = try IPAddressValidator.validateLocalIPv4(profile.host)
        guard let url = profile.webSocketURL else {
            throw WebOSError.invalidAddress(profile.host)
        }
        hasReceivedPairingResponse = false
        let generation = advanceGeneration()
        let connectStart = ContinuousClock.now
        try await transport.connect(to: url, allowedLocalHost: validatedHost)
        try checkReconnectAttemptCurrent(token: token, generation: generation)
        startReceiveLoop(generation: generation)
        try await performRegistration(for: profile)
        try checkReconnectAttemptCurrent(token: token, generation: generation)
        setConnectionState(.connected)
        lastConnectLatencySeconds = Self.seconds(connectStart.duration(to: ContinuousClock.now))
        startKeepaliveLoop(generation: generation)
        await restoreSubscriptions(generation: generation)
        try checkReconnectAttemptCurrent(token: token, generation: generation)
    }

    @discardableResult
    private func tearDownSocket() async -> UInt64 {
        let generation = advanceGeneration()
        receiveTask?.cancel()
        receiveTask = nil
        keepaliveTask?.cancel()
        keepaliveTask = nil
        subscriptionsByID.removeAll()
        failAllPendingRequests(with: WebOSError.disconnected)
        await transport.disconnect()
        return generation
    }

    private func setConnectionState(_ newState: ConnectionState) {
        guard connectionState != newState else { return }
        connectionState = newState
        for listener in stateListeners.values {
            listener.yield(newState)
        }
    }

    private func nextID() -> String {
        defer { nextMessageSequence += 1 }
        return "msg_\(nextMessageSequence)"
    }

    private static func seconds(_ duration: Duration) -> Double {
        let components = duration.components
        return Double(components.seconds) + Double(components.attoseconds) / 1_000_000_000_000_000_000
    }

    private func withTimeout<T: Sendable>(
        seconds: Double,
        timeoutError: WebOSError,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        let sleeper = self.sleeper
        return try await withThrowingTaskGroup(of: TimeoutOutcome<T>.self) { group in
            group.addTask {
                do {
                    return .value(try await operation())
                } catch {
                    return .failure(error)
                }
            }
            group.addTask {
                try await sleeper.sleep(seconds: seconds)
                return .timedOut
            }
            guard let first = try await group.next() else {
                group.cancelAll()
                throw timeoutError
            }
            group.cancelAll()
            switch first {
            case .value(let value):
                return value
            case .failure(let error):
                throw error
            case .timedOut:
                throw timeoutError
            }
        }
    }
}
