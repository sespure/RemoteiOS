// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Network
import Testing
@testable import WebOSClient

private let livingRoomService = BonjourServiceResult(name: "Living Room TV", type: "_webos._tcp", domain: "local.")
private let kitchenService = BonjourServiceResult(name: "Kitchen TV", type: "_webos._tcp", domain: "local.")
private let bedroomService = BonjourServiceResult(name: "Bedroom TV", type: "_webos._tcp", domain: "local.")

private func discoveredTV(for service: BonjourServiceResult) -> DiscoveredTV {
    DiscoveredTV(
        id: "\(service.name).\(service.type).\(service.domain)",
        name: service.name
    )
}

/// Deterministic fake for `BonjourBrowserSession`; tests drive results and state changes manually.
private final class FakeBonjourBrowserSession: BonjourBrowserSession, @unchecked Sendable {
    private let lock = NSLock()
    private var resultHandler: (@Sendable ([BonjourServiceResult]) -> Void)?
    private var stateHandler: (@Sendable (BonjourBrowserState) -> Void)?
    private var started = false
    private var cancelled = false
    private var cancelInvocations = 0

    var isCancelled: Bool {
        lock.withLock { cancelled }
    }

    var wasStarted: Bool {
        lock.withLock { started }
    }

    var cancelCount: Int {
        lock.withLock { cancelInvocations }
    }

    func start(
        resultHandler: @escaping @Sendable ([BonjourServiceResult]) -> Void,
        stateHandler: @escaping @Sendable (BonjourBrowserState) -> Void
    ) {
        lock.withLock {
            guard !cancelled, !started else { return }
            started = true
            self.resultHandler = resultHandler
            self.stateHandler = stateHandler
        }
    }

    func cancel() {
        lock.withLock {
            cancelled = true
            cancelInvocations += 1
        }
    }

    func emitResults(_ results: [BonjourServiceResult]) {
        let handler = lock.withLock { resultHandler }
        handler?(results)
    }

    func emitState(_ state: BonjourBrowserState) {
        let handler = lock.withLock { stateHandler }
        handler?(state)
    }
}

private final class FakeBonjourSessionFactory: @unchecked Sendable {
    private let lock = NSLock()
    private var sessions: [FakeBonjourBrowserSession] = []
    private var serviceTypes: [String] = []

    func makeSession(serviceType: String) -> FakeBonjourBrowserSession {
        let session = FakeBonjourBrowserSession()
        lock.withLock {
            sessions.append(session)
            serviceTypes.append(serviceType)
        }
        return session
    }

    var createdSessions: [FakeBonjourBrowserSession] {
        lock.withLock { sessions }
    }

    var requestedServiceTypes: [String] {
        lock.withLock { serviceTypes }
    }

    var latest: FakeBonjourBrowserSession {
        guard let session = createdSessions.last else {
            fatalError("No Bonjour session was created")
        }
        return session
    }
}

/// Deterministic resolver that immediately reports "no endpoint" (name-only behavior).
private struct NoEndpointResolver: BonjourEndpointResolving {
    func resolveEndpoint(for service: BonjourServiceResult) async -> BonjourResolvedEndpoint? {
        nil
    }
}

/// Deterministic resolver whose completions and cancellation observations are driven by tests.
private final class ControlledEndpointResolver: BonjourEndpointResolving, @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [UUID: CheckedContinuation<BonjourResolvedEndpoint?, Never>] = [:]
    private var activeCallByKey: [String: UUID] = [:]
    private var cancelledCallIDs: Set<UUID> = []
    private var started: [String] = []
    private var cancelled: [String] = []
    private var cancelInvocations = 0
    private let resumeOnCancel: Bool

    init(resumeOnCancel: Bool = true) {
        self.resumeOnCancel = resumeOnCancel
    }

    func resolveEndpoint(for service: BonjourServiceResult) async -> BonjourResolvedEndpoint? {
        let key = service.name
        let callID = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<BonjourResolvedEndpoint?, Never>) in
                let shouldResumeImmediately: Bool = lock.withLock {
                    started.append(key)
                    if cancelledCallIDs.contains(callID) {
                        return true
                    }
                    continuations[callID] = continuation
                    activeCallByKey[key] = callID
                    return false
                }
                if shouldResumeImmediately {
                    continuation.resume(returning: nil)
                }
            }
        } onCancel: {
            let continuation: CheckedContinuation<BonjourResolvedEndpoint?, Never>? = lock.withLock {
                cancelInvocations += 1
                cancelled.append(key)
                cancelledCallIDs.insert(callID)
                guard resumeOnCancel else { return nil }
                if activeCallByKey[key] == callID {
                    activeCallByKey.removeValue(forKey: key)
                }
                return continuations.removeValue(forKey: callID)
            }
            continuation?.resume(returning: nil)
        }
    }

    @discardableResult
    func complete(_ service: BonjourServiceResult, with endpoint: BonjourResolvedEndpoint?) -> Bool {
        let continuation: CheckedContinuation<BonjourResolvedEndpoint?, Never>? = lock.withLock {
            guard let callID = activeCallByKey[service.name] else { return nil }
            activeCallByKey.removeValue(forKey: service.name)
            return continuations.removeValue(forKey: callID)
        }
        guard let continuation else { return false }
        continuation.resume(returning: endpoint)
        return true
    }

    func hasStarted(_ service: BonjourServiceResult) -> Bool {
        lock.withLock { started.contains(service.name) }
    }

    func startedCount(_ service: BonjourServiceResult) -> Int {
        lock.withLock { started.filter { $0 == service.name }.count }
    }

    func wasCancelled(_ service: BonjourServiceResult) -> Bool {
        lock.withLock { cancelled.contains(service.name) }
    }

    var cancelCount: Int {
        lock.withLock { cancelInvocations }
    }
}

/// Consumes an `AsyncStream<DiscoveredTV>` on a background task and records emitted values.
private final class DiscoveryStreamObserver: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [DiscoveredTV] = []
    private var finished = false
    private var consumer: Task<Void, Never>?

    init(_ stream: AsyncStream<DiscoveredTV>) {
        consumer = Task { [weak self] in
            for await tv in stream {
                self?.append(tv)
            }
            self?.markFinished()
        }
    }

    deinit {
        consumer?.cancel()
    }

    private func append(_ tv: DiscoveredTV) {
        lock.withLock { events.append(tv) }
    }

    private func markFinished() {
        lock.withLock { finished = true }
    }

    var snapshot: [DiscoveredTV] {
        lock.withLock { events }
    }

    var count: Int {
        lock.withLock { events.count }
    }

    var isFinished: Bool {
        lock.withLock { finished }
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

private func waitUntilAsync(
    timeout: Duration = .seconds(2),
    _ condition: @escaping @Sendable () async -> Bool
) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while true {
        if await condition() { return true }
        if clock.now >= deadline { return false }
        await Task.yield()
    }
}

private func makeBrowser(
    factory: FakeBonjourSessionFactory,
    resolver: any BonjourEndpointResolving = NoEndpointResolver()
) -> BonjourTVBrowser {
    BonjourTVBrowser(
        sessionFactory: { factory.makeSession(serviceType: $0) },
        endpointResolver: resolver
    )
}

private func consumeFirstAndDropStream(
    browser: BonjourTVBrowser,
    factory: FakeBonjourSessionFactory,
    results: [BonjourServiceResult]
) async -> DiscoveredTV? {
    let stream = browser.discover()
    let session = factory.latest
    session.emitResults(results)
    var first: DiscoveredTV?
    for await tv in stream {
        first = tv
        break
    }
    return first
}

private func collect(_ stream: AsyncStream<DiscoveredTV>) async -> [DiscoveredTV] {
    var received: [DiscoveredTV] = []
    for await tv in stream {
        received.append(tv)
    }
    return received
}

/// Opens a discovery, emits the given results, consumes only the first element, and lets the
/// stream go out of scope so `onTermination` runs before returning.
private func consumeFirstThenDropStream(
    browser: BonjourTVBrowser,
    factory: FakeBonjourSessionFactory,
    results: [BonjourServiceResult]
) async -> (first: DiscoveredTV?, session: FakeBonjourBrowserSession) {
    let stream = browser.discover()
    let session = factory.latest
    session.emitResults(results)
    var first: DiscoveredTV?
    for await tv in stream {
        first = tv
        break
    }
    return (first, session)
}

@Suite("BonjourTVBrowser")
struct BonjourTVBrowserTests {
    @Test func emitsEachServiceOnceAcrossDuplicateAndRepeatedUpdates() async {
        let factory = FakeBonjourSessionFactory()
        let browser = makeBrowser(factory: factory)
        let stream = browser.discover()
        let session = factory.latest

        session.emitResults([livingRoomService, livingRoomService])
        session.emitResults([livingRoomService, kitchenService])
        session.emitResults([kitchenService, livingRoomService])
        session.emitResults([livingRoomService, kitchenService])

        await browser.stop()
        let received = await collect(stream)
        #expect(received == [discoveredTV(for: livingRoomService), discoveredTV(for: kitchenService)])
    }

    @Test func multipleResultUpdatesEmitNewServicesAndReemitReappearingServices() async {
        let factory = FakeBonjourSessionFactory()
        let browser = makeBrowser(factory: factory)
        let stream = browser.discover()
        let session = factory.latest

        session.emitResults([livingRoomService, kitchenService])
        session.emitResults([kitchenService, bedroomService])
        session.emitResults([bedroomService, kitchenService, livingRoomService])

        await browser.stop()
        let received = await collect(stream)
        #expect(received == [
            discoveredTV(for: livingRoomService),
            discoveredTV(for: kitchenService),
            discoveredTV(for: bedroomService),
            discoveredTV(for: livingRoomService)
        ])
    }

    @Test func stopFinishesStreamCancelsSessionAndClearsState() async {
        let factory = FakeBonjourSessionFactory()
        let browser = makeBrowser(factory: factory)
        let stream = browser.discover()
        let session = factory.latest
        #expect(session.wasStarted)
        session.emitResults([livingRoomService, kitchenService])

        await browser.stop()
        #expect(session.cancelCount == 1)
        #expect(session.isCancelled)

        // Events after stop are ignored and repeated stop is idempotent.
        session.emitResults([bedroomService])
        await browser.stop()
        #expect(session.cancelCount == 1)

        let received = await collect(stream)
        #expect(received == [discoveredTV(for: livingRoomService), discoveredTV(for: kitchenService)])
    }

    @Test func stopWithoutActiveDiscoveryIsNoOpAndNextDiscoveryStartsCleanly() async {
        let factory = FakeBonjourSessionFactory()
        let browser = makeBrowser(factory: factory)

        await browser.stop()
        #expect(factory.createdSessions.isEmpty)

        let stream = browser.discover()
        let session = factory.latest
        #expect(factory.createdSessions.count == 1)
        #expect(session.wasStarted)
        session.emitResults([livingRoomService])
        await browser.stop()

        #expect(await collect(stream) == [discoveredTV(for: livingRoomService)])
    }

    @Test func newDiscoverReplacesPreviousSessionAndFinishesOldStream() async {
        let factory = FakeBonjourSessionFactory()
        let browser = makeBrowser(factory: factory)

        let firstStream = browser.discover()
        let firstSession = factory.latest
        firstSession.emitResults([livingRoomService, kitchenService])

        let secondStream = browser.discover()
        #expect(factory.createdSessions.count == 2)
        let secondSession = factory.latest
        #expect(firstSession.cancelCount == 1)
        #expect(firstSession.isCancelled)
        #expect(secondSession.cancelCount == 0)
        #expect(secondSession.wasStarted)

        // Late events from the replaced session must be ignored.
        firstSession.emitResults([bedroomService])
        firstSession.emitState(.failed("late failure"))
        secondSession.emitResults([bedroomService])

        await browser.stop()
        #expect(secondSession.cancelCount == 1)

        let firstReceived = await collect(firstStream)
        let secondReceived = await collect(secondStream)
        #expect(firstReceived == [discoveredTV(for: livingRoomService), discoveredTV(for: kitchenService)])
        #expect(secondReceived == [discoveredTV(for: bedroomService)])
    }

    @Test func browserFailureFinishesStreamClearsStateAndAllowsNewDiscovery() async {
        let factory = FakeBonjourSessionFactory()
        let browser = makeBrowser(factory: factory)
        let stream = browser.discover()
        let failedSession = factory.latest
        failedSession.emitResults([livingRoomService])
        failedSession.emitState(.failed("Bonjour browse failed"))

        #expect(failedSession.cancelCount == 1)
        #expect(failedSession.isCancelled)

        // Events after failure are ignored.
        failedSession.emitResults([kitchenService])
        let firstReceived = await collect(stream)
        #expect(firstReceived == [discoveredTV(for: livingRoomService)])

        let secondStream = browser.discover()
        #expect(factory.createdSessions.count == 2)
        let secondSession = factory.latest
        #expect(secondSession.cancelCount == 0)
        #expect(secondSession.wasStarted)
        secondSession.emitResults([livingRoomService])

        await browser.stop()
        #expect(secondSession.cancelCount == 1)
        let secondReceived = await collect(secondStream)
        #expect(secondReceived == [discoveredTV(for: livingRoomService)])
    }

    @Test func browserCancellationFinishesStreamAndCancelsSession() async {
        let factory = FakeBonjourSessionFactory()
        let browser = makeBrowser(factory: factory)
        let stream = browser.discover()
        let session = factory.latest
        session.emitResults([livingRoomService])

        session.emitState(.cancelled)
        #expect(session.cancelCount == 1)
        #expect(session.isCancelled)

        session.emitResults([kitchenService])
        await browser.stop()
        #expect(session.cancelCount == 1)

        let received = await collect(stream)
        #expect(received == [discoveredTV(for: livingRoomService)])
    }

    @Test func nonTerminalStatesKeepStreamActive() async {
        let factory = FakeBonjourSessionFactory()
        let browser = makeBrowser(factory: factory)
        let stream = browser.discover()
        let session = factory.latest

        session.emitState(.setup)
        session.emitState(.waiting("Waiting for local network permission"))
        session.emitState(.ready)
        session.emitResults([livingRoomService])
        #expect(session.cancelCount == 0)

        await browser.stop()
        #expect(await collect(stream) == [discoveredTV(for: livingRoomService)])
    }

    @Test func browserStateAggregationWaitsForEveryServiceTypeToFailOrCancel() {
        #expect(BonjourBrowserStateAggregator.aggregate([:], expectedCount: 3) == nil)

        #expect(BonjourBrowserStateAggregator.aggregate(
            [0: .failed("primary failed"), 1: .setup, 2: .waiting("permission required")],
            expectedCount: 3
        ) == .waiting("permission required"))
        #expect(BonjourBrowserStateAggregator.aggregate(
            [0: .failed("primary failed"), 1: .ready],
            expectedCount: 3
        ) == .ready)
        #expect(BonjourBrowserStateAggregator.aggregate(
            [0: .failed("primary failed"), 1: .failed("fallback failed"), 2: .failed("other failed")],
            expectedCount: 3
        ) == .failed("primary failed"))
        #expect(BonjourBrowserStateAggregator.aggregate(
            [0: .cancelled, 1: .cancelled, 2: .cancelled],
            expectedCount: 3
        ) == .cancelled)
        #expect(BonjourBrowserStateAggregator.aggregate(
            [0: .failed("primary failed"), 1: .cancelled, 2: .cancelled],
            expectedCount: 3
        ) == .failed("primary failed"))
    }

    @Test func endpointResolverBoundsInvalidTimeouts() {
        #expect(NWBonjourEndpointResolver(timeoutSeconds: -1).timeoutSeconds == 0)
        #expect(NWBonjourEndpointResolver(timeoutSeconds: .nan).timeoutSeconds == 3)
        #expect(NWBonjourEndpointResolver(timeoutSeconds: .infinity).timeoutSeconds == 3)
        #expect(NWBonjourEndpointResolver(timeoutSeconds: .greatestFiniteMagnitude).timeoutSeconds == 30)
    }

    @Test func consumerStoppingIterationCancelsSession() async {
        let factory = FakeBonjourSessionFactory()
        let browser = makeBrowser(factory: factory)

        let outcome = await consumeFirstThenDropStream(
            browser: browser,
            factory: factory,
            results: [livingRoomService, kitchenService]
        )
        #expect(outcome.first == discoveredTV(for: livingRoomService))
        #expect(outcome.session.cancelCount == 1)
        #expect(outcome.session.isCancelled)

        // Late events after stream termination are ignored and stop is safe.
        outcome.session.emitResults([bedroomService])
        await browser.stop()
        #expect(outcome.session.cancelCount == 1)
    }

    @Test func fallbackServiceTypesCoverSupportedLGAdvertisements() {
        #expect(NWBrowserSession.fallbackServiceTypes == ["_lg-smart-device._tcp", "_lge-ssap._tcp"])
    }

    @Test func forwardsServiceTypeToSessionFactory() async {
        let defaultFactory = FakeBonjourSessionFactory()
        let defaultBrowser = makeBrowser(factory: defaultFactory)
        let defaultStream = defaultBrowser.discover()
        await defaultBrowser.stop()
        _ = await collect(defaultStream)
        #expect(defaultFactory.requestedServiceTypes == ["_webos._tcp"])

        let customFactory = FakeBonjourSessionFactory()
        let customBrowser = BonjourTVBrowser(
            serviceType: "_remote._tcp",
            sessionFactory: { customFactory.makeSession(serviceType: $0) },
            endpointResolver: NoEndpointResolver()
        )
        let customStream = customBrowser.discover()
        await customBrowser.stop()
        _ = await collect(customStream)
        #expect(customFactory.requestedServiceTypes == ["_remote._tcp"])
    }

    // MARK: - Endpoint resolution

    @Test func successfulResolutionEmitsUpdatedTVWithSameIDHostAndPort() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver()
        let browser = makeBrowser(factory: factory, resolver: resolver)
        let stream = browser.discover()
        let observer = DiscoveryStreamObserver(stream)
        let session = factory.latest

        session.emitResults([livingRoomService])
        #expect(await waitUntil { observer.count == 1 })
        #expect(observer.snapshot == [discoveredTV(for: livingRoomService)])
        #expect(await waitUntil { resolver.hasStarted(livingRoomService) })

        let endpoint = BonjourResolvedEndpoint(host: "192.168.1.42", port: 3000)
        #expect(resolver.complete(livingRoomService, with: endpoint))
        #expect(await waitUntil { observer.count == 2 })

        let nameOnly = discoveredTV(for: livingRoomService)
        let resolved = DiscoveredTV(
            id: nameOnly.id,
            name: nameOnly.name,
            host: endpoint.host,
            port: endpoint.port
        )
        #expect(observer.snapshot == [nameOnly, resolved])
        #expect(await waitUntilAsync { await browser.pendingResolutionCount == 0 })

        // Subsequent browse updates reuse the resolved endpoint without duplicate emissions.
        session.emitResults([livingRoomService])
        for _ in 0..<20 {
            await Task.yield()
        }
        #expect(observer.snapshot == [nameOnly, resolved])

        await browser.stop()
        #expect(await waitUntil { observer.isFinished })
        #expect(observer.snapshot == [nameOnly, resolved])
        #expect(session.cancelCount == 1)
    }

    @Test func nilResolutionKeepsNameOnlyWithoutDuplicateEmission() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver()
        let browser = makeBrowser(factory: factory, resolver: resolver)
        let stream = browser.discover()
        let observer = DiscoveryStreamObserver(stream)
        let session = factory.latest

        session.emitResults([livingRoomService])
        #expect(await waitUntil { observer.count == 1 })
        #expect(await waitUntil { resolver.hasStarted(livingRoomService) })

        #expect(resolver.complete(livingRoomService, with: nil))
        #expect(await waitUntilAsync { await browser.pendingResolutionCount == 0 })

        // Repeated browse updates for the same present service must not retry or re-emit.
        session.emitResults([livingRoomService])
        for _ in 0..<20 {
            await Task.yield()
        }
        #expect(resolver.startedCount(livingRoomService) == 1)

        await browser.stop()
        #expect(await waitUntil { observer.isFinished })
        #expect(observer.snapshot == [discoveredTV(for: livingRoomService)])
    }

    @Test func staleResolutionAfterStopIsIgnored() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver(resumeOnCancel: false)
        let browser = makeBrowser(factory: factory, resolver: resolver)
        let stream = browser.discover()
        let observer = DiscoveryStreamObserver(stream)
        let session = factory.latest

        session.emitResults([livingRoomService])
        #expect(await waitUntil { observer.count == 1 })
        #expect(await waitUntil { resolver.hasStarted(livingRoomService) })

        await browser.stop()
        #expect(await waitUntil { observer.isFinished })
        #expect(await waitUntil { resolver.wasCancelled(livingRoomService) })
        #expect(session.cancelCount == 1)

        // Late completion after stop must not emit or invoke callbacks on the finished stream.
        #expect(resolver.complete(
            livingRoomService,
            with: BonjourResolvedEndpoint(host: "192.168.1.42", port: 3000)
        ))
        for _ in 0..<50 {
            await Task.yield()
        }
        #expect(observer.snapshot == [discoveredTV(for: livingRoomService)])
        #expect(observer.isFinished)
    }

    @Test func staleResolutionAfterReplacementIsIgnored() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver(resumeOnCancel: false)
        let browser = makeBrowser(factory: factory, resolver: resolver)

        let firstStream = browser.discover()
        let firstObserver = DiscoveryStreamObserver(firstStream)
        let firstSession = factory.latest
        firstSession.emitResults([livingRoomService])
        #expect(await waitUntil { firstObserver.count == 1 })
        #expect(await waitUntil { resolver.hasStarted(livingRoomService) })

        let secondStream = browser.discover()
        let secondObserver = DiscoveryStreamObserver(secondStream)
        let secondSession = factory.latest
        #expect(firstSession.cancelCount == 1)
        #expect(await waitUntil { firstObserver.isFinished })
        #expect(await waitUntil { resolver.wasCancelled(livingRoomService) })

        // Late completion from the replaced discovery must be ignored by both streams.
        #expect(resolver.complete(
            livingRoomService,
            with: BonjourResolvedEndpoint(host: "192.168.1.42", port: 3000)
        ))
        for _ in 0..<50 {
            await Task.yield()
        }
        #expect(firstObserver.snapshot == [discoveredTV(for: livingRoomService)])

        secondSession.emitResults([kitchenService])
        #expect(await waitUntil { secondObserver.count == 1 })
        #expect(secondObserver.snapshot == [discoveredTV(for: kitchenService)])
        #expect(await waitUntil { resolver.hasStarted(kitchenService) })

        await browser.stop()
        #expect(await waitUntil { secondObserver.isFinished })
        #expect(resolver.complete(kitchenService, with: nil))
        for _ in 0..<20 {
            await Task.yield()
        }
        #expect(secondObserver.snapshot == [discoveredTV(for: kitchenService)])
    }

    @Test func resolutionRejectsPublicIPv4AndIPv6Hosts() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver()
        let browser = makeBrowser(factory: factory, resolver: resolver)
        let stream = browser.discover()
        let observer = DiscoveryStreamObserver(stream)
        let session = factory.latest

        session.emitResults([livingRoomService, kitchenService])
        #expect(await waitUntil { observer.count == 2 })
        #expect(await waitUntil {
            resolver.hasStarted(livingRoomService) && resolver.hasStarted(kitchenService)
        })

        #expect(resolver.complete(
            livingRoomService,
            with: BonjourResolvedEndpoint(host: "8.8.8.8", port: 3000)
        ))
        #expect(resolver.complete(
            kitchenService,
            with: BonjourResolvedEndpoint(host: "2001:db8::1", port: 3000)
        ))
        #expect(await waitUntilAsync { await browser.pendingResolutionCount == 0 })
        for _ in 0..<20 {
            await Task.yield()
        }

        await browser.stop()
        #expect(await waitUntil { observer.isFinished })
        #expect(observer.snapshot == [discoveredTV(for: livingRoomService), discoveredTV(for: kitchenService)])
    }

    @Test func resolutionRejectsNonIPv4HostnamesAndInvalidPorts() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver()
        let browser = makeBrowser(factory: factory, resolver: resolver)
        let stream = browser.discover()
        let observer = DiscoveryStreamObserver(stream)
        let session = factory.latest

        session.emitResults([livingRoomService, kitchenService])
        #expect(await waitUntil { observer.count == 2 })
        #expect(await waitUntil {
            resolver.hasStarted(livingRoomService) && resolver.hasStarted(kitchenService)
        })

        #expect(resolver.complete(
            livingRoomService,
            with: BonjourResolvedEndpoint(host: "tv.local", port: 3000)
        ))
        #expect(resolver.complete(
            kitchenService,
            with: BonjourResolvedEndpoint(host: "192.168.1.50", port: 0)
        ))
        #expect(await waitUntilAsync { await browser.pendingResolutionCount == 0 })
        for _ in 0..<20 {
            await Task.yield()
        }

        await browser.stop()
        #expect(await waitUntil { observer.isFinished })
        #expect(observer.snapshot == [discoveredTV(for: livingRoomService), discoveredTV(for: kitchenService)])
    }

    @Test func stopCancelsAllInFlightResolutions() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver()
        let browser = makeBrowser(factory: factory, resolver: resolver)
        let stream = browser.discover()
        let observer = DiscoveryStreamObserver(stream)
        let session = factory.latest

        session.emitResults([livingRoomService, kitchenService])
        #expect(await waitUntil { observer.count == 2 })
        #expect(await waitUntil {
            resolver.hasStarted(livingRoomService) && resolver.hasStarted(kitchenService)
        })

        await browser.stop()

        #expect(await waitUntil { resolver.cancelCount == 2 })
        #expect(resolver.wasCancelled(livingRoomService))
        #expect(resolver.wasCancelled(kitchenService))
        #expect(session.cancelCount == 1)
        #expect(await waitUntil { observer.isFinished })
        #expect(await browser.pendingResolutionCount == 0)
        #expect(observer.snapshot == [discoveredTV(for: livingRoomService), discoveredTV(for: kitchenService)])
    }

    @Test func browserFailureCancelsInFlightResolutions() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver()
        let browser = makeBrowser(factory: factory, resolver: resolver)
        let stream = browser.discover()
        let observer = DiscoveryStreamObserver(stream)
        let session = factory.latest

        session.emitResults([livingRoomService])
        #expect(await waitUntil { observer.count == 1 })
        #expect(await waitUntil { resolver.hasStarted(livingRoomService) })

        session.emitState(.failed("Bonjour browse failed"))

        #expect(await waitUntil { resolver.wasCancelled(livingRoomService) })
        #expect(await waitUntil { observer.isFinished })
        #expect(await browser.pendingResolutionCount == 0)
        #expect(observer.snapshot == [discoveredTV(for: livingRoomService)])
    }

    @Test func streamTerminationCancelsInFlightResolutions() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver()
        let browser = makeBrowser(factory: factory, resolver: resolver)

        let first = await consumeFirstAndDropStream(
            browser: browser,
            factory: factory,
            results: [livingRoomService, kitchenService]
        )
        #expect(first == discoveredTV(for: livingRoomService))

        #expect(await waitUntil { resolver.wasCancelled(livingRoomService) })
        #expect(await waitUntil { resolver.wasCancelled(kitchenService) })
        #expect(await waitUntil { resolver.cancelCount == 2 })
        #expect(await waitUntil { factory.latest.cancelCount == 1 })
        #expect(await waitUntilAsync { await browser.pendingResolutionCount == 0 })
    }

    @Test func serviceDisappearingCancelsItsResolutionAndReappearanceResolvesAgain() async {
        let factory = FakeBonjourSessionFactory()
        let resolver = ControlledEndpointResolver()
        let browser = makeBrowser(factory: factory, resolver: resolver)
        let stream = browser.discover()
        let observer = DiscoveryStreamObserver(stream)
        let session = factory.latest

        session.emitResults([livingRoomService])
        #expect(await waitUntil { observer.count == 1 })
        #expect(await waitUntil { resolver.hasStarted(livingRoomService) })

        // Service disappears before resolving: its task is cancelled and state forgotten.
        session.emitResults([kitchenService])
        #expect(await waitUntil { observer.count == 2 })
        #expect(await waitUntil { resolver.wasCancelled(livingRoomService) })

        // Service reappears: emitted name-only again and resolved with a fresh task.
        session.emitResults([kitchenService, livingRoomService])
        #expect(await waitUntil { observer.count == 3 })
        #expect(await waitUntil { resolver.startedCount(livingRoomService) == 2 })

        let endpoint = BonjourResolvedEndpoint(host: "192.168.1.42", port: 3000)
        #expect(resolver.complete(livingRoomService, with: endpoint))
        #expect(await waitUntil { observer.count == 4 })

        let nameOnly = discoveredTV(for: livingRoomService)
        let resolved = DiscoveredTV(
            id: nameOnly.id,
            name: nameOnly.name,
            host: endpoint.host,
            port: endpoint.port
        )
        #expect(observer.snapshot == [
            nameOnly,
            discoveredTV(for: kitchenService),
            nameOnly,
            resolved
        ])

        await browser.stop()
        #expect(await waitUntil { observer.isFinished })
        #expect(await waitUntil { resolver.wasCancelled(kitchenService) })
        #expect(await browser.pendingResolutionCount == 0)
    }

    @Test func endpointMapperAcceptsOnlyPrivateOrLinkLocalIPv4AndValidPort() {
        let privateEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host("192.168.1.42"),
            port: NWEndpoint.Port(rawValue: 3000)!
        )
        #expect(
            BonjourEndpointMapper.resolvedEndpoint(from: privateEndpoint)
                == BonjourResolvedEndpoint(host: "192.168.1.42", port: 3000)
        )

        let linkLocalEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host("169.254.10.20"),
            port: NWEndpoint.Port(rawValue: 3001)!
        )
        #expect(
            BonjourEndpointMapper.resolvedEndpoint(from: linkLocalEndpoint)
                == BonjourResolvedEndpoint(host: "169.254.10.20", port: 3001)
        )

        let publicIPv4Endpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host("8.8.8.8"),
            port: NWEndpoint.Port(rawValue: 3000)!
        )
        #expect(BonjourEndpointMapper.resolvedEndpoint(from: publicIPv4Endpoint) == nil)

        let publicIPv6Endpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host("2001:db8::1"),
            port: NWEndpoint.Port(rawValue: 3000)!
        )
        #expect(BonjourEndpointMapper.resolvedEndpoint(from: publicIPv6Endpoint) == nil)

        let hostnameEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host("tv.local"),
            port: NWEndpoint.Port(rawValue: 3000)!
        )
        #expect(BonjourEndpointMapper.resolvedEndpoint(from: hostnameEndpoint) == nil)

        let zeroPortEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host("192.168.1.42"),
            port: NWEndpoint.Port(rawValue: 0)!
        )
        #expect(BonjourEndpointMapper.resolvedEndpoint(from: zeroPortEndpoint) == nil)

        let serviceEndpoint = NWEndpoint.service(
            name: "Living Room TV",
            type: "_webos._tcp",
            domain: "local.",
            interface: nil
        )
        #expect(BonjourEndpointMapper.resolvedEndpoint(from: serviceEndpoint) == nil)
    }
}
