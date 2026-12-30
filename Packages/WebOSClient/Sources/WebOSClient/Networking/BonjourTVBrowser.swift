// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Network

/// A Bonjour service endpoint discovered by a browser session.
internal struct BonjourServiceResult: Sendable, Equatable, Hashable {
    let name: String
    let type: String
    let domain: String
}

/// Resolved network endpoint for a discovered Bonjour service.
internal struct BonjourResolvedEndpoint: Sendable, Equatable, Hashable {
    let host: String
    let port: Int

    init(host: String, port: Int) {
        self.host = host
        self.port = port
    }
}

/// Best-effort resolver that turns a Bonjour service description into a private or
/// link-local IPv4 host and TCP port. Returning `nil` leaves the emitted ``DiscoveredTV``
/// name-only.
internal protocol BonjourEndpointResolving: Sendable {
    func resolveEndpoint(for service: BonjourServiceResult) async -> BonjourResolvedEndpoint?
}

/// Pure endpoint mapping helpers for ``NWBonjourEndpointResolver`` so endpoint filtering
/// is deterministic and unit-testable.
internal enum BonjourEndpointMapper {
    /// Accepts only `.hostPort` endpoints whose host is an IPv4 private/link-local literal
    /// and whose port is in `1...65535`; IPv6, hostnames, public IPv4, and port `0` map to `nil`.
    static func resolvedEndpoint(from endpoint: NWEndpoint) -> BonjourResolvedEndpoint? {
        guard case let .hostPort(host, port) = endpoint,
              let hostString = ipv4String(from: host),
              IPAddressValidator.isPrivateOrLinkLocalIPv4(hostString) else {
            return nil
        }
        let portNumber = Int(port.rawValue)
        guard (1...65535).contains(portNumber) else { return nil }
        return BonjourResolvedEndpoint(host: hostString, port: portNumber)
    }

    static func ipv4String(from host: NWEndpoint.Host) -> String? {
        guard case let .ipv4(address) = host else { return nil }
        let bytes = [UInt8](address.rawValue)
        guard bytes.count == 4 else { return nil }
        return "\(bytes[0]).\(bytes[1]).\(bytes[2]).\(bytes[3])"
    }
}

/// Production resolver using a short-lived TCP `NWConnection` to the Bonjour service endpoint.
/// Waits up to ``defaultTimeoutSeconds`` for `.ready`, inspects the resolved remote endpoint,
/// filters it to a private or link-local IPv4 host, then cancels the connection. Any failure,
/// timeout, or task cancellation resolves to `nil`.
internal struct NWBonjourEndpointResolver: BonjourEndpointResolving {
    static let defaultTimeoutSeconds: Double = 3.0
    private static let maximumTimeoutSeconds: Double = 30.0

    let timeoutSeconds: Double

    init(timeoutSeconds: Double = NWBonjourEndpointResolver.defaultTimeoutSeconds) {
        self.timeoutSeconds = timeoutSeconds.isFinite
            ? min(max(0, timeoutSeconds), Self.maximumTimeoutSeconds)
            : Self.defaultTimeoutSeconds
    }

    func resolveEndpoint(for service: BonjourServiceResult) async -> BonjourResolvedEndpoint? {
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = false
        let connection = NWConnection(
            to: .service(
                name: service.name,
                type: service.type,
                domain: service.domain,
                interface: nil
            ),
            using: parameters
        )
        let handle = BonjourConnectionHandle(connection)
        let queue = DispatchQueue(label: "com.example.remoteios.bonjour.endpoint")
        let box = BonjourResolutionBox()

        let resolved: BonjourResolvedEndpoint? = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<BonjourResolvedEndpoint?, Never>) in
                box.install(continuation)
                connection.stateUpdateHandler = { [weak connection] state in
                    switch state {
                    case .ready:
                        let endpoint = connection?.currentPath?.remoteEndpoint
                        box.finish(with: endpoint.flatMap(BonjourEndpointMapper.resolvedEndpoint(from:)))
                    case .failed, .cancelled:
                        box.finish(with: nil)
                    default:
                        break
                    }
                }
                if Task.isCancelled {
                    handle.cancel()
                    box.finish(with: nil)
                    return
                }
                guard handle.start(on: queue) else {
                    box.finish(with: nil)
                    return
                }
                queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                    box.finish(with: nil)
                }
            }
        } onCancel: {
            handle.cancel()
            box.finish(with: nil)
        }

        connection.stateUpdateHandler = nil
        handle.cancel()
        guard !Task.isCancelled else { return nil }
        return resolved
    }
}

/// `@unchecked Sendable` cancellation handle for a non-`Sendable` `NWConnection`
/// captured by the task cancellation handler.
private final class BonjourConnectionHandle: @unchecked Sendable {
    private let connection: NWConnection
    private let lock = NSLock()
    private var isCancelled = false

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    func start(on queue: DispatchQueue) -> Bool {
        lock.withLock {
            guard !isCancelled else { return false }
            connection.start(queue: queue)
            return true
        }
    }

    func cancel() {
        let shouldCancel = lock.withLock { () -> Bool in
            guard !isCancelled else { return false }
            isCancelled = true
            return true
        }
        if shouldCancel {
            connection.cancel()
        }
    }
}

/// Single-resume, cancellation-safe bridge between a checked continuation and
/// `NWConnection` callbacks. Completion may arrive before the continuation is installed.
private final class BonjourResolutionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<BonjourResolvedEndpoint?, Never>?
    private var pendingResult: BonjourResolvedEndpoint??
    private var isFinished = false

    func install(_ continuation: CheckedContinuation<BonjourResolvedEndpoint?, Never>) {
        let immediate: (CheckedContinuation<BonjourResolvedEndpoint?, Never>, BonjourResolvedEndpoint?)? = lock.withLock {
            if isFinished {
                return (continuation, pendingResult ?? nil)
            }
            self.continuation = continuation
            return nil
        }
        if let immediate {
            immediate.0.resume(returning: immediate.1)
        }
    }

    func finish(with result: BonjourResolvedEndpoint?) {
        let pending: (CheckedContinuation<BonjourResolvedEndpoint?, Never>, BonjourResolvedEndpoint?)? = lock.withLock {
            guard !isFinished else { return nil }
            isFinished = true
            if let continuation {
                self.continuation = nil
                return (continuation, result)
            }
            pendingResult = result
            return nil
        }
        if let pending {
            pending.0.resume(returning: pending.1)
        }
    }
}

/// Normalized lifecycle state reported by a Bonjour browser session.
internal enum BonjourBrowserState: Sendable, Equatable {
    case setup
    case waiting(String)
    case ready
    case failed(String)
    case cancelled
}

/// Aggregates lifecycle updates from the parallel Bonjour service-type browsers.
/// A single type failing or cancelling must not end discovery while another is active.
internal enum BonjourBrowserStateAggregator {
    static func aggregate(
        _ statesByIndex: [Int: BonjourBrowserState],
        expectedCount: Int
    ) -> BonjourBrowserState? {
        guard expectedCount > 0 else { return nil }

        let states = statesByIndex.sorted { $0.key < $1.key }.map(\.value)
        if states.count == expectedCount,
           states.allSatisfy({ state in
               switch state {
               case .failed, .cancelled: true
               case .setup, .waiting, .ready: false
               }
           }) {
            if let failure = states.compactMap({ state -> String? in
                guard case let .failed(message) = state else { return nil }
                return message
            }).first {
                return .failed(failure)
            }
            return .cancelled
        }

        if states.contains(where: { if case .ready = $0 { true } else { false } }) {
            return .ready
        }
        if let message = states.compactMap({ state -> String? in
            guard case let .waiting(message) = state else { return nil }
            return message
        }).first {
            return .waiting(message)
        }
        if states.contains(where: { if case .setup = $0 { true } else { false } }) {
            return .setup
        }
        return nil
    }
}

/// Testable seam around `NWBrowser`: starts browsing and reports discovered services and state changes.
internal protocol BonjourBrowserSession: AnyObject, Sendable {
    func start(
        resultHandler: @escaping @Sendable ([BonjourServiceResult]) -> Void,
        stateHandler: @escaping @Sendable (BonjourBrowserState) -> Void
    )
    func cancel()
}

internal typealias BonjourBrowserSessionFactory = @Sendable (String) -> any BonjourBrowserSession

/// Production `BonjourBrowserSession` backed by `Network.framework` (`NWBrowser`).
/// Browses the primary service type plus optional LG webOS fallback types in parallel
/// and merges their deduplicated results.
internal final class NWBrowserSession: BonjourBrowserSession, @unchecked Sendable {
    static let fallbackServiceTypes: [String] = [
        "_lg-smart-device._tcp",
        "_lge-ssap._tcp"
    ]

    private let browsers: [NWBrowser]
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var isStarted = false
    private var isCancelled = false
    private var resultsByBrowserIndex: [Int: [BonjourServiceResult]] = [:]
    private var statesByBrowserIndex: [Int: BonjourBrowserState] = [:]

    init(serviceType: String) {
        var types = [serviceType]
        if serviceType == "_webos._tcp" {
            for fallback in Self.fallbackServiceTypes where !types.contains(fallback) {
                types.append(fallback)
            }
        }
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = false

        self.browsers = types.map { type in
            let descriptor = NWBrowser.Descriptor.bonjour(type: type, domain: "local.")
            return NWBrowser(for: descriptor, using: parameters)
        }
        self.queue = DispatchQueue(label: "com.example.remoteios.bonjour")
    }

    func start(
        resultHandler: @escaping @Sendable ([BonjourServiceResult]) -> Void,
        stateHandler: @escaping @Sendable (BonjourBrowserState) -> Void
    ) {
        let canStart = lock.withLock { () -> Bool in
            guard !isCancelled, !isStarted else { return false }
            isStarted = true
            return true
        }
        guard canStart else { return }

        let totalCount = browsers.count
        for (index, browser) in browsers.enumerated() {
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                guard let self else { return }
                let mapped = results.compactMap { result -> BonjourServiceResult? in
                    guard case let .service(name, type, domain, _) = result.endpoint else {
                        return nil
                    }
                    return BonjourServiceResult(name: name, type: type, domain: domain)
                }
                let merged: [BonjourServiceResult] = self.lock.withLock {
                    self.resultsByBrowserIndex[index] = mapped
                    var seen = Set<BonjourServiceResult>()
                    var combined: [BonjourServiceResult] = []
                    for list in self.resultsByBrowserIndex.values {
                        for item in list where seen.insert(item).inserted {
                            combined.append(item)
                        }
                    }
                    return combined.sorted { lhs, rhs in
                        if lhs.name != rhs.name { return lhs.name < rhs.name }
                        if lhs.type != rhs.type { return lhs.type < rhs.type }
                        return lhs.domain < rhs.domain
                    }
                }
                resultHandler(merged)
            }

            browser.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                let browserState: BonjourBrowserState
                switch state {
                case .setup:
                    browserState = .setup
                case .waiting(let error):
                    browserState = .waiting(error.localizedDescription)
                case .ready:
                    browserState = .ready
                case .failed(let error):
                    browserState = .failed(error.localizedDescription)
                case .cancelled:
                    browserState = .cancelled
                @unknown default:
                    return
                }

                let aggregate = self.lock.withLock { () -> BonjourBrowserState? in
                    guard !self.isCancelled else { return nil }
                    self.statesByBrowserIndex[index] = browserState
                    return BonjourBrowserStateAggregator.aggregate(
                        self.statesByBrowserIndex,
                        expectedCount: totalCount
                    )
                }
                if let aggregate {
                    stateHandler(aggregate)
                }
            }

            let shouldStart = lock.withLock { () -> Bool in
                guard !isCancelled else { return false }
                browser.start(queue: queue)
                return true
            }
            guard shouldStart else { return }
        }
    }

    func cancel() {
        let shouldCancelBrowser = lock.withLock { () -> Bool in
            let wasCancelled = isCancelled
            isCancelled = true
            return !wasCancelled && isStarted
        }
        if shouldCancelBrowser {
            for browser in browsers {
                browser.cancel()
            }
        }
    }
}

/// Lock-protected owner of the single active discovery session.
///
/// `discover()` synchronously linearizes session replacement, so a subsequent `stop()`,
/// a newer `discover()`, or stream termination can never race with a late "set browser" step.
///
/// Each service is initially emitted name-only. A best-effort endpoint resolution task then
/// runs for each present service; if it resolves to a private/link-local IPv4 endpoint while
/// the same discovery token and service are still present, an updated ``DiscoveredTV`` with
/// the same stable id and filled `host`/`port` is emitted so downstream dedupe sees the change.
/// Resolution tasks are cancelled and their late completions ignored on `stop()`, session
/// replacement, browser failure/cancellation, stream termination, or service disappearance.
internal final class BonjourDiscoveryCoordinator: @unchecked Sendable {
    private struct ActiveDiscovery {
        let token: UInt64
        let session: any BonjourBrowserSession
        let continuation: AsyncStream<DiscoveredTV>.Continuation
        var emittedByID: [String: DiscoveredTV]
        var servicesByID: [String: BonjourServiceResult]
        var resolvedByID: [String: BonjourResolvedEndpoint]
        var resolutionTasksByID: [String: Task<Void, Never>]
        var resolutionAttemptsByID: [String: UInt64]
        var attemptedResolutionIDs: Set<String>
    }

    private struct PendingResolutionStart {
        let id: String
        let service: BonjourServiceResult
        let attemptID: UInt64
        let token: UInt64
    }

    private let lock = NSLock()
    private let serviceType: String
    private let sessionFactory: BonjourBrowserSessionFactory
    private let endpointResolver: any BonjourEndpointResolving
    private var nextToken: UInt64 = 0
    private var nextResolutionAttempt: UInt64 = 0
    private var active: ActiveDiscovery?

    init(
        serviceType: String,
        sessionFactory: @escaping BonjourBrowserSessionFactory,
        endpointResolver: any BonjourEndpointResolving
    ) {
        self.serviceType = serviceType
        self.sessionFactory = sessionFactory
        self.endpointResolver = endpointResolver
    }

    /// Number of endpoint resolutions still in flight for the active discovery (0 when idle).
    var pendingResolutionCount: Int {
        lock.withLock { active?.resolutionAttemptsByID.count ?? 0 }
    }

    deinit {
        let current = lock.withLock { () -> ActiveDiscovery? in
            let current = active
            active = nil
            return current
        }
        cancel(current)
    }

    func discover() -> AsyncStream<DiscoveredTV> {
        let (stream, continuation) = AsyncStream<DiscoveredTV>.makeStream(bufferingPolicy: .unbounded)
        let session = sessionFactory(serviceType)

        let (token, previous): (UInt64, ActiveDiscovery?) = lock.withLock {
            nextToken &+= 1
            let token = nextToken
            let old = active
            active = ActiveDiscovery(
                token: token,
                session: session,
                continuation: continuation,
                emittedByID: [:],
                servicesByID: [:],
                resolvedByID: [:],
                resolutionTasksByID: [:],
                resolutionAttemptsByID: [:],
                attemptedResolutionIDs: []
            )
            return (token, old)
        }

        continuation.onTermination = { [weak self] _ in
            self?.finishActive(token: token)
        }

        // Only one discovery may be active: tear down any previous session and finish its stream first.
        cancel(previous)

        session.start(
            resultHandler: { [weak self] results in
                self?.handleResults(results, token: token)
            },
            stateHandler: { [weak self] state in
                self?.handleState(state, token: token)
            }
        )
        return stream
    }

    func stop() {
        let removed: ActiveDiscovery? = lock.withLock {
            let current = active
            active = nil
            nextToken &+= 1
            return current
        }
        cancel(removed)
    }

    private func cancel(_ discovery: ActiveDiscovery?) {
        guard let discovery else { return }
        discovery.session.cancel()
        for task in discovery.resolutionTasksByID.values {
            task.cancel()
        }
        discovery.continuation.finish()
    }

    private func handleResults(_ results: [BonjourServiceResult], token: UInt64) {
        var emissions: [DiscoveredTV] = []
        var emitter: AsyncStream<DiscoveredTV>.Continuation?
        var tasksToCancel: [Task<Void, Never>] = []
        var pendingStarts: [PendingResolutionStart] = []

        lock.withLock {
            guard var current = active, current.token == token else { return }

            var ordered: [(id: String, service: BonjourServiceResult)] = []
            ordered.reserveCapacity(results.count)
            var seen = Set<String>()
            seen.reserveCapacity(results.count)
            for result in results {
                let id = Self.identifier(for: result)
                if seen.insert(id).inserted {
                    ordered.append((id: id, service: result))
                }
            }
            let presentIDs = Set(ordered.map(\.id))

            for (id, task) in current.resolutionTasksByID where !presentIDs.contains(id) {
                tasksToCancel.append(task)
                current.resolutionTasksByID.removeValue(forKey: id)
            }
            current.resolutionAttemptsByID = current.resolutionAttemptsByID.filter { presentIDs.contains($0.key) }
            current.attemptedResolutionIDs.formIntersection(presentIDs)
            current.resolvedByID = current.resolvedByID.filter { presentIDs.contains($0.key) }
            current.servicesByID = Dictionary(uniqueKeysWithValues: ordered.map { ($0.id, $0.service) })

            var emittedByID: [String: DiscoveredTV] = [:]
            emittedByID.reserveCapacity(ordered.count)

            for (id, service) in ordered {
                let resolved = current.resolvedByID[id]
                let tv = DiscoveredTV(
                    id: id,
                    name: service.name,
                    host: resolved?.host,
                    port: resolved?.port
                )
                emittedByID[id] = tv
                if current.emittedByID[id] != tv {
                    emissions.append(tv)
                    emitter = current.continuation
                }
                if resolved == nil,
                   current.resolutionAttemptsByID[id] == nil,
                   !current.attemptedResolutionIDs.contains(id) {
                    nextResolutionAttempt &+= 1
                    let attemptID = nextResolutionAttempt
                    current.resolutionAttemptsByID[id] = attemptID
                    pendingStarts.append(PendingResolutionStart(
                        id: id,
                        service: service,
                        attemptID: attemptID,
                        token: token
                    ))
                }
            }

            // Services absent from this update are forgotten so a later reappearance emits again.
            current.emittedByID = emittedByID
            active = current
        }

        for task in tasksToCancel {
            task.cancel()
        }
        if let emitter {
            for tv in emissions {
                emitter.yield(tv)
            }
        }
        for start in pendingStarts {
            startResolutionTask(
                service: start.service,
                id: start.id,
                attemptID: start.attemptID,
                token: start.token
            )
        }
    }

    private func startResolutionTask(
        service: BonjourServiceResult,
        id: String,
        attemptID: UInt64,
        token: UInt64
    ) {
        let resolver = endpointResolver
        let task = Task { [weak self] in
            let endpoint = await resolver.resolveEndpoint(for: service)
            guard !Task.isCancelled else { return }
            self?.handleResolution(endpoint, id: id, attemptID: attemptID, token: token)
        }

        let isRegistered: Bool = lock.withLock {
            guard var current = active,
                  current.token == token,
                  current.resolutionAttemptsByID[id] == attemptID,
                  current.servicesByID[id] != nil else {
                return false
            }
            current.resolutionTasksByID[id] = task
            active = current
            return true
        }
        if !isRegistered {
            task.cancel()
        }
    }

    private func handleResolution(
        _ endpoint: BonjourResolvedEndpoint?,
        id: String,
        attemptID: UInt64,
        token: UInt64
    ) {
        var updatedTV: DiscoveredTV?
        var emitter: AsyncStream<DiscoveredTV>.Continuation?

        lock.withLock {
            guard var current = active, current.token == token else { return }
            guard current.resolutionAttemptsByID[id] == attemptID else { return }

            current.resolutionAttemptsByID.removeValue(forKey: id)
            current.resolutionTasksByID.removeValue(forKey: id)
            current.attemptedResolutionIDs.insert(id)

            if let service = current.servicesByID[id],
               let validEndpoint = Self.validatedEndpoint(endpoint) {
                current.resolvedByID[id] = validEndpoint
                let tv = DiscoveredTV(
                    id: id,
                    name: service.name,
                    host: validEndpoint.host,
                    port: validEndpoint.port
                )
                if current.emittedByID[id] != tv {
                    current.emittedByID[id] = tv
                    updatedTV = tv
                    emitter = current.continuation
                }
            }
            active = current
        }

        if let updatedTV {
            emitter?.yield(updatedTV)
        }
    }

    private func handleState(_ state: BonjourBrowserState, token: UInt64) {
        switch state {
        case .failed, .cancelled:
            finishActive(token: token)
        case .setup, .waiting, .ready:
            break
        }
    }

    private func finishActive(token: UInt64) {
        let removed: ActiveDiscovery? = lock.withLock {
            guard let current = active, current.token == token else { return nil }
            active = nil
            return current
        }
        cancel(removed)
    }

    private static func identifier(for service: BonjourServiceResult) -> String {
        "\(service.name).\(service.type).\(service.domain)"
    }

    /// Defensive re-validation of injected resolver output: only private/link-local IPv4
    /// literals and valid TCP ports are ever emitted as a host/port update.
    private static func validatedEndpoint(_ endpoint: BonjourResolvedEndpoint?) -> BonjourResolvedEndpoint? {
        guard let endpoint,
              IPAddressValidator.isPrivateOrLinkLocalIPv4(endpoint.host),
              (1...65535).contains(endpoint.port) else {
            return nil
        }
        return endpoint
    }
}

/// Optional best-effort Bonjour browser using `Network.framework` (`NWBrowser`).
/// Requires `NSLocalNetworkUsageDescription` and `NSBonjourServices` in `Info.plist`.
/// Manual RFC1918 IP entry remains the primary path on free Personal Team builds.
///
/// Only one discovery runs at a time: calling ``discover()`` cancels any previous session and
/// finishes its stream. Each service is emitted once per presence as a name-only entry
/// (deduplicated by stable id), followed by one updated entry with the same id when a private
/// or link-local IPv4 host/port is resolved. Resolution is best-effort and bounded; unresolved
/// services remain name-only. The stream finishes and the underlying session and pending
/// resolution tasks are cancelled on ``stop()``, browser failure, browser cancellation, or
/// stream termination.
public actor BonjourTVBrowser: TVDiscovering {
    private let coordinator: BonjourDiscoveryCoordinator

    public init(serviceType: String = "_webos._tcp") {
        self.coordinator = BonjourDiscoveryCoordinator(
            serviceType: serviceType,
            sessionFactory: { NWBrowserSession(serviceType: $0) },
            endpointResolver: NWBonjourEndpointResolver()
        )
    }

    internal init(
        serviceType: String = "_webos._tcp",
        sessionFactory: @escaping BonjourBrowserSessionFactory,
        endpointResolver: any BonjourEndpointResolving
    ) {
        self.coordinator = BonjourDiscoveryCoordinator(
            serviceType: serviceType,
            sessionFactory: sessionFactory,
            endpointResolver: endpointResolver
        )
    }

    nonisolated public func discover() -> AsyncStream<DiscoveredTV> {
        coordinator.discover()
    }

    public func stop() async {
        coordinator.stop()
    }

    /// Internal observability for deterministic tests: endpoint resolutions still in flight.
    internal var pendingResolutionCount: Int {
        coordinator.pendingResolutionCount
    }
}
