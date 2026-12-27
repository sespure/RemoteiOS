// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Testing
@testable import WebOSClient

@Suite("WebOSClient Lifecycle & Generation")
struct WebOSClientLifecycleTests {
    private let profile = TVProfile(
        id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
        name: "Living Room OLED",
        host: "192.168.1.42",
        port: 3001,
        useTLS: true
    )

    private let otherProfile = TVProfile(
        id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
        name: "Bedroom TV",
        host: "10.0.0.7",
        port: 3000,
        useTLS: false
    )

    private func autoRespondRegistered(transport: MockWebSocketTransport, volume: Int = 18) {
        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id else { return }
            switch env.type {
            case .register:
                let registered = SSAPEnvelope(
                    id: id,
                    type: .registered,
                    payload: ["client-key": .string("issued-key")]
                )
                if let json = try? SSAPCodec.encode(registered) {
                    mock.enqueueInbound(json)
                }
            case .subscribe, .request:
                let payload: [String: JSONValue] = env.uri == SSAPURI.getVolume
                    ? ["volume": .int(volume), "muted": .bool(false)]
                    : ["returnValue": .bool(true)]
                let response = SSAPEnvelope(
                    id: id,
                    type: .response,
                    uri: env.uri,
                    payload: payload
                )
                if let json = try? SSAPCodec.encode(response) {
                    mock.enqueueInbound(json)
                }
            default:
                break
            }
        }
    }

    private func makeClient(
        transport: MockWebSocketTransport,
        sleeper: RecordingSleeper,
        keychain: InMemoryKeychainStore = InMemoryKeychainStore(),
        configuration: WebOSClientConfiguration = WebOSClientConfiguration()
    ) -> WebOSClient {
        WebOSClient(
            transport: transport,
            keychain: keychain,
            sleeper: sleeper,
            randomSource: FixedRandomSource(value: 1.0),
            configuration: configuration
        )
    }

    private func failureError<T: Sendable>(from outcome: BoundedTaskOutcome<T>) -> (any Error)? {
        if case .completed(.failure(let error)) = outcome {
            return error
        }
        return nil
    }

    // MARK: - Manual Disconnect Racing Connect

    @Test func manualDisconnectDuringRegistrationEndsDisconnected() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper()
        let client = makeClient(transport: transport, sleeper: sleeper)

        let connectTask = Task<Void, any Error> {
            try await client.connect(to: profile)
        }
        #expect(await pollUntil {
            transport.allSentEnvelopes.contains { $0.type == .register }
        })

        await client.disconnect()

        let outcome = await awaitBounded(connectTask)
        let error = failureError(from: outcome)
        #expect(error as? WebOSError == .disconnected)
        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.pendingReceiveWaiterCount == 0)
        #expect(await pollUntil { sleeper.activeSleepCount == 0 })

        await drainScheduler()
        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.count == 1)
    }

    // MARK: - Cooperative Cancellation

    @Test func preCancelledConnectThrowsCancelledWithoutOpeningSocket() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper()
        let client = makeClient(transport: transport, sleeper: sleeper)

        let connectTask = Task<Void, any Error> {
            withUnsafeCurrentTask { task in
                task?.cancel()
            }
            try await client.connect(to: profile)
        }

        let outcome = await awaitBounded(connectTask)
        let error = failureError(from: outcome)
        #expect(error as? WebOSError == .cancelled)
        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.isEmpty)
        #expect(transport.disconnectCount == 0)
        #expect(transport.pendingReceiveWaiterCount == 0)
        #expect(sleeper.activeSleepCount == 0)
    }

    @Test func spontaneousTransportCancelledErrorFailsConnect() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper()
        transport.connectError = WebOSError.cancelled
        let client = makeClient(transport: transport, sleeper: sleeper)

        let outcome = await awaitBounded(Task<Void, any Error> {
            try await client.connect(to: profile)
        })
        let error = failureError(from: outcome)
        #expect(error as? WebOSError == .cancelled)
        #expect(await client.connectionState == .failed(.cancelled))
        #expect(await pollUntil {
            sleeper.activeSleepCount(forSeconds: 15.0) == 0
                && sleeper.activeSleepCount(forSeconds: 6.0) == 0
        })
        #expect(transport.pendingReceiveWaiterCount == 0)
    }

    @Test func cancelConnectAwaitingRegistrationThrowsCancelledAndCleansUp() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper()
        let client = makeClient(transport: transport, sleeper: sleeper)

        let connectTask = Task<Void, any Error> {
            try await client.connect(to: profile)
        }
        #expect(await pollUntil {
            transport.allSentEnvelopes.contains { $0.type == .register }
        })
        #expect(await pollUntil { sleeper.activeSleepCount(forSeconds: 60.0) == 1 })

        connectTask.cancel()

        let outcome = await awaitBounded(connectTask)
        let error = failureError(from: outcome)
        #expect(error as? WebOSError == .cancelled)
        #expect(await client.connectionState == .disconnected)
        #expect(await pollUntil {
            sleeper.activeSleepCount(forSeconds: 60.0) == 0
                && sleeper.activeSleepCount(forSeconds: 15.0) == 0
        })
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.pendingReceiveWaiterCount == 0)

        await drainScheduler()
        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.count == 1)

        autoRespondRegistered(transport: transport)
        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)
        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
    }

    @Test func cancelSendCommandAfterResponseDroppedThrowsCancelledAndCleansUp() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper()
        autoRespondRegistered(transport: transport)
        let client = makeClient(transport: transport, sleeper: sleeper)

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)
        // Keepalive is sleeping; all subscription timeouts from connect have unwound.
        #expect(await pollUntil {
            sleeper.activeSleepCount(forSeconds: 15.0) == 1
                && sleeper.activeSleepCount(forSeconds: 6.0) == 0
        })

        transport.onSend = { _, _ in }
        let commandTask = Task<SSAPEnvelope, any Error> {
            try await client.sendCommand(.volumeUp)
        }
        #expect(await pollUntil {
            transport.allSentEnvelopes.contains { $0.uri == SSAPURI.volumeUp }
        })
        #expect(await pollUntil { sleeper.activeSleepCount(forSeconds: 6.0) == 1 })

        commandTask.cancel()

        let outcome = await awaitBounded(commandTask)
        let error = failureError(from: outcome)
        #expect(error as? WebOSError == .cancelled)
        #expect(await pollUntil { sleeper.activeSleepCount(forSeconds: 6.0) == 0 })
        #expect(sleeper.activeSleepCount(forSeconds: 15.0) == 1)
        #expect(await client.connectionState == .connected)
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.pendingReceiveWaiterCount == 1)

        await drainScheduler()
        #expect(await client.connectionState == .connected)
        #expect(transport.connectedURLs.count == 1)

        autoRespondRegistered(transport: transport)
        transport.resetSentFrames()
        _ = try await client.sendCommand(.volumeDown)
        #expect(await client.connectionState == .connected)
        #expect(await pollUntil { sleeper.activeSleepCount(forSeconds: 6.0) == 0 })
        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
    }

    @Test func preCancelledSendCommandThrowsCancelledWithoutSending() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper()
        autoRespondRegistered(transport: transport)
        let client = makeClient(transport: transport, sleeper: sleeper)

        try await client.connect(to: profile)
        #expect(await pollUntil {
            sleeper.activeSleepCount(forSeconds: 15.0) == 1
                && sleeper.activeSleepCount(forSeconds: 6.0) == 0
        })
        transport.onSend = { _, _ in }
        transport.resetSentFrames()

        let commandTask = Task<SSAPEnvelope, any Error> {
            withUnsafeCurrentTask { task in
                task?.cancel()
            }
            return try await client.sendCommand(.volumeUp)
        }

        let outcome = await awaitBounded(commandTask)
        let error = failureError(from: outcome)
        #expect(error as? WebOSError == .cancelled)
        #expect(!transport.allSentEnvelopes.contains { $0.uri == SSAPURI.volumeUp })
        #expect(await client.connectionState == .connected)
        #expect(transport.pendingReceiveWaiterCount == 1)
        #expect(sleeper.activeSleepCount(forSeconds: 6.0) == 0)
        #expect(sleeper.activeSleepCount(forSeconds: 15.0) == 1)

        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
    }

    // MARK: - Reconnect Cleanup

    @Test func reconnectNonRetryableConnectFailureTearsDownAndStaysFailed() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper(immediateThresholds: 5.0)
        autoRespondRegistered(transport: transport)
        let client = makeClient(
            transport: transport,
            sleeper: sleeper,
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)

        let tlsError = WebOSError.tlsValidationFailed(reason: "certificate rejected")
        transport.connectError = tlsError
        transport.enqueueFailure(WebOSError.connectionFailed(underlying: "socket dropped"))

        #expect(await pollUntil {
            await client.connectionState == .failed(tlsError)
        })
        #expect(await client.connectionState == .failed(tlsError))
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.disconnectCount == 3)
        #expect(transport.pendingReceiveWaiterCount == 0)

        transport.enqueueFailure(WebOSError.connectionFailed(underlying: "late failure"))
        await drainScheduler()
        #expect(await client.connectionState == .failed(tlsError))
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.disconnectCount == 3)
    }

    @Test func reconnectRegistrationFailureTearsDownZombieReceiveLoop() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper(immediateThresholds: 5.0)
        let keychain = InMemoryKeychainStore()
        autoRespondRegistered(transport: transport)
        let client = makeClient(
            transport: transport,
            sleeper: sleeper,
            keychain: keychain,
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)
        #expect(try keychain.readString(forAccount: profile.keychainAccount) == "issued-key")

        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id else { return }
            guard env.type == .register else { return }
            let rejection = SSAPEnvelope(id: id, type: .error, error: "403 Error: rejected")
            if let json = try? SSAPCodec.encode(rejection) {
                mock.enqueueInbound(json)
            }
        }
        transport.enqueueFailure(WebOSError.connectionFailed(underlying: "socket dropped"))

        let expectedError = WebOSError.clientKeyExpired
        #expect(await pollUntil {
            await client.connectionState == .failed(expectedError)
        })
        #expect(await client.connectionState == .failed(expectedError))
        #expect(try keychain.readString(forAccount: profile.keychainAccount) == nil)
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.disconnectCount == 3)
        #expect(transport.pendingReceiveWaiterCount == 0)

        transport.enqueueFailure(WebOSError.connectionFailed(underlying: "zombie wakeup"))
        await drainScheduler(yields: 500)
        #expect(await client.connectionState == .failed(expectedError))
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.disconnectCount == 3)
        #expect(transport.pendingReceiveWaiterCount == 0)
    }

    @Test func reconnectNonRetryableReceiveFailureCancelsReconnectTask() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper(immediateThresholds: 5.0)
        autoRespondRegistered(transport: transport)
        let client = makeClient(
            transport: transport,
            sleeper: sleeper,
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)

        let tlsError = WebOSError.tlsValidationFailed(reason: "certificate rejected during reconnect")
        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), env.type == .register else { return }
            mock.enqueueFailure(tlsError)
        }
        transport.enqueueFailure(WebOSError.connectionFailed(underlying: "socket dropped"))

        #expect(await pollUntil {
            await client.connectionState == .failed(tlsError)
        })
        #expect(await client.connectionState == .failed(tlsError))
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.pendingReceiveWaiterCount == 0)

        await drainScheduler(yields: 500)
        #expect(await client.connectionState == .failed(tlsError))
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.pendingReceiveWaiterCount == 0)
    }

    @Test func reconnectRetryableFailureRetriesAndRecovers() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper(immediateThresholds: 5.0)
        autoRespondRegistered(transport: transport)
        let client = makeClient(
            transport: transport,
            sleeper: sleeper,
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)
        transport.resetSentFrames()
        transport.enqueueConnectFailure(WebOSError.connectionFailed(underlying: "refused"))
        transport.enqueueFailure(WebOSError.connectionFailed(underlying: "socket dropped"))

        let expectedSubscriptions = Set(SSAPURI.defaultSubscriptions)
        let reconnected = await pollUntil {
            let state = await client.connectionState
            let subscribed = Set(transport.allSentEnvelopes.filter { $0.type == .subscribe }.compactMap(\.uri))
            return state == .connected && subscribed == expectedSubscriptions
        }
        #expect(reconnected)
        #expect(await client.connectionState == .connected)
        #expect(await client.activeProfile == profile)
        #expect(transport.connectedURLs.count == 3)
        #expect(transport.disconnectCount == 3)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })

        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
    }

    @Test func reconnectExhaustedAttemptsFailCleanlyWithoutZombie() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper(immediateThresholds: 5.0)
        autoRespondRegistered(transport: transport)
        let client = makeClient(
            transport: transport,
            sleeper: sleeper,
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 2)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)

        let droppedError = WebOSError.connectionFailed(underlying: "socket dropped")
        transport.connectError = WebOSError.connectionFailed(underlying: "still down")
        transport.enqueueFailure(droppedError)

        #expect(await pollUntil {
            await client.connectionState == .failed(droppedError)
        })
        #expect(await client.connectionState == .failed(droppedError))
        #expect(transport.connectedURLs.count == 3)
        #expect(transport.disconnectCount == 5)
        #expect(transport.pendingReceiveWaiterCount == 0)

        transport.enqueueFailure(WebOSError.connectionFailed(underlying: "post-failed"))
        await drainScheduler()
        #expect(await client.connectionState == .failed(droppedError))
        #expect(transport.connectedURLs.count == 3)
        #expect(transport.disconnectCount == 5)
    }

    @Test func manualDisconnectDuringReconnectBackoffCancelsReconnect() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper()
        autoRespondRegistered(transport: transport)
        let client = makeClient(
            transport: transport,
            sleeper: sleeper,
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)

        transport.enqueueFailure(WebOSError.connectionFailed(underlying: "socket dropped"))
        #expect(await pollUntil {
            await client.connectionState == .reconnecting(attempt: 1, nextDelaySeconds: 0.5)
        })
        #expect(await pollUntil {
            sleeper.activeSleepCount(forSeconds: 0.5) == 1
                && sleeper.activeSleepCount(forSeconds: 15.0) == 0
        })
        #expect(transport.connectedURLs.count == 1)

        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
        #expect(await pollUntil { sleeper.activeSleepCount(forSeconds: 0.5) == 0 })
        #expect(transport.pendingReceiveWaiterCount == 0)

        await drainScheduler(yields: 500)
        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.pendingReceiveWaiterCount == 0)
    }

    // MARK: - Generation / Stale Socket Isolation

    @Test func staleFrameFromOldSocketAfterProfileSwitchDoesNotMutateTVState() async throws {
        let transport = MockWebSocketTransport()
        transport.cancelsPendingReceivesOnDisconnect = false
        autoRespondRegistered(transport: transport, volume: 18)
        let client = makeClient(transport: transport, sleeper: RecordingSleeper())

        try await client.connect(to: profile)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })
        #expect(await client.tvState.volume == VolumeState(level: 18, isMuted: false))

        try await client.connect(to: otherProfile)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 2 })
        #expect(await client.tvState.volume == VolumeState(level: 18, isMuted: false))

        let stale = SSAPEnvelope(
            id: "stale-frame",
            type: .response,
            uri: SSAPURI.getVolume,
            payload: ["volume": .int(99), "muted": .bool(true)]
        )
        #expect(transport.deliverStaleFrame(try SSAPCodec.encode(stale)))
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })
        await drainScheduler()

        #expect(await client.tvState.volume == VolumeState(level: 18, isMuted: false))
        #expect(await client.connectionState == .connected)
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.disconnectCount == 2)

        let fresh = SSAPEnvelope(
            id: "fresh-frame",
            type: .response,
            uri: SSAPURI.getVolume,
            payload: ["volume": .int(42), "muted": .bool(false)]
        )
        transport.enqueueInbound(try SSAPCodec.encode(fresh))
        #expect(await pollUntil {
            await client.tvState.volume == VolumeState(level: 42, isMuted: false)
        })
        #expect(await client.connectionState == .connected)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })

        transport.cancelsPendingReceivesOnDisconnect = true
        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
        #expect(transport.pendingReceiveWaiterCount == 0)
    }

    @Test func staleFrameAfterManualDisconnectDoesNotMutateTVState() async throws {
        let transport = MockWebSocketTransport()
        transport.cancelsPendingReceivesOnDisconnect = false
        autoRespondRegistered(transport: transport, volume: 18)
        let client = makeClient(transport: transport, sleeper: RecordingSleeper())

        try await client.connect(to: profile)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })
        #expect(await client.tvState.volume == VolumeState(level: 18, isMuted: false))

        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
        let disconnectsAfterDisconnect = transport.disconnectCount

        let stale = SSAPEnvelope(
            id: "stale-after-disconnect",
            type: .response,
            uri: SSAPURI.getVolume,
            payload: ["volume": .int(99), "muted": .bool(true)]
        )
        #expect(transport.deliverStaleFrame(try SSAPCodec.encode(stale)))
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 0 })
        await drainScheduler()

        #expect(await client.tvState.volume == VolumeState(level: 18, isMuted: false))
        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.disconnectCount == disconnectsAfterDisconnect)
    }

    @Test func staleReceiveFailureFromOldSocketAfterProfileSwitchDoesNotReconnect() async throws {
        let transport = MockWebSocketTransport()
        transport.cancelsPendingReceivesOnDisconnect = false
        autoRespondRegistered(transport: transport, volume: 18)
        let client = makeClient(transport: transport, sleeper: RecordingSleeper())

        try await client.connect(to: profile)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })

        try await client.connect(to: otherProfile)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 2 })
        let disconnectsAfterSwitch = transport.disconnectCount

        #expect(transport.deliverStaleFailure(WebOSError.connectionFailed(underlying: "old socket lost")))
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })
        await drainScheduler()

        #expect(await client.connectionState == .connected)
        #expect(await client.activeProfile == otherProfile)
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.disconnectCount == disconnectsAfterSwitch)

        let fresh = SSAPEnvelope(
            id: "fresh-after-stale-error",
            type: .response,
            uri: SSAPURI.getVolume,
            payload: ["volume": .int(33), "muted": .bool(false)]
        )
        transport.enqueueInbound(try SSAPCodec.encode(fresh))
        #expect(await pollUntil {
            await client.tvState.volume == VolumeState(level: 33, isMuted: false)
        })
        #expect(await client.connectionState == .connected)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })

        transport.cancelsPendingReceivesOnDisconnect = true
        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
        #expect(transport.pendingReceiveWaiterCount == 0)
    }

    @Test func staleReceiveFailureAfterManualDisconnectDoesNotReconnect() async throws {
        let transport = MockWebSocketTransport()
        transport.cancelsPendingReceivesOnDisconnect = false
        autoRespondRegistered(transport: transport)
        let client = makeClient(transport: transport, sleeper: RecordingSleeper())

        try await client.connect(to: profile)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })

        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
        let disconnectsAfterDisconnect = transport.disconnectCount

        #expect(transport.deliverStaleFailure(WebOSError.connectionFailed(underlying: "late failure")))
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 0 })
        await drainScheduler()

        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.disconnectCount == disconnectsAfterDisconnect)
    }

    // MARK: - Keepalive Timeout Classification

    @Test func keepalivePingTimeoutCancelsPingAndSchedulesReconnect() async throws {
        let transport = MockWebSocketTransport()
        let sleeper = RecordingSleeper(immediateThresholds: 1.0)
        autoRespondRegistered(transport: transport)
        let client = makeClient(
            transport: transport,
            sleeper: sleeper,
            configuration: WebOSClientConfiguration(
                keepaliveTimeoutSeconds: 1.0,
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 2.0, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)

        transport.pingHandler = {
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                throw WebOSError.cancelled
            }
        }

        let alive = await client.sendKeepalivePing()
        #expect(!alive)
        #expect(await client.connectionState == .reconnecting(attempt: 1, nextDelaySeconds: 2.0))
        #expect(transport.connectedURLs.count == 1)

        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
        transport.pingHandler = nil
    }
}
