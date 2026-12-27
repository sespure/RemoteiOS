// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Testing
@testable import WebOSClient

@Suite("Transport Cancellation Handling")
struct TransportCancellationTests {
    private let profile = TVProfile(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
        name: "Living Room OLED",
        host: "192.168.1.42",
        port: 3001,
        useTLS: true
    )

    private func autoRespondRegistered(transport: MockWebSocketTransport) {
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
                let response = SSAPEnvelope(
                    id: id,
                    type: .response,
                    uri: env.uri,
                    payload: ["returnValue": .bool(true)]
                )
                if let json = try? SSAPCodec.encode(response) {
                    mock.enqueueInbound(json)
                }
            default:
                break
            }
        }
    }

    @Test func spontaneousReceiveCancelledErrorFailsCleanlyWithoutReconnect() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0),
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)
        let disconnectsAfterConnect = transport.disconnectCount

        transport.enqueueFailure(WebOSError.cancelled)
        let enteredFailed = await pollUntil {
            await client.connectionState == .failed(.cancelled)
        }
        #expect(enteredFailed)
        #expect(await client.connectionState == .failed(.cancelled))
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.disconnectCount == disconnectsAfterConnect + 1)
        #expect(transport.pendingReceiveWaiterCount == 0)

        await drainScheduler()
        #expect(await client.connectionState == .failed(.cancelled))
        #expect(transport.connectedURLs.count == 1)
    }

    @Test func spontaneousRawCancellationErrorInReceiveFailsCleanlyWithoutReconnect() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0),
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)
        let disconnectsAfterConnect = transport.disconnectCount

        transport.enqueueFailure(CancellationError())
        #expect(await pollUntil {
            await client.connectionState == .failed(.cancelled)
        })
        #expect(await client.connectionState == .failed(.cancelled))
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.disconnectCount == disconnectsAfterConnect + 1)
        #expect(transport.pendingReceiveWaiterCount == 0)

        await drainScheduler()
        #expect(await client.connectionState == .failed(.cancelled))
        #expect(transport.connectedURLs.count == 1)
    }

    @Test func spontaneousKeepaliveCancellationErrorFailsCleanlyWithoutReconnect() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0),
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)
        let disconnectsAfterConnect = transport.disconnectCount
        transport.pingError = CancellationError()

        let alive = await client.sendKeepalivePing()
        #expect(!alive)
        #expect(await client.connectionState == .failed(.cancelled))
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.disconnectCount == disconnectsAfterConnect + 1)
        #expect(transport.pendingReceiveWaiterCount == 0)

        await drainScheduler()
        #expect(await client.connectionState == .failed(.cancelled))
        #expect(transport.connectedURLs.count == 1)
    }

    @Test func spontaneousKeepalivePingCancelledErrorFailsCleanlyWithoutReconnect() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0)
        )

        try await client.connect(to: profile)
        #expect(await client.connectionState == .connected)
        let disconnectsAfterConnect = transport.disconnectCount
        transport.pingError = WebOSError.cancelled

        let alive = await client.sendKeepalivePing()
        #expect(!alive)
        #expect(await client.connectionState == .failed(.cancelled))
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.disconnectCount == disconnectsAfterConnect + 1)
        #expect(transport.pendingReceiveWaiterCount == 0)

        await drainScheduler()
        #expect(await client.connectionState == .failed(.cancelled))
        #expect(transport.connectedURLs.count == 1)
    }

    @Test func intentionalReceiveCancellationAfterDisconnectIsBenign() async throws {
        let transport = MockWebSocketTransport()
        transport.cancelsPendingReceivesOnDisconnect = false
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0)
        )

        try await client.connect(to: profile)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })

        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
        let disconnectsAfterDisconnect = transport.disconnectCount

        #expect(transport.deliverStaleFailure(WebOSError.cancelled))
        await drainScheduler()
        #expect(transport.pendingReceiveWaiterCount == 0)
        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.disconnectCount == disconnectsAfterDisconnect)
    }

    @Test func intentionalKeepalivePingCancellationByTaskCancelIsBenign() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0)
        )

        try await client.connect(to: profile)
        let disconnectsAfterConnect = transport.disconnectCount
        transport.pingHandler = {
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                throw WebOSError.cancelled
            }
        }

        let pingTask = Task<Bool, any Error> {
            await client.sendKeepalivePing()
        }
        #expect(await pollUntil { transport.pingCount == 1 })
        pingTask.cancel()

        var alive: Bool?
        switch await awaitBounded(pingTask) {
        case .completed(.success(let value)):
            alive = value
        default:
            alive = nil
        }
        #expect(alive == false)
        #expect(await client.connectionState == .connected)
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.disconnectCount == disconnectsAfterConnect)

        transport.pingHandler = nil
        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
    }

    @Test func intentionalKeepalivePingCancellationAfterDisconnectIsBenign() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0)
        )

        try await client.connect(to: profile)
        let gate = AsyncGate()
        transport.pingHandler = {
            try await gate.wait()
        }

        let pingTask = Task<Bool, any Error> {
            await client.sendKeepalivePing()
        }
        #expect(await pollUntil { transport.pingCount == 1 })

        await client.disconnect()
        let disconnectsAfterDisconnect = transport.disconnectCount
        await gate.resolve(.failure(WebOSError.cancelled))

        var alive: Bool?
        switch await awaitBounded(pingTask) {
        case .completed(.success(let value)):
            alive = value
        default:
            alive = nil
        }
        #expect(alive == false)
        await drainScheduler()
        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.disconnectCount == disconnectsAfterDisconnect)
        transport.pingHandler = nil
    }

    @Test func switchingProfileWithPendingReceiveDoesNotFail() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0)
        )

        try await client.connect(to: profile)
        let otherProfile = TVProfile(name: "Bedroom TV", host: "10.0.0.7", port: 3000, useTLS: false)
        try await client.connect(to: otherProfile)
        await drainScheduler()

        #expect(await client.connectionState == .connected)
        #expect(await client.activeProfile == otherProfile)
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.connectedURLs.last?.0.absoluteString == "ws://10.0.0.7:3000")
        #expect(transport.connectedURLs.last?.1 == "10.0.0.7")

        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
    }

    @Test func staleReceiveCancelledErrorAfterProfileSwitchIsBenign() async throws {
        let transport = MockWebSocketTransport()
        transport.cancelsPendingReceivesOnDisconnect = false
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0)
        )

        try await client.connect(to: profile)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })

        let otherProfile = TVProfile(name: "Bedroom TV", host: "10.0.0.7", port: 3000, useTLS: false)
        try await client.connect(to: otherProfile)
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 2 })
        let disconnectsAfterSwitch = transport.disconnectCount

        #expect(transport.deliverStaleFailure(WebOSError.cancelled))
        #expect(await pollUntil { transport.pendingReceiveWaiterCount == 1 })
        await drainScheduler()

        #expect(await client.connectionState == .connected)
        #expect(await client.activeProfile == otherProfile)
        #expect(transport.connectedURLs.count == 2)
        #expect(transport.disconnectCount == disconnectsAfterSwitch)

        transport.cancelsPendingReceivesOnDisconnect = true
        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
    }

    @Test func manualDisconnectWithPendingReceiveStaysDisconnected() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(
            transport: transport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 1.0)
        )

        try await client.connect(to: profile)
        await client.disconnect()
        await drainScheduler()

        #expect(await client.connectionState == .disconnected)
        #expect(transport.connectedURLs.count == 1)
        #expect(transport.pendingReceiveWaiterCount == 0)
    }
}
