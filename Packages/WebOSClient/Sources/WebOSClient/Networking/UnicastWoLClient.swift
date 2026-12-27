// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Network

/// Builds standard 102-byte Wake-on-LAN magic packets (`6 × 0xFF` + `16 × 6-byte MAC`).
public enum MagicPacketBuilder {
    public static let packetLength = 102
    public static let syncStreamByteCount = 6
    public static let macRepeatCount = 16

    public static func build(macAddress: String) throws(WebOSError) -> Data {
        let macBytes = try IPAddressValidator.parseMACAddress(macAddress)
        var bytes = [UInt8]()
        bytes.reserveCapacity(packetLength)
        bytes.append(contentsOf: repeatElement(UInt8(0xFF), count: syncStreamByteCount))
        for _ in 0..<macRepeatCount {
            bytes.append(contentsOf: macBytes)
        }
        return Data(bytes)
    }
}

/// Internal seam for sending a single UDP datagram so WoL retry logic is unit-testable.
public protocol UDPDatagramSending: Sendable {
    func send(data: Data, toHost host: String, port: UInt16) async throws
}

/// Production UDP sender backed by `Network.framework` (`NWConnection`).
/// Sends a single unicast datagram; no broadcast or multicast entitlement is required.
public struct NetworkUDPDatagramSender: UDPDatagramSending {
    public init() {}

    public func send(data: Data, toHost host: String, port: UInt16) async throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw WebOSError.invalidPort(Int(port))
        }
        let parameters = NWParameters.udp
        parameters.includePeerToPeer = false

        let endpointHost = NWEndpoint.Host(host)
        let connection = NWConnection(host: endpointHost, port: nwPort, using: parameters)
        let handle = UDPConnectionHandle(connection)
        let queue = DispatchQueue(label: "com.example.remoteios.wol")
        let box = ContinuationBox()

        connection.stateUpdateHandler = { [weak connection] state in
            switch state {
            case .ready:
                guard let connection else {
                    box.resume(throwing: WebOSError.wakeOnLANFailed(
                        underlying: "UDP connection was released before sending."
                    ))
                    return
                }
                connection.send(content: data, completion: .contentProcessed { error in
                    if let error {
                        box.resume(throwing: Self.mapNWError(error))
                    } else {
                        box.resume()
                    }
                })
            case .failed(let error), .waiting(let error):
                box.resume(throwing: Self.mapNWError(error))
            case .cancelled:
                box.resume(throwing: WebOSError.cancelled)
            default:
                break
            }
        }

        defer {
            handle.cancel()
            connection.stateUpdateHandler = nil
        }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                box.install(continuation)
                if Task.isCancelled {
                    handle.cancel()
                    box.resume(throwing: WebOSError.cancelled)
                    return
                }
                connection.start(queue: queue)
            }
        } onCancel: {
            handle.cancel()
            box.resume(throwing: WebOSError.cancelled)
        }
    }

    /// Maps `Network.framework` failures to the typed client error surface.
    ///
    /// Only explicit permission denials (`EPERM`/`EACCES`) indicate a Local Network
    /// permission problem. Reachability failures such as `ENETUNREACH` are transport
    /// failures and surface as ``WebOSError/wakeOnLANFailed(underlying:)``.
    static func mapNWError(_ error: NWError) -> WebOSError {
        if case .posix(let code) = error {
            switch code {
            case .EPERM, .EACCES:
                return .localNetworkPermissionDenied
            default:
                break
            }
        }
        return .wakeOnLANFailed(underlying: error.localizedDescription)
    }
}

/// `@unchecked Sendable` cancellation handle for a non-`Sendable` `NWConnection`
/// captured by the task cancellation handler.
private final class UDPConnectionHandle: @unchecked Sendable {
    private let connection: NWConnection
    private let lock = NSLock()
    private var isCancelled = false

    init(_ connection: NWConnection) {
        self.connection = connection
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
/// `NWConnection` callbacks. Completion may arrive before the continuation is installed
/// (for example when cancellation races with setup), so the result is buffered.
private final class ContinuationBox: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, any Error>?
    private var pendingResult: Result<Void, any Error>?
    private var isFinished = false

    func install(_ continuation: CheckedContinuation<Void, any Error>) {
        let immediate: (CheckedContinuation<Void, any Error>, Result<Void, any Error>)? = lock.withLock {
            if let pendingResult {
                return (continuation, pendingResult)
            }
            self.continuation = continuation
            return nil
        }
        if let immediate {
            immediate.0.resume(with: immediate.1)
        }
    }

    func resume() {
        finish(with: .success(()))
    }

    func resume(throwing error: any Error) {
        finish(with: .failure(error))
    }

    private func finish(with result: Result<Void, any Error>) {
        let pending: (CheckedContinuation<Void, any Error>, Result<Void, any Error>)? = lock.withLock {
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
            pending.0.resume(with: pending.1)
        }
    }
}

/// Unicast UDP port 9 Wake-on-LAN sender compatible with free Personal Team signing
/// (no multicast/broadcast entitlement required). Requires TV static IP + MAC address.
///
/// Retry policy is clamped to the SPEC 6.7 envelope:
/// - `retries` means the **total number of send attempts**, clamped to `2...3`
///   (`minAttempts...maxAttempts`, default `3`).
/// - `retryIntervalSeconds` is the spacing between attempts, clamped to `0.15...0.25`
///   seconds (`minRetryIntervalSeconds...maxRetryIntervalSeconds`, default `0.2s`).
public struct UnicastWoLClient: WakeOnLANSender {
    private let udpSender: any UDPDatagramSending
    private let sleeper: any TaskSleeper

    public static let defaultPort: UInt16 = 9
    /// Minimum total number of send attempts enforced by ``sendMagicPacket(macAddress:toStaticIP:port:retries:retryIntervalSeconds:)``.
    public static let minAttempts = 2
    /// Maximum total number of send attempts enforced by ``sendMagicPacket(macAddress:toStaticIP:port:retries:retryIntervalSeconds:)``.
    public static let maxAttempts = 3
    /// Default total number of send attempts. Named `defaultRetries` for API compatibility;
    /// the `retries` parameter counts total attempts, not retries after the first attempt.
    public static let defaultRetries = maxAttempts
    public static let minRetryIntervalSeconds = 0.15
    public static let maxRetryIntervalSeconds = 0.25
    public static let defaultRetryIntervalSeconds = 0.2

    public init(
        udpSender: any UDPDatagramSending = NetworkUDPDatagramSender(),
        sleeper: any TaskSleeper = ContinuousClockSleeper()
    ) {
        self.udpSender = udpSender
        self.sleeper = sleeper
    }

    /// Sends the 102-byte magic packet over unicast UDP (default port `9`).
    ///
    /// - Parameters:
    ///   - macAddress: Target MAC address separated by `:` or `-` (6 hex bytes).
    ///   - host: Target TV static IPv4 address; must be RFC1918 private or link-local
    ///     (`169.254.0.0/16`) and a strict unicast host address (last octet neither `0` nor `255`).
    ///   - port: Unicast UDP destination port (default `9`).
    ///   - retries: **Total send attempts**, clamped to `2...3` (`minAttempts...maxAttempts`).
    ///     The parameter name is retained for API compatibility; it does not mean attempts after the first.
    ///   - retryIntervalSeconds: Delay between consecutive attempts, clamped to `0.15...0.25` seconds.
    /// - Throws: Validation errors (`invalidAddress`, `nonPrivateAddress`, `invalidMACAddress`,
    ///   `invalidPort`) before any packet is sent, even if the task is already cancelled;
    ///   `localNetworkPermissionDenied` or `cancelled` immediately without further retries
    ///   (task or sleeper cancellation is normalized to ``WebOSError/cancelled``); otherwise the
    ///   final attempt's `WebOSError` (non-`WebOSError` failures are wrapped in
    ///   `wakeOnLANFailed(underlying:)`).
    public func sendMagicPacket(
        macAddress: String,
        toStaticIP host: String,
        port: UInt16 = defaultPort,
        retries: Int = defaultRetries,
        retryIntervalSeconds: Double = defaultRetryIntervalSeconds
    ) async throws {
        let validatedHost = try IPAddressValidator.validateUnicastLocalIPv4(host)
        let packet = try MagicPacketBuilder.build(macAddress: macAddress)
        _ = try IPAddressValidator.validatePort(Int(port))
        let attemptCount = Self.clampedAttemptCount(retries)
        let interval = Self.clampedRetryInterval(retryIntervalSeconds)

        var sentAtLeastOnce = false
        var lastError: WebOSError?

        for attempt in 1...attemptCount {
            if Task.isCancelled {
                throw WebOSError.cancelled
            }

            do {
                try await udpSender.send(data: packet, toHost: validatedHost, port: port)
                sentAtLeastOnce = true
            } catch is CancellationError {
                throw WebOSError.cancelled
            } catch let error as WebOSError {
                switch error {
                case .localNetworkPermissionDenied, .cancelled:
                    throw error
                default:
                    lastError = error
                }
            } catch {
                lastError = .wakeOnLANFailed(underlying: error.localizedDescription)
            }

            if Task.isCancelled {
                throw WebOSError.cancelled
            }

            if attempt < attemptCount {
                do {
                    try await sleeper.sleep(seconds: interval)
                } catch is CancellationError {
                    throw WebOSError.cancelled
                } catch let error as WebOSError where error == .cancelled {
                    throw error
                }
                if Task.isCancelled {
                    throw WebOSError.cancelled
                }
            }
        }

        if !sentAtLeastOnce, let lastError {
            throw lastError
        }
        if !sentAtLeastOnce {
            throw WebOSError.wakeOnLANFailed(underlying: "No Wake-on-LAN send attempt completed.")
        }
    }

    static func clampedAttemptCount(_ retries: Int) -> Int {
        min(max(retries, minAttempts), maxAttempts)
    }

    static func clampedRetryInterval(_ seconds: Double) -> Double {
        guard seconds.isFinite else { return defaultRetryIntervalSeconds }
        return min(max(seconds, minRetryIntervalSeconds), maxRetryIntervalSeconds)
    }
}
