// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation
import Testing
@testable import WebOSClient

@Suite("WebOSClient State Machine")
struct WebOSClientTests {
    private let profile = TVProfile(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
        name: "Living Room OLED",
        host: "192.168.1.42",
        port: 3001,
        useTLS: true
    )

    private func autoRespondRegistered(
        transport: MockWebSocketTransport,
        emitPromptFirst: Bool = false,
        issuedKey: String = "issued-key-123"
    ) {
        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id else { return }
            switch env.type {
            case .register:
                if emitPromptFirst {
                    let prompt = SSAPEnvelope(
                        id: id,
                        type: .response,
                        payload: ["pairingType": .string("PROMPT"), "returnValue": .bool(true)]
                    )
                    if let json = try? SSAPCodec.encode(prompt) { mock.enqueueInbound(json) }
                }
                let registered = SSAPEnvelope(
                    id: id,
                    type: .registered,
                    payload: ["client-key": .string(issuedKey)]
                )
                if let json = try? SSAPCodec.encode(registered) { mock.enqueueInbound(json) }
            case .subscribe, .request:
                let payload = Self.cannedPayload(for: env.uri)
                let response = SSAPEnvelope(id: id, type: .response, uri: env.uri, payload: payload)
                if let json = try? SSAPCodec.encode(response) { mock.enqueueInbound(json) }
            default:
                break
            }
        }
    }

    private static func cannedPayload(for uri: String?) -> [String: JSONValue] {
        switch uri {
        case SSAPURI.getVolume:
            return ["volume": .int(18), "muted": .bool(false)]
        case SSAPURI.getForegroundAppInfo:
            return ["appId": .string("com.webos.app.livetv")]
        case SSAPURI.getPowerState:
            return ["state": .string("Active")]
        case SSAPURI.getCurrentChannel:
            return ["channelNumber": .string("7"), "channelName": .string("News")]
        case SSAPURI.listLaunchPoints:
            return [
                "launchPoints": .array([
                    .object(["id": .string("netflix"), "title": .string("Netflix")])
                ])
            ]
        case SSAPURI.getExternalInputList:
            return [
                "devices": .array([
                    .object(["id": .string("HDMI_1"), "label": .string("HDMI 1"), "connected": .bool(true)])
                ])
            ]
        case SSAPURI.getPointerInputSocket:
            return ["socketPath": .string("wss://192.168.1.42:3001/resources/pointer")]
        default:
            return ["returnValue": .bool(true)]
        }
    }

    @Test func pairingHandshakeSavesClientKeyAndSubscribesDefaultURIs() async throws {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        autoRespondRegistered(transport: transport, emitPromptFirst: true, issuedKey: "tv-key-abc")

        let client = WebOSClient(
            transport: transport,
            keychain: keychain,
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 0.5)
        )

        try await client.connect(to: profile)

        #expect(await client.connectionState == .connected)
        #expect(try keychain.readString(forAccount: profile.keychainAccount) == "tv-key-abc")

        let subscribedURIs = Set(transport.allSentEnvelopes.filter { $0.type == .subscribe }.compactMap(\.uri))
        #expect(subscribedURIs == Set(SSAPURI.defaultSubscriptions))

        let state = await client.tvState
        #expect(state.volume == VolumeState(level: 18, isMuted: false))
        #expect(state.foregroundAppID == "com.webos.app.livetv")
        #expect(state.powerState == .active)
        #expect(state.currentChannelNumber == "7")
        #expect(state.currentChannelName == "News")

        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
    }

    @Test func reconnectUsesSavedClientKey() async throws {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        try keychain.saveString("saved-key-999", forAccount: profile.keychainAccount)
        autoRespondRegistered(transport: transport, issuedKey: "saved-key-999")

        let client = WebOSClient(transport: transport, keychain: keychain, sleeper: RecordingSleeper())
        try await client.connect(to: profile)

        let registerEnv = transport.allSentEnvelopes.first { $0.type == .register }
        #expect(registerEnv?.payload?["client-key"]?.stringValue == "saved-key-999")
        await client.disconnect()
    }

    @Test func rejectsPairingWithoutSavedKey() async {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id, env.type == .register else { return }
            let error = SSAPEnvelope(id: id, type: .error, error: "403 Error: pairing rejected")
            if let json = try? SSAPCodec.encode(error) { mock.enqueueInbound(json) }
        }

        let client = WebOSClient(transport: transport, keychain: keychain, sleeper: RecordingSleeper())
        await #expect(throws: WebOSError.pairingRejected) {
            try await client.connect(to: profile)
        }
        #expect(await client.connectionState == .failed(.pairingRejected))
    }

    @Test func expiredSavedKeyIsDeletedFromKeychain() async throws {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        try keychain.saveString("stale-key", forAccount: profile.keychainAccount)
        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id, env.type == .register else { return }
            let error = SSAPEnvelope(id: id, type: .error, error: "403 Error: rejected")
            if let json = try? SSAPCodec.encode(error) { mock.enqueueInbound(json) }
        }

        let client = WebOSClient(transport: transport, keychain: keychain, sleeper: RecordingSleeper())
        await #expect(throws: WebOSError.clientKeyExpired) {
            try await client.connect(to: profile)
        }
        #expect(try keychain.readString(forAccount: profile.keychainAccount) == nil)
    }

    @Test func commandAndPairingTimeoutsFireDeterministically() async throws {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        let sleeper = RecordingSleeper(immediateThresholds: 60.0)

        let client = WebOSClient(
            transport: transport,
            keychain: keychain,
            sleeper: sleeper,
            configuration: WebOSClientConfiguration(commandTimeoutSeconds: 6.0, pairingTimeoutSeconds: 60.0)
        )

        await #expect(throws: WebOSError.pairingTimedOut) {
            try await client.connect(to: profile)
        }
        #expect(sleeper.durations.contains(60.0))
    }

    @Test func commandTimeoutReturnsRequestTimedOut() async throws {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        let sleeper = RecordingSleeper(immediateThresholds: 6.0)
        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id else { return }
            if env.type == .register {
                let reg = SSAPEnvelope(id: id, type: .registered, payload: ["client-key": .string("k")])
                if let json = try? SSAPCodec.encode(reg) { mock.enqueueInbound(json) }
            }
            // Intentionally drop all request/subscribe replies to trigger timeout.
        }

        let client = WebOSClient(
            transport: transport,
            keychain: keychain,
            sleeper: sleeper,
            configuration: WebOSClientConfiguration(commandTimeoutSeconds: 6.0, pairingTimeoutSeconds: 60.0)
        )
        try await client.connect(to: profile)

        await #expect(throws: WebOSError.requestTimedOut(uri: SSAPURI.volumeUp)) {
            _ = try await client.sendCommand(.volumeUp)
        }
        await client.disconnect()
    }

    @Test func parsesAppsInputsAndPointerSocketPath() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(transport: transport, keychain: InMemoryKeychainStore(), sleeper: RecordingSleeper())
        try await client.connect(to: profile)

        _ = try await client.sendCommand(.listLaunchPoints)
        _ = try await client.sendCommand(.listExternalInputs)
        let pointerPath = try await client.requestPointerSocketPath()

        let state = await client.tvState
        #expect(state.apps == [AppInfo(id: "netflix", title: "Netflix")])
        #expect(state.inputs == [InputInfo(id: "HDMI_1", label: "HDMI 1", isConnected: true)])
        #expect(pointerPath == "wss://192.168.1.42:3001/resources/pointer")
        await client.disconnect()
    }

    @Test func pointerButtonCommandWithoutSocketThrowsUnavailable() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(transport: transport, keychain: InMemoryKeychainStore(), sleeper: RecordingSleeper())
        try await client.connect(to: profile)

        #expect(RemoteCommand.ok.pointerButtonName == "ENTER")
        await #expect(throws: WebOSError.pointerSocketUnavailable) {
            _ = try await client.sendCommand(.ok)
        }
        await client.disconnect()
    }

    @Test func setBrightnessSendsClampedPictureSettings() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(transport: transport, keychain: InMemoryKeychainStore(), sleeper: RecordingSleeper())
        try await client.connect(to: profile)
        transport.resetSentFrames()

        _ = try await client.sendCommand(.setBrightness(150))
        #expect(transport.lastSentEnvelope?.uri == SSAPURI.setSystemSettings)
        #expect(transport.lastSentEnvelope?.payload?["category"] == .string("picture"))
        #expect(transport.lastSentEnvelope?.payload?["settings"]?.objectValue?["brightness"] == .string("100"))

        _ = try await client.sendCommand(.setBrightness(-5))
        #expect(transport.lastSentEnvelope?.uri == SSAPURI.setSystemSettings)
        #expect(transport.lastSentEnvelope?.payload?["settings"]?.objectValue?["brightness"] == .string("0"))

        _ = try await client.sendCommand(.setBrightness(42))
        #expect(transport.lastSentEnvelope?.uri == SSAPURI.setSystemSettings)
        #expect(transport.lastSentEnvelope?.payload?["category"] == .string("picture"))
        #expect(transport.lastSentEnvelope?.payload?["settings"]?.objectValue?["brightness"] == .string("42"))

        #expect(RemoteCommand.setBrightness(42).pointerButtonName == nil)
        await client.disconnect()
    }

    @Test func brightnessAuthorizationFailureSuggestsRepairWithoutDeletingSavedKey() async throws {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        try keychain.saveString("stored-test-key", forAccount: profile.keychainAccount)
        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id else { return }
            switch env.type {
            case .register:
                let registered = SSAPEnvelope(id: id, type: .registered)
                if let json = try? SSAPCodec.encode(registered) { mock.enqueueInbound(json) }
            case .subscribe, .request:
                let error: SSAPEnvelope
                if env.uri == SSAPURI.setSystemSettings {
                    error = SSAPEnvelope(id: id, type: .error, error: "404 No such service")
                } else if env.uri == SSAPURI.setSystemSettingsFallback {
                    error = SSAPEnvelope(id: id, type: .error, error: "401 Access denied")
                } else {
                    error = SSAPEnvelope(id: id, type: .response, uri: env.uri, payload: Self.cannedPayload(for: env.uri))
                }
                if let json = try? SSAPCodec.encode(error) { mock.enqueueInbound(json) }
            default:
                break
            }
        }

        let client = WebOSClient(transport: transport, keychain: keychain, sleeper: RecordingSleeper())
        try await client.connect(to: profile)
        transport.resetSentFrames()
        await #expect(throws: WebOSError.authorizationRequired(code: 401, message: "401 Access denied")) {
            _ = try await client.sendCommand(.setBrightness(40))
        }
        #expect(transport.allSentEnvelopes.compactMap(\.uri) == [
            SSAPURI.setSystemSettings,
            SSAPURI.setSystemSettingsFallback
        ])
        #expect(try keychain.readString(forAccount: profile.keychainAccount) == "stored-test-key")
        await client.disconnect()
    }

    @Test func screenCommandsPublishPowerStateTransitions() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let client = WebOSClient(transport: transport, keychain: InMemoryKeychainStore(), sleeper: RecordingSleeper())
        try await client.connect(to: profile)

        #expect(await client.tvState.powerState == .active)
        _ = try await client.sendCommand(.screenOff)
        #expect(await client.tvState.powerState == .screenOff)
        _ = try await client.sendCommand(.screenOn)
        #expect(await client.tvState.powerState == .active)

        await client.disconnect()
    }

    @Test func screenOffAuthorizationFailureSuggestsRepairWithoutDeletingSavedKey() async throws {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        try keychain.saveString("stored-test-key", forAccount: profile.keychainAccount)
        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id else { return }
            switch env.type {
            case .register:
                let registered = SSAPEnvelope(id: id, type: .registered)
                if let json = try? SSAPCodec.encode(registered) { mock.enqueueInbound(json) }
            case .subscribe, .request:
                let reply: SSAPEnvelope
                if env.uri == SSAPURI.turnOffScreen {
                    reply = SSAPEnvelope(id: id, type: .error, error: "401 insufficient permissions")
                } else {
                    reply = SSAPEnvelope(
                        id: id,
                        type: .response,
                        uri: env.uri,
                        payload: Self.cannedPayload(for: env.uri)
                    )
                }
                if let json = try? SSAPCodec.encode(reply) { mock.enqueueInbound(json) }
            default:
                break
            }
        }

        let client = WebOSClient(transport: transport, keychain: keychain, sleeper: RecordingSleeper())
        try await client.connect(to: profile)
        #expect(await client.tvState.powerState == .active)
        transport.resetSentFrames()
        await #expect(throws: WebOSError.authorizationRequired(code: 401, message: "401 insufficient permissions")) {
            _ = try await client.sendCommand(.screenOff)
        }
        #expect(transport.allSentEnvelopes.compactMap(\.uri) == [SSAPURI.turnOffScreen])
        #expect(try keychain.readString(forAccount: profile.keychainAccount) == "stored-test-key")
        #expect(await client.tvState.powerState == .active)
        await client.disconnect()
    }

    @Test func screenOnAuthorizationFailureSuggestsRepairWithoutDeletingSavedKey() async throws {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        try keychain.saveString("stored-test-key", forAccount: profile.keychainAccount)
        transport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id else { return }
            switch env.type {
            case .register:
                let registered = SSAPEnvelope(id: id, type: .registered)
                if let json = try? SSAPCodec.encode(registered) { mock.enqueueInbound(json) }
            case .subscribe, .request:
                let reply: SSAPEnvelope
                if env.uri == SSAPURI.turnOnScreen {
                    reply = SSAPEnvelope(id: id, type: .error, error: "401 insufficient permissions")
                } else {
                    reply = SSAPEnvelope(
                        id: id,
                        type: .response,
                        uri: env.uri,
                        payload: Self.cannedPayload(for: env.uri)
                    )
                }
                if let json = try? SSAPCodec.encode(reply) { mock.enqueueInbound(json) }
            default:
                break
            }
        }

        let client = WebOSClient(transport: transport, keychain: keychain, sleeper: RecordingSleeper())
        try await client.connect(to: profile)
        _ = try await client.sendCommand(.screenOff)
        #expect(await client.tvState.powerState == .screenOff)
        transport.resetSentFrames()
        await #expect(throws: WebOSError.authorizationRequired(code: 401, message: "401 insufficient permissions")) {
            _ = try await client.sendCommand(.screenOn)
        }
        #expect(transport.allSentEnvelopes.compactMap(\.uri) == [SSAPURI.turnOnScreen])
        #expect(try keychain.readString(forAccount: profile.keychainAccount) == "stored-test-key")
        #expect(await client.tvState.powerState == .screenOff)
        await client.disconnect()
    }

    @Test func screenCommandNonAuthorizationFailureRemainsTVErrorWithoutChangingPowerState() async throws {
        let transport = MockWebSocketTransport()
        autoRespondRegistered(transport: transport)
        let handled = transport.onSend
        transport.onSend = { text, mock in
            if let env = try? SSAPCodec.decode(text),
               env.uri == SSAPURI.turnOffScreen || env.uri == SSAPURI.turnOnScreen,
               let id = env.id {
                let error = SSAPEnvelope(id: id, type: .error, error: "500 Internal Server Error")
                if let json = try? SSAPCodec.encode(error) { mock.enqueueInbound(json) }
                return
            }
            handled?(text, mock)
        }

        let client = WebOSClient(transport: transport, keychain: InMemoryKeychainStore(), sleeper: RecordingSleeper())
        try await client.connect(to: profile)
        #expect(await client.tvState.powerState == .active)

        await #expect(throws: WebOSError.tvError(code: 500, message: "500 Internal Server Error")) {
            _ = try await client.sendCommand(.screenOff)
        }
        #expect(await client.tvState.powerState == .active)

        await #expect(throws: WebOSError.tvError(code: 500, message: "500 Internal Server Error")) {
            _ = try await client.sendCommand(.screenOn)
        }
        #expect(await client.tvState.powerState == .active)
        await client.disconnect()
    }

    @Test func keepaliveFailureTriggersReconnectAndResubscribes() async throws {
        let transport = MockWebSocketTransport()
        let keychain = InMemoryKeychainStore()
        autoRespondRegistered(transport: transport)
        let sleeper = RecordingSleeper(immediateThresholds: 2.0)

        let client = WebOSClient(
            transport: transport,
            keychain: keychain,
            sleeper: sleeper,
            randomSource: FixedRandomSource(value: 1.0),
            configuration: WebOSClientConfiguration(
                reconnectPolicy: ReconnectPolicy(baseDelaySeconds: 0.5, maxDelaySeconds: 15.0, maxAttempts: 3)
            )
        )

        try await client.connect(to: profile)
        transport.resetSentFrames()

        transport.pingError = WebOSError.disconnected
        let alive = await client.sendKeepalivePing()
        #expect(!alive)

        // Poll briefly for the reconnect task and subscription restoration to complete.
        var resubscribed: Set<String> = []
        for _ in 0..<200 {
            resubscribed = Set(transport.allSentEnvelopes.filter { $0.type == .subscribe }.compactMap(\.uri))
            if await client.connectionState == .connected && resubscribed == Set(SSAPURI.defaultSubscriptions) {
                break
            }
            try await Task.sleep(for: .milliseconds(5))
        }

        #expect(await client.connectionState == .connected)
        #expect(resubscribed == Set(SSAPURI.defaultSubscriptions))
        await client.disconnect()
    }

    @Test func rejectsPublicIPBeforeOpeningTransport() async {
        let transport = MockWebSocketTransport()
        let client = WebOSClient(transport: transport, keychain: InMemoryKeychainStore(), sleeper: RecordingSleeper())
        let badProfile = TVProfile(name: "Remote TV", host: "8.8.8.8", port: 3001, useTLS: true)

        await #expect(throws: WebOSError.nonPrivateAddress("8.8.8.8")) {
            try await client.connect(to: badProfile)
        }
        #expect(transport.connectedURLs.isEmpty)
    }
}
