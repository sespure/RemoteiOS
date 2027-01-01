// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation
import Testing
@testable import WebOSClient

// MARK: - Test doubles

private final class InMemoryDataStore: KeyValueDataStore, @unchecked Sendable {
    private let lock = NSLock()
    private var dataMap: [String: Data] = [:]
    private var stringMap: [String: String] = [:]

    func data(forKey key: String) -> Data? { lock.withLock { dataMap[key] } }

    func set(_ data: Data?, forKey key: String) {
        lock.withLock { dataMap[key] = data }
    }

    func string(forKey key: String) -> String? { lock.withLock { stringMap[key] } }

    func setString(_ value: String?, forKey key: String) {
        lock.withLock { stringMap[key] = value }
    }
}

private final class RecordingWakeOnLANSender: WakeOnLANSender, @unchecked Sendable {
    struct Call: Sendable, Equatable {
        let macAddress: String
        let host: String
        let port: UInt16
        let retries: Int
        let retryIntervalSeconds: Double
    }

    private let lock = NSLock()
    private var recordedCalls: [Call] = []
    private var recordedError: (any Error)?
    private var gate: AsyncGate?

    var errorToThrow: (any Error)? {
        get { lock.withLock { recordedError } }
        set { lock.withLock { recordedError = newValue } }
    }

    var suspensionGate: AsyncGate? {
        get { lock.withLock { gate } }
        set { lock.withLock { gate = newValue } }
    }

    var calls: [Call] {
        lock.withLock { recordedCalls }
    }

    func sendMagicPacket(
        macAddress: String,
        toStaticIP host: String,
        port: UInt16,
        retries: Int,
        retryIntervalSeconds: Double
    ) async throws {
        let call = Call(
            macAddress: macAddress,
            host: host,
            port: port,
            retries: retries,
            retryIntervalSeconds: retryIntervalSeconds
        )
        let state: (any Error?, AsyncGate?) = lock.withLock {
            recordedCalls.append(call)
            return (recordedError, gate)
        }
        if let gate = state.1 {
            try await gate.wait()
        }
        if let error = state.0 {
            throw error
        }
    }
}

private struct SampleFailure: Error, LocalizedError, Sendable {
    var errorDescription: String? { "sample failure" }
}

private struct WeakStoreReference {
    weak var value: WebOSStore?

    init(_ store: WebOSStore) {
        self.value = store
    }
}

// MARK: - Helpers

private let defaultProfileID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!

private func makeProfile(
    id: UUID = defaultProfileID,
    name: String = "Living Room OLED",
    host: String = "192.168.1.42",
    port: Int = 3001,
    useTLS: Bool = true,
    macAddress: String? = "AA:BB:CC:DD:EE:01",
    alwaysReady: Bool = false
) -> TVProfile {
    TVProfile(
        id: id,
        name: name,
        host: host,
        port: port,
        useTLS: useTLS,
        macAddress: macAddress,
        alwaysReady: alwaysReady
    )
}

private func cannedPayload(for uri: String?) -> [String: JSONValue] {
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

private func autoRespondRegistered(_ text: String, _ mock: MockWebSocketTransport) {
    guard let env = try? SSAPCodec.decode(text), let id = env.id else { return }
    switch env.type {
    case .register:
        let registered = SSAPEnvelope(
            id: id,
            type: .registered,
            payload: ["client-key": .string("issued-key-123")]
        )
        if let json = try? SSAPCodec.encode(registered) {
            mock.enqueueInbound(json)
        }
    case .subscribe, .request:
        let response = SSAPEnvelope(
            id: id,
            type: .response,
            uri: env.uri,
            payload: cannedPayload(for: env.uri)
        )
        if let json = try? SSAPCodec.encode(response) {
            mock.enqueueInbound(json)
        }
    default:
        break
    }
}

@MainActor
private struct StoreHarness {
    let store: WebOSStore
    let primaryTransport: MockWebSocketTransport
    let pointerTransport: MockWebSocketTransport
    let keychain: InMemoryKeychainStore
    let profileStore: TVProfileStore
    let dataStore: InMemoryDataStore
    let wakeSender: RecordingWakeOnLANSender
    let sleeper: RecordingSleeper

    init(
        dataStore: InMemoryDataStore? = nil,
        profileStore: TVProfileStore? = nil,
        wakeSender: RecordingWakeOnLANSender = RecordingWakeOnLANSender(),
        sleeper: RecordingSleeper = RecordingSleeper(immediateThresholds: 0),
        clientConfiguration: WebOSClientConfiguration = WebOSClientConfiguration()
    ) {
        let resolvedDataStore = dataStore ?? InMemoryDataStore()
        let resolvedProfileStore = profileStore ?? TVProfileStore(store: resolvedDataStore)
        let primary = MockWebSocketTransport()
        let pointer = MockWebSocketTransport()
        primary.onSend = { text, mock in
            autoRespondRegistered(text, mock)
        }
        let keychain = InMemoryKeychainStore()
        let store = WebOSStore(
            transport: primary,
            pointerTransport: pointer,
            keychain: keychain,
            profileStore: resolvedProfileStore,
            dataStore: resolvedDataStore,
            wakeOnLAN: wakeSender,
            sleeper: sleeper,
            randomSource: FixedRandomSource(value: 0.5),
            pointerConfiguration: PointerInputConfiguration(),
            clientConfiguration: clientConfiguration
        )
        self.store = store
        self.primaryTransport = primary
        self.pointerTransport = pointer
        self.keychain = keychain
        self.profileStore = resolvedProfileStore
        self.dataStore = resolvedDataStore
        self.wakeSender = wakeSender
        self.sleeper = sleeper
    }
}

/// Polls MainActor-isolated store state by yielding the executor (no wall-clock sleeps).
@MainActor
private func pollStore(until condition: () -> Bool) async -> Bool {
    for _ in 0..<10_000 {
        if condition() { return true }
        await Task.yield()
    }
    return condition()
}

// MARK: - Tests

@Suite("WebOSStore")
@MainActor
struct WebOSStoreTests {
    // MARK: - 1. Bootstrap & observation

    @Test func bootstrapLoadsProfilesStartsObservationAndShutdownStops() async throws {
        let dataStore = InMemoryDataStore()
        let profileStore = TVProfileStore(store: dataStore)
        let profile = makeProfile()
        try await profileStore.save(profile)
        let harness = StoreHarness(dataStore: dataStore, profileStore: profileStore)

        #expect(harness.store.profiles.isEmpty)
        #expect(harness.store.activeProfile == nil)
        #expect(!harness.store.isObserving)
        #expect(harness.store.lifecycleState == .active)
        #expect(harness.store.wakeOnLANRetries == UnicastWoLClient.defaultRetries)
        #expect(harness.store.wakeOnLANRetryIntervalSeconds == UnicastWoLClient.defaultRetryIntervalSeconds)

        await harness.store.bootstrap()
        #expect(harness.store.profiles == [profile])
        #expect(harness.store.activeProfile == profile)
        #expect(harness.store.isObserving)
        #expect(harness.store.connectionState == .disconnected)

        // Idempotent re-bootstrap does not duplicate or reset state.
        await harness.store.bootstrap()
        #expect(harness.store.profiles == [profile])
        #expect(harness.store.isObserving)

        #expect(await harness.store.connect())
        #expect(harness.store.connectionState == .connected)
        #expect(harness.store.tvState.volume == VolumeState(level: 18, isMuted: false))

        // Unsolicited subscription frame updates tvState through the observation stream.
        let volumeUpdate = SSAPEnvelope(
            id: "push_volume_1",
            type: .response,
            uri: SSAPURI.getVolume,
            payload: ["volume": .int(42), "muted": .bool(true)]
        )
        harness.primaryTransport.enqueueInbound(try SSAPCodec.encode(volumeUpdate))
        #expect(await pollStore {
            harness.store.tvState.volume == VolumeState(level: 42, isMuted: true)
        })

        // Transport failure transitions the observed connectionState to reconnecting.
        harness.primaryTransport.enqueueFailure(WebOSError.connectionFailed(underlying: "link lost"))
        #expect(await pollStore {
            if case .reconnecting = harness.store.connectionState { return true }
            return false
        })

        let disconnectsBeforeShutdown = harness.primaryTransport.disconnectCount
        await harness.store.shutdown()
        #expect(!harness.store.isObserving)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.disconnectCount > disconnectsBeforeShutdown)

        // Shutdown is safe to call repeatedly.
        await harness.store.shutdown()
        #expect(!harness.store.isObserving)
    }

    // MARK: - 2. Connect success

    @Test func connectSuccessSyncsStatePersistsLastConnectedAndActivatesProfile() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()

        let first = makeProfile(id: UUID(), name: "First TV", host: "192.168.1.10")
        let second = makeProfile(id: UUID(), name: "Second TV", host: "192.168.1.42")
        #expect(await harness.store.saveProfile(first))
        #expect(await harness.store.saveProfile(second))
        #expect(harness.store.activeProfile?.id == first.id)

        let before = Date()
        let connected = await harness.store.connect(to: second)
        #expect(connected)
        #expect(harness.store.activeProfile?.id == second.id)
        #expect(harness.store.profiles.count == 2)
        #expect(harness.store.connectionState == .connected)
        #expect(harness.store.lastError == nil)
        #expect(harness.store.tvState.volume == VolumeState(level: 18, isMuted: false))
        #expect(harness.store.tvState.foregroundAppID == "com.webos.app.livetv")
        #expect(harness.store.tvState.powerState == .active)
        #expect(harness.store.tvState.currentChannelNumber == "7")
        #expect(harness.store.tvState.currentChannelName == "News")
        #expect(harness.store.tvState.apps == [AppInfo(id: "netflix", title: "Netflix")])
        #expect(harness.store.tvState.inputs == [InputInfo(id: "HDMI_1", label: "HDMI 1", isConnected: true)])

        let persistedActive = await harness.profileStore.activeProfile()
        #expect(persistedActive?.id == second.id)
        let persisted = await harness.profileStore.allProfiles().first(where: { $0.id == second.id })
        #expect(persisted?.lastConnectedAt != nil)
        if let lastConnectedAt = persisted?.lastConnectedAt {
            #expect(lastConnectedAt >= before)
        }
        #expect(harness.primaryTransport.connectedURLs.count == 1)
        let firstConnection = harness.primaryTransport.connectedURLs.first
        #expect(firstConnection?.0.absoluteString == "wss://192.168.1.42:3001")
        #expect(firstConnection?.1 == "192.168.1.42")

        // Active profile record in the observable list reflects the persisted timestamp.
        let observableSecond = harness.store.profiles.first(where: { $0.id == second.id })
        #expect(observableSecond?.lastConnectedAt != nil)

        await harness.store.shutdown()
    }

    // MARK: - 3. Connect failures

    @Test func connectWithoutActiveTVReturnsFalse() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()

        #expect(await harness.store.connect() == false)
        #expect(await harness.store.reconnect() == false)
        #expect(harness.store.lastError == nil)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.connectedURLs.isEmpty)

        await harness.store.shutdown()
    }

    @Test func connectFailureMapsTypedErrorAndReconnectClearsStaleError() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()

        let invalid = TVProfile(name: "Public TV", host: "8.8.8.8")
        #expect(await harness.store.connect(to: invalid) == false)
        #expect(harness.store.lastError == .nonPrivateAddress("8.8.8.8"))
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.store.activeProfile == nil)
        #expect(harness.primaryTransport.connectedURLs.isEmpty)

        let profile = makeProfile()
        harness.primaryTransport.connectError = WebOSError.connectionFailed(underlying: "connection refused")
        let failed = await harness.store.connect(to: profile)
        #expect(failed == false)
        #expect(harness.store.lastError == .connectionFailed(underlying: "connection refused"))
        #expect(harness.store.connectionState == .failed(.connectionFailed(underlying: "connection refused")))
        #expect(harness.store.activeProfile?.id == profile.id)

        harness.primaryTransport.connectError = nil
        harness.store.clearLastError()
        #expect(harness.store.lastError == nil)

        #expect(await harness.store.reconnect())
        #expect(harness.store.connectionState == .connected)
        #expect(harness.store.lastError == nil)

        await harness.store.shutdown()
    }

    @Test func connectWrapsNonWebOSErrorsAsConnectionFailed() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        let profile = makeProfile()
        harness.primaryTransport.connectError = SampleFailure()
        let expected = SampleFailure().localizedDescription

        let connected = await harness.store.connect(to: profile)
        #expect(connected == false)
        #expect(harness.store.lastError == .connectionFailed(underlying: expected))
        #expect(harness.store.connectionState == .failed(.connectionFailed(underlying: expected)))

        await harness.store.shutdown()
    }

    @Test func cancelledConnectMapsToCancelledError() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        let profile = makeProfile()

        let task = Task { @MainActor in
            await harness.store.connect(to: profile)
        }
        task.cancel()
        let connected = await task.value

        #expect(connected == false)
        #expect(harness.store.lastError == .cancelled)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.connectedURLs.isEmpty)

        await harness.store.shutdown()
    }

    @Test func clearLastErrorClearsRecordedError() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        #expect(await harness.store.saveProfile(TVProfile(name: "Bad", host: "8.8.8.8")) == false)
        #expect(harness.store.lastError == .nonPrivateAddress("8.8.8.8"))

        harness.store.clearLastError()
        #expect(harness.store.lastError == nil)

        await harness.store.shutdown()
    }

    // MARK: - 4. Profile CRUD

    @Test func saveProfileValidatesAndPersists() async {
        let dataStore = InMemoryDataStore()
        let profileStore = TVProfileStore(store: dataStore)
        let harness = StoreHarness(dataStore: dataStore, profileStore: profileStore)
        await harness.store.bootstrap()

        #expect(await harness.store.saveProfile(TVProfile(name: "Public", host: "8.8.8.8")) == false)
        #expect(harness.store.lastError == .nonPrivateAddress("8.8.8.8"))
        #expect(harness.store.profiles.isEmpty)
        #expect(harness.store.activeProfile == nil)

        #expect(await harness.store.saveProfile(TVProfile(name: "Malformed", host: "not-an-ip")) == false)
        #expect(harness.store.lastError == .invalidAddress("not-an-ip"))
        #expect(harness.store.profiles.isEmpty)

        #expect(await harness.store.saveProfile(TVProfile(name: "Bad Port", host: "192.168.1.42", port: 70000)) == false)
        #expect(harness.store.lastError == .invalidPort(70000))
        #expect(harness.store.profiles.isEmpty)

        #expect(await harness.store.saveProfile(TVProfile(name: "Bad MAC", host: "192.168.1.42", macAddress: "BAD")) == false)
        #expect(harness.store.lastError == .invalidMACAddress("BAD"))
        #expect(harness.store.profiles.isEmpty)

        let valid = makeProfile()
        #expect(await harness.store.saveProfile(valid))
        #expect(harness.store.lastError == nil)
        #expect(harness.store.profiles == [valid])
        #expect(harness.store.activeProfile == valid)

        var renamed = valid
        renamed.name = "Renamed OLED"
        #expect(await harness.store.saveProfile(renamed))
        #expect(harness.store.profiles == [renamed])
        #expect(harness.store.activeProfile == renamed)

        let reloadedStore = TVProfileStore(store: dataStore)
        #expect(await reloadedStore.allProfiles() == [renamed])
        #expect(await reloadedStore.activeProfile() == renamed)

        await harness.store.shutdown()
    }

    @Test func selectProfileSwitchesActiveAndReconnectsOnlyForActiveSession() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()

        let tvA = makeProfile(id: UUID(), name: "TV A", host: "192.168.1.10")
        let tvB = makeProfile(id: UUID(), name: "TV B", host: "192.168.1.20")
        #expect(await harness.store.saveProfile(tvA))
        #expect(await harness.store.saveProfile(tvB))
        #expect(harness.store.activeProfile?.id == tvA.id)

        // Disconnected selection only switches the active profile; no auto-connect.
        await harness.store.selectProfile(id: tvB.id)
        #expect(harness.store.activeProfile?.id == tvB.id)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.connectedURLs.isEmpty)
        #expect(await harness.profileStore.activeProfile()?.id == tvB.id)

        // Connecting to the active profile then selecting another reconnects to the new active TV.
        #expect(await harness.store.connect())
        #expect(harness.store.activeProfile?.id == tvB.id)
        #expect(harness.store.connectionState == .connected)
        #expect(harness.primaryTransport.connectedURLs.count == 1)
        #expect(harness.primaryTransport.connectedURLs.first?.0.absoluteString == "wss://192.168.1.20:3001")

        await harness.store.selectProfile(id: tvA.id)
        #expect(harness.store.activeProfile?.id == tvA.id)
        #expect(harness.store.connectionState == .connected)
        #expect(harness.primaryTransport.connectedURLs.count == 2)
        #expect(harness.primaryTransport.connectedURLs.last?.0.absoluteString == "wss://192.168.1.10:3001")
        #expect(harness.store.lastError == nil)

        // Selecting the already-active connected profile does not reconnect.
        await harness.store.selectProfile(id: tvA.id)
        #expect(harness.primaryTransport.connectedURLs.count == 2)

        // Selecting another profile from a failed state just switches active; no auto-connect.
        await harness.store.disconnect()
        harness.primaryTransport.connectError = WebOSError.connectionFailed(underlying: "offline")
        #expect(await harness.store.connect() == false)
        #expect(harness.store.connectionState == .failed(.connectionFailed(underlying: "offline")))
        #expect(harness.store.activeProfile?.id == tvA.id)
        let connectionsBeforeSelect = harness.primaryTransport.connectedURLs.count
        await harness.store.selectProfile(id: tvB.id)
        #expect(harness.store.activeProfile?.id == tvB.id)
        #expect(harness.store.connectionState == .failed(.connectionFailed(underlying: "offline")))
        #expect(harness.primaryTransport.connectedURLs.count == connectionsBeforeSelect)

        await harness.store.shutdown()
    }

    @Test func deleteProfileDisconnectsActiveConnectedTVAndReloads() async {
        let dataStore = InMemoryDataStore()
        let profileStore = TVProfileStore(store: dataStore)
        let harness = StoreHarness(dataStore: dataStore, profileStore: profileStore)
        await harness.store.bootstrap()

        let tvA = makeProfile(id: UUID(), name: "TV A", host: "192.168.1.10")
        let tvB = makeProfile(id: UUID(), name: "TV B", host: "192.168.1.20")
        #expect(await harness.store.saveProfile(tvA))
        #expect(await harness.store.saveProfile(tvB))
        #expect(await harness.store.connect())
        #expect(harness.store.activeProfile?.id == tvA.id)
        #expect(harness.store.connectionState == .connected)
        let tvAAppsCacheKey = "remoteios.tvAppsInputs.\(tvA.id.uuidString)"
        let tvBAppsCacheKey = "remoteios.tvAppsInputs.\(tvB.id.uuidString)"
        #expect(dataStore.data(forKey: tvAAppsCacheKey) != nil)

        // Deleting an inactive profile keeps the active connection alive and clears its cache.
        let disconnectBaseline = harness.primaryTransport.disconnectCount
        await harness.store.deleteProfile(id: tvB.id)
        #expect(dataStore.data(forKey: tvBAppsCacheKey) == nil)
        #expect(harness.store.profiles.map(\.id) == [tvA.id])
        #expect(harness.store.activeProfile?.id == tvA.id)
        #expect(harness.store.connectionState == .connected)
        #expect(harness.primaryTransport.disconnectCount == disconnectBaseline)

        let tvC = makeProfile(id: UUID(), name: "TV C", host: "192.168.1.30")
        #expect(await harness.store.saveProfile(tvC))
        #expect(harness.store.activeProfile?.id == tvA.id)

        // Deleting the active connected TV disconnects first and switches active to remaining profile.
        let discBeforeDelete = harness.primaryTransport.disconnectCount
        await harness.store.deleteProfile(id: tvA.id)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.disconnectCount > discBeforeDelete)
        #expect(harness.store.profiles == [tvC])
        #expect(harness.store.activeProfile == tvC)

        let reloadedStore = TVProfileStore(store: dataStore)
        #expect(await reloadedStore.allProfiles() == [tvC])
        #expect(await reloadedStore.activeProfile() == tvC)

        // Deleting the last profile leaves no active profile.
        await harness.store.deleteProfile(id: tvC.id)
        #expect(harness.store.profiles.isEmpty)
        #expect(harness.store.activeProfile == nil)
        #expect(await harness.store.connect() == false)

        await harness.store.shutdown()
    }

    // MARK: - 5. Command routing

    @Test func sendCommandRoutesPointerButtonsAndSSAPCommands() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        await drainScheduler(yields: 300)
        let profile = makeProfile()
        #expect(await harness.store.connect(to: profile))
        #expect(harness.store.connectionState == .connected)
        await drainScheduler(yields: 300)
        harness.primaryTransport.resetSentFrames()

        // Pointer-socket command lazy-connects the pointer socket and sends a button frame.
        #expect(await harness.store.sendCommand(.up))
        #expect(harness.pointerTransport.sentFrames == ["type:button\nname:UP\n\n"])
        #expect(harness.pointerTransport.connectedURLs.count == 1)
        #expect(harness.pointerTransport.connectedURLs.first?.0.absoluteString == "wss://192.168.1.42:3001/resources/pointer")
        #expect(harness.pointerTransport.connectedURLs.first?.1 == "192.168.1.42")
        #expect(await harness.store.pointerIsConnected())
        let primaryUrisAfterPointerButton = harness.primaryTransport.allSentEnvelopes.compactMap(\.uri)
        #expect(primaryUrisAfterPointerButton == [SSAPURI.getPointerInputSocket])

        // SSAP command goes over the primary transport, not the pointer socket.
        let pointerFramesAfterButton = harness.pointerTransport.sentFrames
        #expect(await harness.store.sendCommand(.volumeUp))
        #expect(harness.primaryTransport.lastSentEnvelope?.type == .request)
        #expect(harness.primaryTransport.lastSentEnvelope?.uri == SSAPURI.volumeUp)
        #expect(harness.primaryTransport.lastSentEnvelope?.payload == nil)
        #expect(harness.pointerTransport.sentFrames == pointerFramesAfterButton)
        #expect(harness.store.lastError == nil)

        #expect(await harness.store.sendCommand(.setVolume(35)))
        #expect(harness.primaryTransport.lastSentEnvelope?.uri == SSAPURI.setVolume)
        #expect(harness.primaryTransport.lastSentEnvelope?.payload?["volume"] == .int(35))

        // Successful command clears a stale error.
        #expect(await harness.store.saveProfile(TVProfile(name: "Bad", host: "8.8.8.8")) == false)
        #expect(harness.store.lastError == .nonPrivateAddress("8.8.8.8"))
        #expect(await harness.store.sendCommand(.volumeDown))
        #expect(harness.store.lastError == nil)

        await harness.store.shutdown()
    }

    @Test func sendCommandFailuresSetLastError() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        await drainScheduler(yields: 300)
        #expect(await harness.store.saveProfile(makeProfile()))

        #expect(await harness.store.sendCommand(.volumeUp) == false)
        #expect(harness.store.lastError == .notConnected)
        #expect(harness.pointerTransport.connectedURLs.isEmpty)

        #expect(await harness.store.sendCommand(.up) == false)
        #expect(harness.store.lastError == .notConnected)
        #expect(harness.pointerTransport.connectedURLs.isEmpty)
        #expect(harness.store.connectionState == .disconnected)

        await harness.store.shutdown()
    }

    // MARK: - 6. Refresh apps & inputs

    @Test func refreshAppsAndInputsPopulatesStateOrFailsWhenDisconnected() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        #expect(await harness.store.saveProfile(makeProfile()))
        #expect(await harness.store.connect())
        harness.primaryTransport.resetSentFrames()

        #expect(await harness.store.refreshAppsAndInputs())
        #expect(harness.store.lastError == nil)
        #expect(harness.store.tvState.apps == [AppInfo(id: "netflix", title: "Netflix")])
        #expect(harness.store.tvState.inputs == [InputInfo(id: "HDMI_1", label: "HDMI 1", isConnected: true)])
        let sent = harness.primaryTransport.allSentEnvelopes
        #expect(sent.map(\.uri) == [SSAPURI.listLaunchPoints, SSAPURI.getExternalInputList])
        #expect(sent.allSatisfy { $0.type == .request })
        await harness.store.shutdown()

        let disconnected = StoreHarness()
        await disconnected.store.bootstrap()
        #expect(await disconnected.store.refreshAppsAndInputs() == false)
        #expect(disconnected.store.lastError == .notConnected)
        #expect(disconnected.store.tvState.apps.isEmpty)
        #expect(disconnected.store.tvState.inputs.isEmpty)
        await disconnected.store.shutdown()
    }

    @Test func appsAndInputsArePersistedAndRestoredPerTVProfile() async {
        let dataStore = InMemoryDataStore()
        let profileStore = TVProfileStore(store: dataStore)
        let harness = StoreHarness(dataStore: dataStore, profileStore: profileStore)
        await harness.store.bootstrap()

        let tvA = makeProfile(id: UUID(), name: "TV A", host: "192.168.1.10")
        let tvB = makeProfile(id: UUID(), name: "TV B", host: "192.168.1.20")
        #expect(await harness.store.saveProfile(tvA))
        #expect(await harness.store.saveProfile(tvB))
        harness.primaryTransport.onSend = { text, mock in
            guard let env = try? SSAPCodec.decode(text), let id = env.id else { return }
            if env.type == .register {
                let registered = SSAPEnvelope(id: id, type: .registered)
                if let json = try? SSAPCodec.encode(registered) { mock.enqueueInbound(json) }
                return
            }
            guard env.type == .subscribe || env.type == .request else { return }
            let host = mock.connectedURLs.last?.0.host
            let appID = host == "192.168.1.10" ? "app.tvA" : "app.tvB"
            let inputID = host == "192.168.1.10" ? "HDMI_A" : "HDMI_B"
            let payload: [String: JSONValue]
            if env.uri == SSAPURI.listLaunchPoints {
                payload = ["launchPoints": .array([.object([
                    "id": .string(appID), "title": .string(appID), "icon": .string("http://192.168.1.42/icon.png")
                ])])]
            } else if env.uri == SSAPURI.getExternalInputList {
                payload = ["devices": .array([.object([
                    "id": .string(inputID), "label": .string(inputID), "connected": .bool(true)
                ])])]
            } else {
                payload = cannedPayload(for: env.uri)
            }
            let response = SSAPEnvelope(id: id, type: .response, uri: env.uri, payload: payload)
            if let json = try? SSAPCodec.encode(response) { mock.enqueueInbound(json) }
        }

        #expect(await harness.store.connect(to: tvA))
        #expect(harness.store.tvState.apps.map(\.id) == ["app.tvA"])
        #expect(harness.store.tvState.inputs.map(\.id) == ["HDMI_A"])
        #expect(await harness.store.connect(to: tvB))
        #expect(harness.store.tvState.apps.map(\.id) == ["app.tvB"])
        #expect(harness.store.tvState.inputs.map(\.id) == ["HDMI_B"])

        await harness.store.disconnect()
        await harness.store.selectProfile(id: tvA.id)
        #expect(harness.store.tvState.apps.map(\.id) == ["app.tvA"])
        #expect(harness.store.tvState.inputs.map(\.id) == ["HDMI_A"])

        let relaunched = StoreHarness(dataStore: dataStore, profileStore: profileStore)
        await relaunched.store.bootstrap()
        #expect(relaunched.store.activeProfile?.id == tvA.id)
        #expect(relaunched.store.tvState.apps.map(\.id) == ["app.tvA"])
        #expect(relaunched.store.tvState.inputs.map(\.id) == ["HDMI_A"])
        await relaunched.store.shutdown()
        await harness.store.shutdown()
    }

    // MARK: - 7. Wake-on-LAN

    @Test func wakeTVSendsMagicPacketAndHandlesFailures() async {
        let wakeSender = RecordingWakeOnLANSender()
        let harness = StoreHarness(wakeSender: wakeSender)
        await harness.store.bootstrap()

        #expect(harness.store.wakeOnLANRetries == UnicastWoLClient.defaultRetries)
        #expect(harness.store.wakeOnLANRetryIntervalSeconds == UnicastWoLClient.defaultRetryIntervalSeconds)
        #expect(harness.store.lastWakeDate == nil)

        // No active profile / MAC fails without sending.
        #expect(await harness.store.wakeTV() == false)
        #expect(harness.store.lastError == .invalidMACAddress(""))
        #expect(wakeSender.calls.isEmpty)
        #expect(!harness.store.isWakingTV)

        let profile = makeProfile(macAddress: "AA:BB:CC:DD:EE:01")
        #expect(await harness.store.saveProfile(profile))
        harness.store.wakeOnLANRetries = 2
        harness.store.wakeOnLANRetryIntervalSeconds = 0.25
        let before = Date()

        #expect(await harness.store.wakeTV())
        #expect(!harness.store.isWakingTV)
        #expect(harness.store.lastError == nil)
        #expect(wakeSender.calls.count == 1)
        let call = wakeSender.calls.first
        #expect(call?.macAddress == "AA:BB:CC:DD:EE:01")
        #expect(call?.host == "192.168.1.42")
        #expect(call?.port == 9)
        #expect(call?.retries == 2)
        #expect(call?.retryIntervalSeconds == 0.25)
        #expect(harness.store.lastWakeDate != nil)
        if let lastWakeDate = harness.store.lastWakeDate {
            #expect(lastWakeDate >= before)
        }
        let firstWakeDate = harness.store.lastWakeDate

        wakeSender.errorToThrow = WebOSError.wakeOnLANFailed(underlying: "network unreachable")
        #expect(await harness.store.wakeTV() == false)
        #expect(harness.store.lastError == .wakeOnLANFailed(underlying: "network unreachable"))
        #expect(!harness.store.isWakingTV)
        #expect(harness.store.lastWakeDate == firstWakeDate)
        #expect(wakeSender.calls.count == 2)

        let genericError = SampleFailure()
        wakeSender.errorToThrow = genericError
        #expect(await harness.store.wakeTV() == false)
        #expect(harness.store.lastError == .wakeOnLANFailed(underlying: genericError.localizedDescription))
        #expect(!harness.store.isWakingTV)

        wakeSender.errorToThrow = CancellationError()
        #expect(await harness.store.wakeTV() == false)
        #expect(harness.store.lastError == .cancelled)
        #expect(!harness.store.isWakingTV)

        // Missing MAC on a newly selected profile fails without sending.
        wakeSender.errorToThrow = nil
        let noMacProfile = makeProfile(id: UUID(), name: "No MAC TV", host: "192.168.1.43", macAddress: nil)
        #expect(await harness.store.saveProfile(noMacProfile))
        await harness.store.selectProfile(id: noMacProfile.id)
        let callsBeforeMissingMAC = wakeSender.calls.count
        #expect(await harness.store.wakeTV() == false)
        #expect(harness.store.lastError == .invalidMACAddress(""))
        #expect(wakeSender.calls.count == callsBeforeMissingMAC)
        #expect(!harness.store.isWakingTV)

        await harness.store.shutdown()
    }

    @Test func wakeTVMarksInFlightUntilSendCompletes() async {
        let wakeSender = RecordingWakeOnLANSender()
        let harness = StoreHarness(wakeSender: wakeSender)
        await harness.store.bootstrap()
        #expect(await harness.store.saveProfile(makeProfile()))

        let gate = AsyncGate()
        wakeSender.suspensionGate = gate
        let wakeTask = Task { @MainActor in
            await harness.store.wakeTV()
        }

        #expect(await pollStore { harness.store.isWakingTV })
        #expect(wakeSender.calls.count == 1)
        await gate.resolve(.success(()))

        let woke = await wakeTask.value
        #expect(woke)
        #expect(!harness.store.isWakingTV)
        #expect(harness.store.lastWakeDate != nil)

        await harness.store.shutdown()
    }

    // MARK: - 8. Touchpad bridge

    @Test func touchpadBridgeSendsFramesWhenConnected() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        await drainScheduler(yields: 300)
        #expect(await harness.store.saveProfile(makeProfile()))
        #expect(await harness.store.connect())
        #expect(harness.store.connectionState == .connected)
        await drainScheduler(yields: 300)
        #expect(await harness.store.pointerIsConnected() == false)

        await harness.store.movePointer(dx: 3, dy: -2, down: true)
        #expect(await harness.store.clickTouchpad())
        #expect(harness.store.lastError == nil)
        #expect(await harness.store.pointerIsConnected())
        #expect(await harness.store.scrollTouchpad(dx: 1, dy: -4))
        #expect(await harness.store.sendPointerButton(.back))

        #expect(harness.pointerTransport.sentFrames == [
            "type:move\ndx:3\ndy:-2\ndown:1\n\n",
            "type:click\n\n",
            "type:scroll\ndx:1\ndy:-4\n\n",
            "type:button\nname:BACK\n\n"
        ])
        #expect(harness.pointerTransport.connectedURLs.count == 1)
        #expect(harness.pointerTransport.connectedURLs.first?.0.absoluteString == "wss://192.168.1.42:3001/resources/pointer")
        #expect(harness.pointerTransport.connectedURLs.first?.1 == "192.168.1.42")

        await harness.store.shutdown()
    }

    @Test func touchpadBridgeFailsCleanlyWhenPointerUnavailable() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        await drainScheduler(yields: 300)

        #expect(await harness.store.pointerIsConnected() == false)
        #expect(await harness.store.clickTouchpad() == false)
        #expect(harness.store.lastError == .notConnected)
        #expect(await harness.store.scrollTouchpad(dx: 1, dy: 2) == false)
        #expect(harness.store.lastError == .notConnected)
        #expect(await harness.store.sendPointerButton(.up) == false)
        #expect(harness.store.lastError == .notConnected)

        // Command without a pointer button name fails before touching the socket.
        #expect(await harness.store.sendPointerButton(.volumeUp) == false)
        #expect(harness.store.lastError == .pointerSocketUnavailable)

        await harness.store.movePointer(dx: 4, dy: 5, down: true)
        #expect(harness.store.lastError == .pointerSocketUnavailable)
        #expect(harness.pointerTransport.connectedURLs.isEmpty)
        #expect(harness.pointerTransport.sentFrames.isEmpty)

        await harness.store.shutdown()
    }

    // MARK: - 9. Lifecycle

    @Test func lifecycleBackgroundDisconnectsAndForegroundReconnects() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        let profile = makeProfile()
        #expect(await harness.store.saveProfile(profile))
        #expect(harness.store.lifecycleState == .active)
        #expect(await harness.store.connect())
        #expect(harness.store.connectionState == .connected)

        let connectionsAfterInitial = harness.primaryTransport.connectedURLs.count
        let disconnectsAfterInitial = harness.primaryTransport.disconnectCount

        // .inactive does not tear down sockets.
        await harness.store.handleLifecycleChange(.inactive)
        #expect(harness.store.lifecycleState == .inactive)
        #expect(harness.store.connectionState == .connected)
        #expect(harness.primaryTransport.disconnectCount == disconnectsAfterInitial)
        #expect(harness.primaryTransport.connectedURLs.count == connectionsAfterInitial)

        // .background disconnects the primary session and records reconnect intent.
        await harness.store.handleLifecycleChange(.background)
        #expect(harness.store.lifecycleState == .background)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.disconnectCount == disconnectsAfterInitial + 1)

        // Duplicate .background is idempotent and preserves the reconnect intent.
        let disconnectsAfterBackground = harness.primaryTransport.disconnectCount
        await harness.store.handleLifecycleChange(.background)
        #expect(harness.primaryTransport.disconnectCount == disconnectsAfterBackground)
        #expect(harness.store.connectionState == .disconnected)

        // .active reconnects to the active profile and restores subscriptions.
        harness.primaryTransport.resetSentFrames()
        await harness.store.handleLifecycleChange(.active)
        #expect(harness.store.lifecycleState == .active)
        #expect(harness.store.connectionState == .connected)
        #expect(harness.primaryTransport.connectedURLs.count == connectionsAfterInitial + 1)
        #expect(harness.store.lastError == nil)
        let resubscribed = Set(
            harness.primaryTransport.allSentEnvelopes
                .filter { $0.type == .subscribe }
                .compactMap(\.uri)
        )
        #expect(resubscribed == Set(SSAPURI.defaultSubscriptions))

        // Duplicate .active does not trigger another reconnect.
        await harness.store.handleLifecycleChange(.active)
        #expect(harness.primaryTransport.connectedURLs.count == connectionsAfterInitial + 1)
        #expect(harness.store.connectionState == .connected)

        await harness.store.shutdown()
    }

    @Test func alwaysReadyBackgroundKeepsSessionAndForegroundReconnectIsSilent() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        let profile = makeProfile(alwaysReady: true)
        #expect(await harness.store.saveProfile(profile))
        #expect(await harness.store.connect())
        #expect(harness.store.connectionState == .connected)

        await harness.store.handleLifecycleChange(.background)
        #expect(harness.store.lifecycleState == .background)
        #expect(harness.store.connectionState == .connected)

        await harness.store.handleLifecycleChange(.active)
        #expect(harness.store.lifecycleState == .active)
        #expect(harness.store.connectionState == .connected)

        await harness.store.disconnect()
        #expect(harness.store.connectionState == .disconnected)
        await harness.store.handleLifecycleChange(.background)
        await harness.store.handleLifecycleChange(.active)
        #expect(harness.store.connectionState == .connected)
        #expect(harness.store.isSilentForegroundReconnect == false)

        await harness.store.shutdown()
    }

    @Test func autoReconnectUsesOnlyMostRecentlySuccessfulProfileAndIsIdempotent() async {
        let harness = StoreHarness()
        let older = makeProfile(id: UUID(), name: "Older TV", host: "192.168.1.10")
        let newer = makeProfile(id: UUID(), name: "Last TV", host: "192.168.1.20")
        var savedOlder = older
        savedOlder.lastConnectedAt = Date(timeIntervalSince1970: 100)
        var savedNewer = newer
        savedNewer.lastConnectedAt = Date(timeIntervalSince1970: 200)
        try? await harness.profileStore.save(savedOlder)
        try? await harness.profileStore.save(savedNewer)
        await harness.store.bootstrap()

        harness.store.setAutoReconnectEnabled(true)
        await harness.store.autoReconnectIfNeeded()
        #expect(harness.store.connectionState == .connected)
        #expect(harness.primaryTransport.connectedURLs.count == 1)
        #expect(harness.primaryTransport.connectedURLs.first?.0.host == "192.168.1.20")

        await harness.store.autoReconnectIfNeeded()
        #expect(harness.primaryTransport.connectedURLs.count == 1)
        await harness.store.shutdown()
    }

    @Test func disabledAutoReconnectSkipsAPreviouslyConnectedTVOnStartup() async {
        let harness = StoreHarness()
        var lastConnected = makeProfile()
        lastConnected.lastConnectedAt = Date(timeIntervalSince1970: 100)
        try? await harness.profileStore.save(lastConnected)
        await harness.store.bootstrap()

        harness.store.setAutoReconnectEnabled(false)
        await harness.store.autoReconnectIfNeeded()
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.connectedURLs.isEmpty)
        await harness.store.shutdown()
    }

    @Test func disabledAutoReconnectSkipsForegroundReconnect() async {
        let harness = StoreHarness()
        let profile = makeProfile()
        #expect(await harness.store.saveProfile(profile))
        #expect(await harness.store.connect())
        let connectionsAfterConnect = harness.primaryTransport.connectedURLs.count

        harness.store.setAutoReconnectEnabled(false)
        await harness.store.handleLifecycleChange(.background)
        await harness.store.handleLifecycleChange(.active)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.connectedURLs.count == connectionsAfterConnect)
        await harness.store.autoReconnectIfNeeded()
        #expect(harness.primaryTransport.connectedURLs.count == connectionsAfterConnect)
        await harness.store.shutdown()
    }

    @Test func manualDisconnectPreventsForegroundAutoReconnect() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        #expect(await harness.store.saveProfile(makeProfile()))
        #expect(await harness.store.connect())
        let connectionsAfterConnect = harness.primaryTransport.connectedURLs.count

        await harness.store.disconnect()
        #expect(harness.store.connectionState == .disconnected)

        await harness.store.handleLifecycleChange(.background)
        #expect(harness.store.lifecycleState == .background)
        #expect(harness.store.connectionState == .disconnected)

        await harness.store.handleLifecycleChange(.active)
        #expect(harness.store.lifecycleState == .active)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.connectedURLs.count == connectionsAfterConnect)

        await harness.store.shutdown()
    }

    @Test func backgroundWhileReconnectingReconnectsOnForeground() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        #expect(await harness.store.saveProfile(makeProfile()))
        #expect(await harness.store.connect())
        let connectionsAfterConnect = harness.primaryTransport.connectedURLs.count

        harness.primaryTransport.enqueueFailure(WebOSError.connectionFailed(underlying: "link lost"))
        #expect(await pollStore {
            if case .reconnecting = harness.store.connectionState { return true }
            return false
        })

        await harness.store.handleLifecycleChange(.background)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.store.lifecycleState == .background)

        await harness.store.handleLifecycleChange(.active)
        #expect(harness.store.connectionState == .connected)
        #expect(harness.primaryTransport.connectedURLs.count == connectionsAfterConnect + 1)

        await harness.store.shutdown()
    }

    @Test func foregroundWithMissingActiveProfileSkipsReconnect() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        let profile = makeProfile()
        #expect(await harness.store.saveProfile(profile))
        #expect(await harness.store.connect())

        await harness.store.handleLifecycleChange(.background)
        #expect(harness.store.connectionState == .disconnected)
        let connectionsAfterBackground = harness.primaryTransport.connectedURLs.count

        await harness.profileStore.delete(id: profile.id)
        await harness.store.reloadProfiles()
        #expect(harness.store.activeProfile == nil)

        await harness.store.handleLifecycleChange(.active)
        #expect(harness.store.lifecycleState == .active)
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.primaryTransport.connectedURLs.count == connectionsAfterBackground)

        await harness.store.shutdown()
    }

    // MARK: - 10. Shutdown / restart / lifetime

    @Test func shutdownIsIdempotentAndBootstrapRestartsObservation() async throws {
        let harness = StoreHarness()
        await harness.store.shutdown()
        await harness.store.shutdown()
        #expect(!harness.store.isObserving)
        #expect(harness.store.connectionState == .disconnected)

        let profile = makeProfile()
        try await harness.profileStore.save(profile)
        await harness.store.bootstrap()
        #expect(harness.store.isObserving)
        #expect(harness.store.profiles == [profile])
        #expect(harness.store.activeProfile == profile)
        await drainScheduler(yields: 300)

        #expect(await harness.store.connect())
        #expect(harness.store.connectionState == .connected)
        await drainScheduler(yields: 300)

        #expect(await harness.store.clickTouchpad())
        #expect(await harness.store.pointerIsConnected())
        #expect(harness.pointerTransport.sentFrames == ["type:click\n\n"])

        await harness.store.shutdown()
        #expect(!harness.store.isObserving)
        #expect(harness.store.connectionState == .disconnected)
    }

    @Test func storeDeallocatesWithoutShutdown() async {
        let weakReference = await Self.makeConnectedStoreReference()
        await drainScheduler(yields: 100)
        #expect(weakReference.value == nil)
    }

    @MainActor
    private static func makeConnectedStoreReference() async -> WeakStoreReference {
        let harness = StoreHarness()
        let reference = WeakStoreReference(harness.store)
        await harness.store.bootstrap()
        #expect(await harness.store.connect(to: makeProfile()))
        return reference
    }

    // MARK: - 11. Mute & play/pause toggles

    @Test func toggleMuteAlternatesEvenWhenReportedMuteStateIsStale() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        #expect(await harness.store.connect(to: makeProfile()))
        #expect(harness.store.effectiveIsMuted == false)
        harness.primaryTransport.resetSentFrames()

        // First press mutes even though canned volume payload always reports muted: false.
        #expect(await harness.store.toggleMute())
        #expect(harness.store.effectiveIsMuted == true)
        #expect(harness.primaryTransport.lastSentEnvelope?.uri == SSAPURI.setMute)
        #expect(harness.primaryTransport.lastSentEnvelope?.payload?["mute"] == .bool(true))

        // Second press unmutes reliably without waiting for a live TV mute push.
        #expect(await harness.store.toggleMute())
        #expect(harness.store.effectiveIsMuted == false)
        #expect(harness.primaryTransport.lastSentEnvelope?.uri == SSAPURI.setMute)
        #expect(harness.primaryTransport.lastSentEnvelope?.payload?["mute"] == .bool(false))

        await harness.store.shutdown()
    }

    @Test func togglePlayPauseTracksPlaybackAndResetsOnStop() async {
        let harness = StoreHarness()
        await harness.store.bootstrap()
        #expect(await harness.store.connect(to: makeProfile()))
        #expect(harness.store.isPlaying == false)
        harness.primaryTransport.resetSentFrames()

        #expect(await harness.store.togglePlayPause())
        #expect(harness.store.isPlaying == true)
        #expect(harness.primaryTransport.lastSentEnvelope?.uri == SSAPURI.mediaPlay)

        #expect(await harness.store.togglePlayPause())
        #expect(harness.store.isPlaying == false)
        #expect(harness.primaryTransport.lastSentEnvelope?.uri == SSAPURI.mediaPause)

        #expect(await harness.store.sendCommand(.play))
        #expect(harness.store.isPlaying == true)
        #expect(await harness.store.sendCommand(.stop))
        #expect(harness.store.isPlaying == false)

        await harness.store.shutdown()
    }
}
