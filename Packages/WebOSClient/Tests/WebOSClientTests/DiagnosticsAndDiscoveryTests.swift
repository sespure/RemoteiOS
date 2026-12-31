// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Testing
@testable import WebOSClient

// MARK: - Local test doubles

private final class M5InMemoryDataStore: KeyValueDataStore, @unchecked Sendable {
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

private struct ThrowingKeychainStore: KeychainStoring {
    let error: WebOSError

    func readString(forAccount account: String) throws -> String? {
        throw error
    }

    func saveString(_ value: String, forAccount account: String) throws {
        throw error
    }

    func deleteValue(forAccount account: String) throws {
        throw error
    }
}

/// Scriptable `TVDiscovering` fake. Scripted batches finish immediately; without a script,
/// tests drive an `AsyncStream` manually through `emit(_:)` and `stop()`.
private final class FakeTVDiscovering: TVDiscovering, @unchecked Sendable {
    private let lock = NSLock()
    private var scriptedBatches: [[DiscoveredTV]] = []
    private var manualContinuations: [Int: AsyncStream<DiscoveredTV>.Continuation] = [:]
    private var nextIndex = 0
    private var stopInvocations = 0

    func enqueue(_ tvs: [DiscoveredTV]) {
        lock.withLock { scriptedBatches.append(tvs) }
    }

    var stopCount: Int { lock.withLock { stopInvocations } }

    var discoverCount: Int { lock.withLock { nextIndex } }

    var hasActiveStream: Bool { lock.withLock { !manualContinuations.isEmpty } }

    func discover() -> AsyncStream<DiscoveredTV> {
        let (index, batch) = lock.withLock { () -> (Int, [DiscoveredTV]?) in
            let idx = nextIndex
            nextIndex += 1
            if scriptedBatches.isEmpty {
                return (idx, nil)
            }
            return (idx, scriptedBatches.removeFirst())
        }

        if let batch {
            let (stream, continuation) = AsyncStream<DiscoveredTV>.makeStream(bufferingPolicy: .unbounded)
            for tv in batch {
                continuation.yield(tv)
            }
            continuation.finish()
            return stream
        }

        let (stream, continuation) = AsyncStream<DiscoveredTV>.makeStream(bufferingPolicy: .unbounded)
        lock.withLock { manualContinuations[index] = continuation }
        continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            self.lock.withLock { _ = self.manualContinuations.removeValue(forKey: index) }
        }
        return stream
    }

    func emit(_ tv: DiscoveredTV) {
        let continuations = lock.withLock { Array(manualContinuations.values) }
        for continuation in continuations {
            continuation.yield(tv)
        }
    }

    func stop() async {
        let continuations = lock.withLock { () -> [AsyncStream<DiscoveredTV>.Continuation] in
            stopInvocations += 1
            let all = Array(manualContinuations.values)
            manualContinuations.removeAll()
            return all
        }
        for continuation in continuations {
            continuation.finish()
        }
    }
}

// MARK: - Helpers

private let m5ProfileID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!

private func makeM5Profile(
    id: UUID = m5ProfileID,
    name: String = "Living Room OLED",
    host: String = "192.168.1.42",
    port: Int = 3001,
    useTLS: Bool = true
) -> TVProfile {
    TVProfile(
        id: id,
        name: name,
        host: host,
        port: port,
        useTLS: useTLS,
        macAddress: "AA:BB:CC:DD:EE:01"
    )
}

private func m5AutoRespond(_ text: String, _ mock: MockWebSocketTransport) {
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
        let payload: [String: JSONValue]
        switch env.uri {
        case SSAPURI.getVolume:
            payload = ["volume": .int(18), "muted": .bool(false)]
        case SSAPURI.getForegroundAppInfo:
            payload = ["appId": .string("com.webos.app.livetv")]
        case SSAPURI.getPowerState:
            payload = ["state": .string("Active")]
        case SSAPURI.getPointerInputSocket:
            payload = ["socketPath": .string("wss://192.168.1.42:3001/resources/pointer")]
        default:
            payload = ["returnValue": .bool(true)]
        }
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

@MainActor
private final class M5Harness {
    let store: WebOSStore
    let primary: MockWebSocketTransport
    let pointer: MockWebSocketTransport
    let keychain: any KeychainStoring
    let profileStore: TVProfileStore
    let discovery: FakeTVDiscovering

    init(
        keychain: any KeychainStoring = InMemoryKeychainStore(),
        discovery: FakeTVDiscovering = FakeTVDiscovering()
    ) {
        let dataStore = M5InMemoryDataStore()
        let profileStore = TVProfileStore(store: dataStore)
        let primary = MockWebSocketTransport()
        let pointer = MockWebSocketTransport()
        primary.onSend = { text, mock in
            m5AutoRespond(text, mock)
        }
        let store = WebOSStore(
            transport: primary,
            pointerTransport: pointer,
            keychain: keychain,
            profileStore: profileStore,
            sleeper: RecordingSleeper(immediateThresholds: 0),
            randomSource: FixedRandomSource(value: 0.5),
            discovery: discovery
        )
        self.store = store
        self.primary = primary
        self.pointer = pointer
        self.keychain = keychain
        self.profileStore = profileStore
        self.discovery = discovery
    }
}

@MainActor
private func pollM5(until condition: () -> Bool) async -> Bool {
    for _ in 0..<10_000 {
        if condition() { return true }
        await Task.yield()
    }
    return condition()
}

private func waitForActiveDiscoveryStream(_ fake: FakeTVDiscovering) async -> Bool {
    for _ in 0..<10_000 {
        if fake.hasActiveStream { return true }
        await Task.yield()
    }
    return fake.hasActiveStream
}

// MARK: - DiagnosticsSnapshot & WebOSError

@Suite("Diagnostics snapshot and error codes")
struct DiagnosticsSnapshotTests {
    @Test func exportedTextContainsAllNonSecretFields() {
        let snapshot = DiagnosticsSnapshot(
            endpointHost: "192.168.1.42",
            endpointPort: 3001,
            scheme: "wss",
            connectionState: .reconnecting(attempt: 2, nextDelaySeconds: 1.5),
            lastErrorCode: "connectionFailed",
            latencyMilliseconds: 42,
            reconnectAttempt: 2,
            certificateFingerprint: "SHA256:abcdef0123456789"
        )
        let text = snapshot.exportedText
        #expect(text.contains("endpoint: 192.168.1.42:3001"))
        #expect(text.contains("scheme: wss"))
        #expect(text.contains("connectionState: reconnecting(attempt: 2)"))
        #expect(text.contains("lastErrorCode: connectionFailed"))
        #expect(text.contains("latencyMs: 42"))
        #expect(text.contains("reconnectAttempt: 2"))
        #expect(text.contains("certificateSHA256: SHA256:abcdef0123456789"))
        #expect(!text.localizedCaseInsensitiveContains("client-key"))
    }

    @Test func exportedTextUsesPlaceholdersForMissingValues() {
        let empty = DiagnosticsSnapshot()
        let text = empty.exportedText
        #expect(text.contains("endpoint: none"))
        #expect(text.contains("scheme: none"))
        #expect(text.contains("connectionState: disconnected"))
        #expect(text.contains("lastErrorCode: none"))
        #expect(text.contains("latencyMs: n/a"))
        #expect(text.contains("reconnectAttempt: none"))
        #expect(text.contains("certificateSHA256: none"))

        let hostOnly = DiagnosticsSnapshot(endpointHost: "192.168.1.42")
        #expect(hostOnly.exportedText.contains("endpoint: 192.168.1.42"))
    }

    @Test func exportedTextNeverIncludesSecretOrRawErrorContent() {
        let secret = "SECRET-CLIENT-KEY-SENTINEL"
        let failed = DiagnosticsSnapshot(
            endpointHost: "192.168.1.42",
            endpointPort: 3001,
            scheme: "wss",
            connectionState: .failed(.connectionFailed(underlying: "\(secret) client-key")),
            lastErrorCode: WebOSError.connectionFailed(underlying: secret).diagnosticCode,
            latencyMilliseconds: 10,
            reconnectAttempt: nil,
            certificateFingerprint: "SHA256:abc"
        )
        let text = failed.exportedText
        #expect(text.contains("connectionState: failed(connectionFailed)"))
        #expect(!text.localizedCaseInsensitiveContains("client-key"))
        #expect(!text.contains(secret))
        #expect(!text.contains("underlying"))
    }

    @Test func stateCodeCoversEveryConnectionState() {
        #expect(DiagnosticsSnapshot.stateCode(.disconnected) == "disconnected")
        #expect(DiagnosticsSnapshot.stateCode(.connecting) == "connecting")
        #expect(DiagnosticsSnapshot.stateCode(.pairingPromptWaiting) == "pairingPromptWaiting")
        #expect(DiagnosticsSnapshot.stateCode(.connected) == "connected")
        #expect(
            DiagnosticsSnapshot.stateCode(.reconnecting(attempt: 3, nextDelaySeconds: 4.0))
                == "reconnecting(attempt: 3)"
        )
        #expect(
            DiagnosticsSnapshot.stateCode(.failed(.pairingTimedOut))
                == "failed(pairingTimedOut)"
        )
        #expect(
            DiagnosticsSnapshot.stateCode(.failed(.tvError(code: 404, message: "raw message")))
                == "failed(tvError(404))"
        )
        #expect(
            DiagnosticsSnapshot.stateCode(.failed(.tvError(code: nil, message: "raw message")))
                == "failed(tvError)"
        )
    }

    @Test func diagnosticCodeCoversAllErrorsWithoutRawContent() {
        let secret = "SECRET-CLIENT-KEY-SENTINEL"
        let cases: [(WebOSError, String)] = [
            (.invalidAddress(secret), "invalidAddress"),
            (.nonPrivateAddress(secret), "nonPrivateAddress"),
            (.invalidPort(70_000), "invalidPort"),
            (.invalidMACAddress(secret), "invalidMACAddress"),
            (.localNetworkPermissionDenied, "localNetworkPermissionDenied"),
            (.connectionFailed(underlying: secret), "connectionFailed"),
            (.tlsValidationFailed(reason: secret), "tlsValidationFailed"),
            (.pairingRejected, "pairingRejected"),
            (.pairingTimedOut, "pairingTimedOut"),
            (.clientKeyExpired, "clientKeyExpired"),
            (.requestTimedOut(uri: secret), "requestTimedOut"),
            (.tvError(code: 404, message: secret), "tvError(404)"),
            (.tvError(code: nil, message: secret), "tvError"),
            (.authorizationRequired(code: 401, message: secret), "authorizationRequired(401)"),
            (.malformedMessage(secret), "malformedMessage"),
            (.pointerSocketUnavailable, "pointerSocketUnavailable"),
            (.unsupportedOnModel(command: secret), "unsupportedOnModel"),
            (.wakeOnLANFailed(underlying: secret), "wakeOnLANFailed"),
            (.keychainError(status: -25_300), "keychainError(-25300)"),
            (.notConnected, "notConnected"),
            (.disconnected, "disconnected"),
            (.cancelled, "cancelled")
        ]

        for (error, expectedCode) in cases {
            let code = error.diagnosticCode
            #expect(code == expectedCode)
            #expect(!code.localizedCaseInsensitiveContains("client-key"))
            #expect(!code.contains(secret))
        }
    }
}

// MARK: - WebOSStore diagnostics, pairing & preview state

@Suite("WebOSStore diagnostics, pairing, discovery and preview state")
@MainActor
struct DiagnosticsAndDiscoveryStoreTests {
    @Test func defaultTransportReceivesKeychainForTOFUPinning() async {
        let keychain = InMemoryKeychainStore()
        let transport = WebOSStore.makeDefaultTransport(keychain: keychain)
        let urlSessionTransport = transport as? URLSessionWebSocketTransport
        #expect(await urlSessionTransport?.isTOFUPinningKeychainConfigured == true)
    }

    @Test func makeDiagnosticsSnapshotReflectsActiveProfileAndNeverLeaksClientKey() async throws {
        let harness = M5Harness()
        await harness.store.bootstrap()
        let profile = makeM5Profile()
        let secret = "SECRET-CLIENT-KEY-SENTINEL"

        #expect(await harness.store.saveProfile(profile))
        let pinAccount = TLSPinning.pinAccount(prefix: TLSPinning.defaultAccountPrefix, host: profile.host)
        #expect(pinAccount == "tls-pin|192.168.1.42")
        try harness.keychain.saveString("SHA256:pin-abc", forAccount: pinAccount)
        try harness.keychain.saveString(secret, forAccount: profile.keychainAccount)
        try harness.keychain.saveString(secret, forAccount: "client-key|\(profile.id.uuidString)")

        let snapshot = await harness.store.makeDiagnosticsSnapshot()
        #expect(snapshot.endpointHost == "192.168.1.42")
        #expect(snapshot.endpointPort == 3001)
        #expect(snapshot.scheme == "wss")
        #expect(snapshot.connectionState == .disconnected)
        #expect(snapshot.lastErrorCode == nil)
        #expect(snapshot.latencyMilliseconds == nil)
        #expect(snapshot.reconnectAttempt == nil)
        #expect(snapshot.certificateFingerprint == "SHA256:pin-abc")

        let exported = snapshot.exportedText
        #expect(exported.contains("endpoint: 192.168.1.42:3001"))
        #expect(exported.contains("scheme: wss"))
        #expect(exported.contains("connectionState: disconnected"))
        #expect(exported.contains("latencyMs: n/a"))
        #expect(exported.contains("certificateSHA256: SHA256:pin-abc"))
        #expect(!exported.localizedCaseInsensitiveContains("client-key"))
        #expect(!exported.contains(secret))

        let fields = [
            snapshot.endpointHost,
            snapshot.endpointPort.map(String.init),
            snapshot.scheme,
            snapshot.lastErrorCode,
            snapshot.latencyMilliseconds.map(String.init),
            snapshot.reconnectAttempt.map(String.init),
            snapshot.certificateFingerprint
        ].compactMap { $0 }
        for field in fields {
            #expect(!field.localizedCaseInsensitiveContains("client-key"))
            #expect(!field.contains(secret))
        }

        await harness.store.shutdown()
    }

    @Test func makeDiagnosticsSnapshotTracksLatencyAndFailedActions() async {
        let harness = M5Harness()
        await harness.store.bootstrap()
        let profile = makeM5Profile()
        #expect(await harness.store.saveProfile(profile))

        let beforeConnect = await harness.store.makeDiagnosticsSnapshot()
        #expect(beforeConnect.latencyMilliseconds == nil)

        #expect(await harness.store.connect(to: profile))
        let connected = await harness.store.makeDiagnosticsSnapshot()
        #expect(connected.connectionState == .connected)
        #expect(connected.latencyMilliseconds != nil)
        if let latency = connected.latencyMilliseconds {
            #expect(latency >= 0)
            #expect(connected.exportedText.contains("latencyMs: \(latency)"))
        }
        #expect(connected.lastErrorCode == nil)
        #expect(connected.exportedText.contains("connectionState: connected"))
        #expect(!connected.exportedText.localizedCaseInsensitiveContains("client-key"))

        await harness.store.disconnect()
        #expect(await harness.store.sendCommand(.volumeUp) == false)
        #expect(harness.store.lastError == .notConnected)
        let failedAction = await harness.store.makeDiagnosticsSnapshot()
        #expect(failedAction.connectionState == .disconnected)
        #expect(failedAction.lastErrorCode == "notConnected")
        #expect(failedAction.exportedText.contains("lastErrorCode: notConnected"))

        harness.primary.connectError = WebOSError.pairingTimedOut
        #expect(await harness.store.connect(to: profile) == false)
        #expect(harness.store.connectionState == .failed(.pairingTimedOut))
        let failedConnect = await harness.store.makeDiagnosticsSnapshot()
        #expect(failedConnect.connectionState == .failed(.pairingTimedOut))
        #expect(failedConnect.lastErrorCode == "pairingTimedOut")
        #expect(failedConnect.exportedText.contains("connectionState: failed(pairingTimedOut)"))
        #expect(failedConnect.exportedText.contains("lastErrorCode: pairingTimedOut"))

        await harness.store.shutdown()
    }

    @Test func makeDiagnosticsSnapshotReportsReconnectAttempt() async {
        let harness = M5Harness()
        await harness.store.bootstrap()
        let profile = makeM5Profile()
        #expect(await harness.store.saveProfile(profile))
        #expect(await harness.store.connect())
        #expect(harness.store.connectionState == .connected)

        harness.primary.enqueueFailure(WebOSError.connectionFailed(underlying: "link lost"))
        #expect(await pollM5 {
            if case .reconnecting = harness.store.connectionState { return true }
            return false
        })

        var observedAttempt: Int?
        if case .reconnecting(let attempt, _) = harness.store.connectionState {
            observedAttempt = attempt
        }
        #expect(observedAttempt != nil)

        let snapshot = await harness.store.makeDiagnosticsSnapshot()
        if let observedAttempt {
            #expect(observedAttempt >= 1)
            #expect(snapshot.reconnectAttempt == observedAttempt)
            #expect(snapshot.exportedText.contains("connectionState: reconnecting(attempt: \(observedAttempt))"))
            #expect(snapshot.exportedText.contains("reconnectAttempt: \(observedAttempt)"))
        }

        await harness.store.shutdown()
    }

    @Test func resetCertificatePinDeletesOnlyTlsPinAndReportsKeychainFailure() async throws {
        let harness = M5Harness()
        await harness.store.bootstrap()
        let profile = makeM5Profile()
        let pinAccount = "tls-pin|\(profile.host)"

        try harness.keychain.saveString("SHA256:pin-abc", forAccount: pinAccount)
        try harness.keychain.saveString("keep-me", forAccount: "other-account")
        try harness.keychain.saveString("SECRET-CLIENT-KEY-SENTINEL", forAccount: profile.keychainAccount)

        #expect(await harness.store.resetCertificatePin(for: profile))
        #expect(try harness.keychain.readString(forAccount: pinAccount) == nil)
        #expect(try harness.keychain.readString(forAccount: "other-account") == "keep-me")
        #expect(try harness.keychain.readString(forAccount: profile.keychainAccount) == "SECRET-CLIENT-KEY-SENTINEL")

        let snapshot = await harness.store.makeDiagnosticsSnapshot()
        #expect(snapshot.certificateFingerprint == nil)
        #expect(!snapshot.exportedText.localizedCaseInsensitiveContains("client-key"))
        #expect(!snapshot.exportedText.contains("SECRET-CLIENT-KEY-SENTINEL"))
        await harness.store.shutdown()

        let failing = M5Harness(keychain: ThrowingKeychainStore(error: .keychainError(status: -25_300)))
        await failing.store.bootstrap()
        #expect(await failing.store.resetCertificatePin(for: profile) == false)
        #expect(failing.store.lastError == .keychainError(status: -25_300))
        let failedSnapshot = await failing.store.makeDiagnosticsSnapshot()
        #expect(failedSnapshot.lastErrorCode == "keychainError(-25300)")
        #expect(failedSnapshot.certificateFingerprint == nil)
        await failing.store.shutdown()
    }

    @Test func pairingSecondsRemainingCountsDownAndClampsToZero() async {
        let harness = M5Harness()
        let store = harness.store
        await store.bootstrap()
        let profile = makeM5Profile()
        #expect(await store.saveProfile(profile))

        #expect(store.pairingSecondsRemaining() == nil)

        store.applyPreviewState(
            profiles: [profile],
            activeProfileID: profile.id,
            connectionState: .pairingPromptWaiting
        )
        #expect(store.pairingDeadline != nil)
        #expect(store.pairingTimeoutSeconds == 60)
        let remainingNow = store.pairingSecondsRemaining()
        #expect(remainingNow != nil)
        if let remainingNow {
            #expect(remainingNow > 0)
            #expect(remainingNow <= store.pairingTimeoutSeconds)
        }

        if let deadline = store.pairingDeadline {
            let tenBefore = store.pairingSecondsRemaining(at: deadline.addingTimeInterval(-10))
            #expect(tenBefore != nil)
            if let tenBefore {
                #expect(abs(tenBefore - 10) < 0.001)
            }
            #expect(store.pairingSecondsRemaining(at: deadline) == 0)
            #expect(store.pairingSecondsRemaining(at: deadline.addingTimeInterval(30)) == 0)
        }

        store.applyPreviewState(profiles: [profile], connectionState: .connecting)
        #expect(store.pairingDeadline == nil)
        #expect(store.pairingSecondsRemaining() == nil)

        store.applyPreviewState(profiles: [profile], connectionState: .pairingPromptWaiting)
        #expect(store.pairingDeadline != nil)
        store.applyPreviewState(profiles: [profile], connectionState: .connected)
        #expect(store.pairingDeadline == nil)
        #expect(store.pairingSecondsRemaining() == nil)

        await store.shutdown()
    }

    @Test func cancelConnectionDisconnectsAndClearsError() async {
        let harness = M5Harness()
        await harness.store.bootstrap()
        let profile = makeM5Profile()
        #expect(await harness.store.saveProfile(profile))

        harness.store.applyPreviewState(
            profiles: [profile],
            activeProfileID: profile.id,
            connectionState: .pairingPromptWaiting,
            lastError: .pairingTimedOut
        )
        #expect(harness.store.lastError == .pairingTimedOut)
        #expect(harness.store.pairingDeadline != nil)

        await harness.store.cancelConnection()
        #expect(harness.store.connectionState == .disconnected)
        #expect(harness.store.lastError == nil)
        #expect(harness.store.pairingDeadline == nil)
        #expect(harness.store.pairingSecondsRemaining() == nil)

        await harness.store.shutdown()
    }

    @Test func applyPreviewStateSetsAllFieldsIncludingPairingDeadline() async {
        let harness = M5Harness()
        let store = harness.store
        let first = makeM5Profile(id: UUID(), name: "TV One", host: "192.168.1.10", port: 3000, useTLS: false)
        let second = makeM5Profile(id: UUID(), name: "TV Two", host: "192.168.1.20", port: 3001, useTLS: true)
        let tvState = TVState(
            volume: VolumeState(level: 22, isMuted: false),
            foregroundAppID: "netflix",
            powerState: .active,
            apps: [AppInfo(id: "netflix", title: "Netflix")],
            inputs: [InputInfo(id: "HDMI_1", label: "HDMI 1", isConnected: true)]
        )
        let discovered = [
            DiscoveredTV(id: "tv-1", name: "Discovered TV", host: "192.168.1.30", port: 3001)
        ]

        store.applyPreviewState(
            profiles: [first, second],
            activeProfileID: second.id,
            connectionState: .failed(.pairingTimedOut),
            tvState: tvState,
            lastError: .pairingTimedOut,
            isWakingTV: true,
            discoveredTVs: discovered,
            isDiscoveringTVs: true
        )
        #expect(store.profiles == [first, second])
        #expect(store.activeProfile == second)
        #expect(store.connectionState == .failed(.pairingTimedOut))
        #expect(store.tvState == tvState)
        #expect(store.lastError == .pairingTimedOut)
        #expect(store.isWakingTV)
        #expect(store.discoveredTVs == discovered)
        #expect(store.isDiscoveringTVs)
        #expect(store.pairingDeadline == nil)

        let failedSnapshot = await store.makeDiagnosticsSnapshot()
        #expect(failedSnapshot.endpointHost == "192.168.1.20")
        #expect(failedSnapshot.endpointPort == 3001)
        #expect(failedSnapshot.scheme == "wss")
        #expect(failedSnapshot.connectionState == .failed(.pairingTimedOut))
        #expect(failedSnapshot.lastErrorCode == "pairingTimedOut")

        // Unknown active ID falls back to the first profile; pairing sets a deadline.
        store.applyPreviewState(
            profiles: [first, second],
            activeProfileID: UUID(),
            connectionState: .pairingPromptWaiting
        )
        #expect(store.activeProfile == first)
        #expect(store.pairingDeadline != nil)
        #expect(store.lastError == nil)
        #expect(store.discoveredTVs.isEmpty)
        #expect(!store.isDiscoveringTVs)
        #expect(!store.isWakingTV)

        let plaintextSnapshot = await store.makeDiagnosticsSnapshot()
        #expect(plaintextSnapshot.endpointHost == "192.168.1.10")
        #expect(plaintextSnapshot.endpointPort == 3000)
        #expect(plaintextSnapshot.scheme == "ws")
        #expect(plaintextSnapshot.connectionState == .pairingPromptWaiting)
    }

    // MARK: - Discovery

    @Test func discoveryCollectsDeduplicatesUpdatesAndFinishes() async {
        let fake = FakeTVDiscovering()
        let tvA = DiscoveredTV(id: "tv-a", name: "Living Room", host: "192.168.1.42", port: 3001)
        let tvAUpdated = DiscoveredTV(id: "tv-a", name: "Living Room OLED", host: "192.168.1.43", port: 3000)
        let tvB = DiscoveredTV(id: "tv-b", name: "Kitchen")
        fake.enqueue([tvA, tvAUpdated, tvB])

        let harness = M5Harness(discovery: fake)
        let store = harness.store
        store.startDiscovery()
        #expect(store.isDiscoveringTVs)

        #expect(await pollM5 {
            !store.isDiscoveringTVs && store.discoveredTVs == [tvAUpdated, tvB]
        })
        #expect(store.discoveredTVs == [tvAUpdated, tvB])
        #expect(fake.discoverCount == 1)
        #expect(fake.stopCount == 0)
        await store.shutdown()
    }

    @Test func discoveryStopCancelsStreamAndInvokesBrowserStop() async {
        let fake = FakeTVDiscovering()
        let harness = M5Harness(discovery: fake)
        let store = harness.store

        store.startDiscovery()
        #expect(store.isDiscoveringTVs)
        #expect(await waitForActiveDiscoveryStream(fake))

        let tvA = DiscoveredTV(id: "tv-a", name: "Living Room")
        fake.emit(tvA)
        #expect(await pollM5 { store.discoveredTVs == [tvA] })
        #expect(store.isDiscoveringTVs)

        await store.stopDiscovery()
        #expect(!store.isDiscoveringTVs)
        #expect(fake.stopCount == 1)

        fake.emit(DiscoveredTV(id: "tv-b", name: "Late"))
        for _ in 0..<50 {
            await Task.yield()
        }
        #expect(store.discoveredTVs == [tvA])
        await store.shutdown()
    }

    @Test func shutdownStopsActiveDiscovery() async {
        let fake = FakeTVDiscovering()
        let harness = M5Harness(discovery: fake)
        let store = harness.store

        store.startDiscovery()
        #expect(store.isDiscoveringTVs)
        #expect(await waitForActiveDiscoveryStream(fake))

        await store.shutdown()
        #expect(!store.isDiscoveringTVs)
        #expect(fake.stopCount == 1)
    }
}
