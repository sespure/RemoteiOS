// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Network
import Testing
@testable import WebOSClient

private final class SpyUDPSender: UDPDatagramSending, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var sends: [(Data, String, UInt16)] = []
    var errorsByAttempt: [Int: any Error] = [:]
    private var attempt = 0

    func send(data: Data, toHost host: String, port: UInt16) async throws {
        let err = lock.withLock { () -> (any Error)? in
            attempt += 1
            sends.append((data, host, port))
            return errorsByAttempt[attempt]
        }
        if let err { throw err }
    }

    var recordedSends: [(Data, String, UInt16)] {
        lock.withLock { sends }
    }
}

private struct SimulatedTransportError: LocalizedError, Sendable, Equatable {
    let message: String

    var errorDescription: String? { message }
}

/// Deterministic fake sender that suspends until its task is cancelled.
private final class SuspendingUDPSender: UDPDatagramSending, @unchecked Sendable {
    private let lock = NSLock()
    private var sends = 0

    var sendCount: Int { lock.withLock { sends } }

    func send(data: Data, toHost host: String, port: UInt16) async throws {
        lock.withLock { sends += 1 }
        try await Task.sleep(for: .seconds(60))
    }
}

/// Deterministic fake sleeper that records the requested interval and suspends until cancelled.
private final class SuspendingSleeper: TaskSleeper, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [Double] = []

    var durations: [Double] { lock.withLock { recorded } }
    var callCount: Int { lock.withLock { recorded.count } }

    func sleep(seconds: Double) async throws {
        lock.withLock { recorded.append(seconds) }
        try await Task.sleep(for: .seconds(60))
    }
}

private func waitUntil(
    timeout: Duration = .seconds(2),
    _ condition: @escaping @Sendable () -> Bool
) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while !condition() {
        if clock.now >= deadline { return false }
        await Task.yield()
    }
    return true
}

private let sampleMAC = "00:11:22:33:44:55"
private let sampleHost = "192.168.1.42"

@Suite("Wake-on-LAN")
struct WakeOnLANTests {
    private func makeClient() -> (client: UnicastWoLClient, spy: SpyUDPSender, sleeper: RecordingSleeper) {
        let spy = SpyUDPSender()
        let sleeper = RecordingSleeper(immediateThresholds: 1.0)
        let client = UnicastWoLClient(udpSender: spy, sleeper: sleeper)
        return (client, spy, sleeper)
    }

    // MARK: - Magic packet

    @Test func buildsExact102ByteMagicPacket() throws {
        let packet = try MagicPacketBuilder.build(macAddress: "AA:BB:CC:DD:EE:FF")
        #expect(packet.count == 102)
        let bytes = [UInt8](packet)
        #expect(Array(bytes[0..<6]) == [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])
        for index in 0..<16 {
            let start = 6 + index * 6
            #expect(Array(bytes[start..<(start + 6)]) == [0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF])
        }
    }

    @Test func magicPacketAcceptsDashSeparatedLowercaseMAC() throws {
        let colonUpper = try MagicPacketBuilder.build(macAddress: "AA:BB:CC:DD:EE:FF")
        let dashLower = try MagicPacketBuilder.build(macAddress: "aa-bb-cc-dd-ee-ff")
        #expect(colonUpper == dashLower)
        #expect(colonUpper.count == MagicPacketBuilder.packetLength)
        #expect(MagicPacketBuilder.packetLength == 102)
        #expect(MagicPacketBuilder.syncStreamByteCount == 6)
        #expect(MagicPacketBuilder.macRepeatCount == 16)
    }

    // MARK: - Validation

    @Test(arguments: ["255.255.255.255", "8.8.8.8", "192.168.1.255.1"])
    func rejectsBroadcastAndPublicAddresses(host: String) async {
        let (client, spy, _) = makeClient()

        await #expect(throws: WebOSError.self) {
            try await client.sendMagicPacket(
                macAddress: "AA:BB:CC:DD:EE:FF",
                toStaticIP: host,
                port: 9,
                retries: 3,
                retryIntervalSeconds: 0.2
            )
        }
        #expect(spy.recordedSends.isEmpty)
    }

    @Test(arguments: ["8.8.8.8", "172.32.0.1", "192.169.0.1", "172.15.255.255", "0.0.0.0", "255.255.255.255"])
    func rejectsNonPrivateIPv4WithoutSending(host: String) async {
        let (client, spy, sleeper) = makeClient()

        await #expect(throws: WebOSError.nonPrivateAddress(host)) {
            try await client.sendMagicPacket(macAddress: sampleMAC, toStaticIP: host)
        }
        #expect(spy.recordedSends.isEmpty)
        #expect(sleeper.durations.isEmpty)
    }

    @Test(arguments: ["not-an-ip", "192.168.1.42.example", "192.168.01.5", "2001:db8::1", ""])
    func rejectsMalformedHostsWithoutSending(host: String) async {
        let (client, spy, sleeper) = makeClient()

        await #expect(throws: WebOSError.invalidAddress(host)) {
            try await client.sendMagicPacket(macAddress: sampleMAC, toStaticIP: host)
        }
        #expect(spy.recordedSends.isEmpty)
        #expect(sleeper.durations.isEmpty)
    }

    @Test(arguments: ["not-a-mac", "AA:BB:CC:DD:EE", "GG:11:22:33:44:55", "AA:BB:CC:DD:EE:FF:00", "AA:BB:CC:DD:EE:FG"])
    func rejectsInvalidMACWithoutSending(mac: String) async {
        let (client, spy, sleeper) = makeClient()

        await #expect(throws: WebOSError.invalidMACAddress(mac)) {
            try await client.sendMagicPacket(
                macAddress: mac,
                toStaticIP: sampleHost,
                port: 9,
                retries: 3,
                retryIntervalSeconds: 0.2
            )
        }
        #expect(spy.recordedSends.isEmpty)
        #expect(sleeper.durations.isEmpty)
    }

    @Test func rejectsPortZeroWithoutSending() async {
        let (client, spy, sleeper) = makeClient()

        await #expect(throws: WebOSError.invalidPort(0)) {
            try await client.sendMagicPacket(macAddress: sampleMAC, toStaticIP: sampleHost, port: 0)
        }
        #expect(spy.recordedSends.isEmpty)
        #expect(sleeper.durations.isEmpty)
    }

    @Test(arguments: ["10.0.0.5", "172.16.0.1", "172.31.255.254", "192.168.0.1", "169.254.10.20", "169.254.254.253"])
    func acceptsPrivateAndLinkLocalHosts(host: String) async throws {
        let (client, spy, sleeper) = makeClient()

        try await client.sendMagicPacket(
            macAddress: sampleMAC,
            toStaticIP: host,
            port: 9,
            retries: 2,
            retryIntervalSeconds: 0.2
        )
        #expect(spy.recordedSends.count == 2)
        #expect(spy.recordedSends.allSatisfy { $0.1 == host && $0.2 == 9 })
        #expect(sleeper.durations == [0.2])
    }

    @Test(arguments: [
        "192.168.1.0",
        "192.168.1.255",
        "10.0.0.255",
        "172.16.0.0",
        "169.254.0.255",
        "255.255.255.255"
    ])
    func rejectsNetworkAndBroadcastHostsWithoutSending(host: String) async {
        let (client, spy, sleeper) = makeClient()

        await #expect(throws: WebOSError.nonPrivateAddress(host)) {
            try await client.sendMagicPacket(macAddress: sampleMAC, toStaticIP: host)
        }
        #expect(spy.recordedSends.isEmpty)
        #expect(sleeper.durations.isEmpty)
    }

    @Test(arguments: ["192.168.1.42", "10.0.0.1", "172.16.0.1", "169.254.10.20"])
    func acceptsStrictUnicastHostAddresses(host: String) async throws {
        let (client, spy, sleeper) = makeClient()

        try await client.sendMagicPacket(
            macAddress: sampleMAC,
            toStaticIP: host,
            port: 9,
            retries: 2,
            retryIntervalSeconds: 0.2
        )
        #expect(spy.recordedSends.count == 2)
        #expect(spy.recordedSends.allSatisfy { $0.1 == host && $0.2 == 9 })
        #expect(sleeper.durations == [0.2])
    }

    // MARK: - Policy & clamping

    @Test func defaultPolicyConstantsMatchSpecEnvelope() {
        #expect(UnicastWoLClient.defaultPort == 9)
        #expect(UnicastWoLClient.minAttempts == 2)
        #expect(UnicastWoLClient.maxAttempts == 3)
        #expect(UnicastWoLClient.defaultRetries == 3)
        #expect(UnicastWoLClient.minRetryIntervalSeconds == 0.15)
        #expect(UnicastWoLClient.maxRetryIntervalSeconds == 0.25)
        #expect(UnicastWoLClient.defaultRetryIntervalSeconds == 0.2)
    }

    @Test func defaultPolicySendsThreeTimesWithTwoHundredMillisecondSpacing() async throws {
        let (client, spy, sleeper) = makeClient()
        let expectedPacket = try MagicPacketBuilder.build(macAddress: sampleMAC)

        try await client.sendMagicPacket(macAddress: sampleMAC, toStaticIP: sampleHost)

        let sends = spy.recordedSends
        #expect(sends.count == 3)
        #expect(sends.allSatisfy { $0.0 == expectedPacket && $0.1 == sampleHost && $0.2 == 9 })
        #expect(sleeper.durations == [0.2, 0.2])
    }

    @Test(arguments: [1, 0, -1, -5, Int.min])
    func clampsRetriesLowToMinimumAttempts(retries: Int) async throws {
        let (client, spy, sleeper) = makeClient()

        try await client.sendMagicPacket(
            macAddress: sampleMAC,
            toStaticIP: sampleHost,
            port: 9,
            retries: retries,
            retryIntervalSeconds: 0.2
        )

        #expect(spy.recordedSends.count == 2)
        #expect(sleeper.durations == [0.2])
    }

    @Test(arguments: [4, 5, 10, Int.max])
    func clampsRetriesHighToMaximumAttempts(retries: Int) async throws {
        let (client, spy, sleeper) = makeClient()

        try await client.sendMagicPacket(
            macAddress: sampleMAC,
            toStaticIP: sampleHost,
            port: 9,
            retries: retries,
            retryIntervalSeconds: 0.2
        )

        #expect(spy.recordedSends.count == 3)
        #expect(sleeper.durations == [0.2, 0.2])
    }

    @Test(arguments: [0.0, 0.01, 0.1, 0.149, -1.0])
    func clampsRetryIntervalLowToOneHundredFiftyMilliseconds(interval: Double) async throws {
        let (client, spy, sleeper) = makeClient()

        try await client.sendMagicPacket(
            macAddress: sampleMAC,
            toStaticIP: sampleHost,
            port: 9,
            retries: 2,
            retryIntervalSeconds: interval
        )

        #expect(spy.recordedSends.count == 2)
        #expect(sleeper.durations == [0.15])
    }

    @Test(arguments: [0.251, 0.5, 1.0, 10.0])
    func clampsRetryIntervalHighToTwoHundredFiftyMilliseconds(interval: Double) async throws {
        let (client, spy, sleeper) = makeClient()

        try await client.sendMagicPacket(
            macAddress: sampleMAC,
            toStaticIP: sampleHost,
            port: 9,
            retries: 2,
            retryIntervalSeconds: interval
        )

        #expect(spy.recordedSends.count == 2)
        #expect(sleeper.durations == [0.25])
    }

    @Test func nonFiniteRetryIntervalFallsBackToDefault() async throws {
        for interval in [Double.nan, Double.infinity, -Double.infinity] {
            let (client, spy, sleeper) = makeClient()

            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 2,
                retryIntervalSeconds: interval
            )

            #expect(spy.recordedSends.count == 2)
            #expect(sleeper.durations == [0.2])
        }
    }

    // MARK: - Existing send behavior

    @Test func sendsThreeUnicastRetriesOnPort9WithSpacing() async throws {
        let spy = SpyUDPSender()
        let sleeper = RecordingSleeper(immediateThresholds: 1.0)
        let client = UnicastWoLClient(udpSender: spy, sleeper: sleeper)
        let expectedPacket = try MagicPacketBuilder.build(macAddress: "00:11:22:33:44:55")

        try await client.sendMagicPacket(
            macAddress: "00:11:22:33:44:55",
            toStaticIP: "192.168.1.42",
            port: 9,
            retries: 3,
            retryIntervalSeconds: 0.2
        )

        #expect(spy.recordedSends.count == 3)
        #expect(spy.recordedSends.allSatisfy {
            $0.0 == expectedPacket && $0.0.count == 102 && $0.1 == "192.168.1.42" && $0.2 == 9
        })
        #expect(sleeper.durations == [0.2, 0.2])
    }

    @Test func succeedsWhenRetrySucceedsAfterTransientFailure() async throws {
        let spy = SpyUDPSender()
        spy.errorsByAttempt[1] = WebOSError.wakeOnLANFailed(underlying: "temporary")
        let sleeper = RecordingSleeper(immediateThresholds: 1.0)
        let client = UnicastWoLClient(udpSender: spy, sleeper: sleeper)

        try await client.sendMagicPacket(
            macAddress: "00:11:22:33:44:55",
            toStaticIP: "192.168.1.42",
            port: 9,
            retries: 2,
            retryIntervalSeconds: 0.15
        )
        #expect(spy.recordedSends.count == 2)
        #expect(sleeper.durations == [0.15])
    }

    @Test func succeedsWhenFinalAttemptSucceedsAfterEarlierFailures() async throws {
        let (client, spy, sleeper) = makeClient()
        spy.errorsByAttempt[1] = WebOSError.wakeOnLANFailed(underlying: "first")
        spy.errorsByAttempt[2] = SimulatedTransportError(message: "second")

        try await client.sendMagicPacket(
            macAddress: sampleMAC,
            toStaticIP: sampleHost,
            port: 9,
            retries: 3,
            retryIntervalSeconds: 0.2
        )

        #expect(spy.recordedSends.count == 3)
        #expect(sleeper.durations == [0.2, 0.2])
    }

    // MARK: - Failure handling

    @Test func allAttemptsFailThrowsLastWebOSError() async {
        let (client, spy, sleeper) = makeClient()
        spy.errorsByAttempt[1] = WebOSError.wakeOnLANFailed(underlying: "attempt 1")
        spy.errorsByAttempt[2] = WebOSError.wakeOnLANFailed(underlying: "attempt 2")
        spy.errorsByAttempt[3] = WebOSError.wakeOnLANFailed(underlying: "attempt 3")

        await #expect(throws: WebOSError.wakeOnLANFailed(underlying: "attempt 3")) {
            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 3,
                retryIntervalSeconds: 0.2
            )
        }

        #expect(spy.recordedSends.count == 3)
        #expect(sleeper.durations == [0.2, 0.2])
    }

    @Test func allAttemptsFailWrapsNonWebOSErrorInWakeOnLANFailed() async {
        let (client, spy, sleeper) = makeClient()
        spy.errorsByAttempt[1] = SimulatedTransportError(message: "socket unavailable")
        spy.errorsByAttempt[2] = SimulatedTransportError(message: "socket unavailable")

        await #expect(throws: WebOSError.wakeOnLANFailed(underlying: "socket unavailable")) {
            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 2,
                retryIntervalSeconds: 0.2
            )
        }

        #expect(spy.recordedSends.count == 2)
        #expect(sleeper.durations == [0.2])
    }

    @Test func allAttemptsFailWrapsFinalNonWebOSErrorEvenAfterTypedError() async {
        let (client, spy, sleeper) = makeClient()
        spy.errorsByAttempt[1] = WebOSError.wakeOnLANFailed(underlying: "first typed")
        spy.errorsByAttempt[2] = SimulatedTransportError(message: "final raw")

        await #expect(throws: WebOSError.wakeOnLANFailed(underlying: "final raw")) {
            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 2,
                retryIntervalSeconds: 0.2
            )
        }

        #expect(spy.recordedSends.count == 2)
        #expect(sleeper.durations == [0.2])
    }

    @Test func allAttemptsFailThrowsFinalTypedWebOSError() async {
        let (client, spy, sleeper) = makeClient()
        spy.errorsByAttempt[1] = SimulatedTransportError(message: "first raw")
        spy.errorsByAttempt[2] = WebOSError.wakeOnLANFailed(underlying: "final typed")

        await #expect(throws: WebOSError.wakeOnLANFailed(underlying: "final typed")) {
            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 2,
                retryIntervalSeconds: 0.2
            )
        }

        #expect(spy.recordedSends.count == 2)
        #expect(sleeper.durations == [0.2])
    }

    @Test func localNetworkPermissionDeniedStopsImmediately() async {
        let spy = SpyUDPSender()
        spy.errorsByAttempt[1] = WebOSError.localNetworkPermissionDenied
        let sleeper = RecordingSleeper(immediateThresholds: 1.0)
        let client = UnicastWoLClient(udpSender: spy, sleeper: sleeper)

        await #expect(throws: WebOSError.localNetworkPermissionDenied) {
            try await client.sendMagicPacket(
                macAddress: "00:11:22:33:44:55",
                toStaticIP: "192.168.1.42",
                port: 9,
                retries: 3,
                retryIntervalSeconds: 0.2
            )
        }
        #expect(spy.recordedSends.count == 1)
        #expect(sleeper.durations.isEmpty)
    }

    @Test func localNetworkPermissionDeniedOnSecondAttemptStopsWithoutFurtherRetries() async {
        let (client, spy, sleeper) = makeClient()
        spy.errorsByAttempt[1] = WebOSError.wakeOnLANFailed(underlying: "temporary")
        spy.errorsByAttempt[2] = WebOSError.localNetworkPermissionDenied

        await #expect(throws: WebOSError.localNetworkPermissionDenied) {
            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 3,
                retryIntervalSeconds: 0.2
            )
        }
        #expect(spy.recordedSends.count == 2)
        #expect(sleeper.durations == [0.2])
    }

    @Test func cancelledStopsImmediatelyWithoutRetry() async {
        let (client, spy, sleeper) = makeClient()
        spy.errorsByAttempt[1] = WebOSError.cancelled

        await #expect(throws: WebOSError.cancelled) {
            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 3,
                retryIntervalSeconds: 0.2
            )
        }
        #expect(spy.recordedSends.count == 1)
        #expect(sleeper.durations.isEmpty)
    }

    @Test func rawCancellationErrorFromSenderIsNormalizedToCancelled() async {
        let (client, spy, sleeper) = makeClient()
        spy.errorsByAttempt[1] = CancellationError()

        await #expect(throws: WebOSError.cancelled) {
            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 3,
                retryIntervalSeconds: 0.2
            )
        }
        #expect(spy.recordedSends.count == 1)
        #expect(sleeper.durations.isEmpty)
    }

    @Test func cancellationDuringSendThrowsCancelledAndStopsRetries() async {
        let sender = SuspendingUDPSender()
        let sleeper = RecordingSleeper(immediateThresholds: 1.0)
        let client = UnicastWoLClient(udpSender: sender, sleeper: sleeper)

        let task = Task {
            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 3,
                retryIntervalSeconds: 0.2
            )
        }

        #expect(await waitUntil { sender.sendCount == 1 })
        task.cancel()

        await #expect(throws: WebOSError.cancelled) {
            try await task.value
        }
        #expect(sender.sendCount == 1)
        #expect(sleeper.durations.isEmpty)
    }

    @Test func cancellationDuringSleepThrowsCancelledAndStopsRetries() async {
        let spy = SpyUDPSender()
        let sleeper = SuspendingSleeper()
        let client = UnicastWoLClient(udpSender: spy, sleeper: sleeper)

        let task = Task {
            try await client.sendMagicPacket(
                macAddress: sampleMAC,
                toStaticIP: sampleHost,
                port: 9,
                retries: 3,
                retryIntervalSeconds: 0.2
            )
        }

        #expect(await waitUntil { sleeper.callCount == 1 })
        task.cancel()

        await #expect(throws: WebOSError.cancelled) {
            try await task.value
        }
        #expect(spy.recordedSends.count == 1)
        #expect(sleeper.durations == [0.2])
    }

    @Test func validationErrorsTakePrecedenceOverTaskCancellation() async {
        let (client, spy, sleeper) = makeClient()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await client.sendMagicPacket(macAddress: sampleMAC, toStaticIP: "8.8.8.8")
        }

        await #expect(throws: WebOSError.nonPrivateAddress("8.8.8.8")) {
            try await task.value
        }
        #expect(spy.recordedSends.isEmpty)
        #expect(sleeper.durations.isEmpty)
    }

    @Test func alreadyCancelledTaskThrowsCancelledBeforeFirstSend() async {
        let (client, spy, sleeper) = makeClient()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await client.sendMagicPacket(macAddress: sampleMAC, toStaticIP: sampleHost)
        }

        await #expect(throws: WebOSError.cancelled) {
            try await task.value
        }
        #expect(spy.recordedSends.isEmpty)
        #expect(sleeper.durations.isEmpty)
    }

    // MARK: - Network sender cancellation & error mapping

    @Test func networkUDPSenderWithPreCancelledTaskThrowsCancelled() async {
        let sender = NetworkUDPDatagramSender()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await sender.send(data: Data(repeating: 0xAB, count: 102), toHost: sampleHost, port: 9)
        }

        await #expect(throws: WebOSError.cancelled) {
            try await task.value
        }
    }

    @Test func mapsOnlyPermissionErrorsToLocalNetworkPermissionDenied() {
        #expect(NetworkUDPDatagramSender.mapNWError(.posix(.EPERM)) == .localNetworkPermissionDenied)
        #expect(NetworkUDPDatagramSender.mapNWError(.posix(.EACCES)) == .localNetworkPermissionDenied)
    }

    @Test func mapsUnreachableAndOtherTransportErrorsToWakeOnLANFailed() {
        let unreachable = NWError.posix(.ENETUNREACH)
        #expect(
            NetworkUDPDatagramSender.mapNWError(unreachable)
                == .wakeOnLANFailed(underlying: unreachable.localizedDescription)
        )

        let refused = NWError.posix(.ECONNREFUSED)
        #expect(
            NetworkUDPDatagramSender.mapNWError(refused)
                == .wakeOnLANFailed(underlying: refused.localizedDescription)
        )
    }
}
