// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Darwin
import Foundation

/// `URLSessionWebSocketTask`-backed transport enforcing `LocalTLSDelegate` for `wss://`
/// and cleanly supporting `ws://` (port 3000) fallback on the local network.
public actor URLSessionWebSocketTransport: WebSocketTransport {
    /// Validated connection target derived from a WebSocket URL and allowed TV host.
    struct ValidatedEndpoint: Sendable, Equatable {
        let host: String
        let port: Int
        let isSecure: Bool
    }

    private let keychain: (any KeychainStoring)?
    private let pinAccountPrefix: String
    private let enableTOFUPinning: Bool

    private var session: URLSession?
    private var task: URLSessionWebSocketTask?
    private var tlsDelegate: LocalTLSDelegate?

    public init(
        keychain: (any KeychainStoring)? = nil,
        pinAccountPrefix: String = TLSPinning.defaultAccountPrefix,
        enableTOFUPinning: Bool = true
    ) {
        self.keychain = keychain
        self.pinAccountPrefix = pinAccountPrefix
        self.enableTOFUPinning = enableTOFUPinning
    }

    /// Test seam confirming a transport was constructed with TOFU Keychain access.
    var isTOFUPinningKeychainConfigured: Bool {
        keychain != nil
    }

    /// Validates the URL scheme, port, allowed TV host, and exact host match without opening a network connection.
    static func validateEndpoint(url: URL, allowedLocalHost: String) throws(WebOSError) -> ValidatedEndpoint {
        guard let rawScheme = url.scheme?.lowercased(), rawScheme == "ws" || rawScheme == "wss" else {
            throw .invalidAddress(url.absoluteString)
        }

        let isSecure = rawScheme == "wss"
        let port = url.port ?? (isSecure ? 443 : 80)
        _ = try IPAddressValidator.validatePort(port)

        let validatedHost = try IPAddressValidator.validateLocalIPv4(allowedLocalHost)
        guard let urlHost = url.host, !urlHost.isEmpty else {
            throw .invalidAddress(url.absoluteString)
        }
        guard urlHost == validatedHost else {
            throw .tlsValidationFailed(reason: "URL host does not match allowed TV host")
        }

        return ValidatedEndpoint(host: validatedHost, port: port, isSecure: isSecure)
    }

    public func connect(to url: URL, allowedLocalHost: String) async throws {
        let endpoint = try Self.validateEndpoint(url: url, allowedLocalHost: allowedLocalHost)
        await disconnect()

        let delegate = LocalTLSDelegate(
            allowedLocalHost: endpoint.host,
            pinAccount: TLSPinning.pinAccount(prefix: pinAccountPrefix, host: endpoint.host),
            keychain: keychain,
            enableTOFUPinning: enableTOFUPinning
        )
        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData

        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        let task = session.webSocketTask(with: url)

        self.tlsDelegate = delegate
        self.session = session
        self.task = task

        task.resume()
    }

    public func send(_ text: String) async throws {
        guard let task else {
            throw WebOSError.notConnected
        }
        do {
            try await task.send(.string(text))
        } catch let error as WebOSError {
            throw error
        } catch {
            throw mapTransportError(error)
        }
    }

    public func receive() async throws -> String {
        guard let task else {
            throw WebOSError.notConnected
        }
        do {
            let message = try await task.receive()
            switch message {
            case .string(let text):
                return text
            case .data(let data):
                guard let text = String(data: data, encoding: .utf8) else {
                    throw WebOSError.malformedMessage("Received non-UTF-8 binary WebSocket frame")
                }
                return text
            @unknown default:
                throw WebOSError.malformedMessage("Received unknown WebSocket frame type")
            }
        } catch let error as WebOSError {
            throw error
        } catch {
            throw mapTransportError(error)
        }
    }

    public func ping() async throws {
        guard let task else {
            throw WebOSError.notConnected
        }

        let delegate = tlsDelegate
        let state = PingContinuationState()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                guard state.setContinuation(continuation) else {
                    return
                }
                task.sendPing { error in
                    if let error {
                        state.resume(throwing: Self.mapTransportError(
                            error,
                            lastRejectedTLSReason: delegate?.lastRejectedReason
                        ))
                    } else {
                        state.resume()
                    }
                }
            }
        } onCancel: {
            state.cancel()
        }
    }

    public func disconnect() async {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
        tlsDelegate = nil
    }

    /// Removes the stored TOFU certificate fingerprint for a validated TV host.
    public func clearPinnedFingerprint(forHost host: String) throws {
        let validatedHost = try IPAddressValidator.validateLocalIPv4(host)
        guard let keychain else { return }

        let account = TLSPinning.pinAccount(prefix: pinAccountPrefix, host: validatedHost)
        do {
            try keychain.deleteValue(forAccount: account)
        } catch let error as WebOSError {
            throw error
        } catch {
            throw WebOSError.keychainError(status: -1)
        }
    }

    /// Maps `URLSession`/POSIX errors into the typed `WebOSError` surface.
    static func mapTransportError(_ error: any Error, lastRejectedTLSReason: String? = nil) -> WebOSError {
        if let webOSError = error as? WebOSError {
            return webOSError
        }
        if error is CancellationError {
            return .cancelled
        }
        if let reason = lastRejectedTLSReason, !reason.isEmpty {
            return .tlsValidationFailed(reason: reason)
        }

        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorCancelled:
                return .cancelled
            case NSURLErrorServerCertificateUntrusted,
                 NSURLErrorSecureConnectionFailed,
                 NSURLErrorServerCertificateHasBadDate,
                 NSURLErrorServerCertificateNotYetValid:
                return .tlsValidationFailed(reason: nsError.localizedDescription)
            case NSURLErrorNetworkConnectionLost, NSURLErrorNotConnectedToInternet:
                return .disconnected
            default:
                break
            }
        }
        if nsError.domain == NSPOSIXErrorDomain && (nsError.code == Int(EPERM) || nsError.code == 50) {
            return .localNetworkPermissionDenied
        }
        return .connectionFailed(underlying: error.localizedDescription)
    }

    private func mapTransportError(_ error: any Error) -> WebOSError {
        Self.mapTransportError(error, lastRejectedTLSReason: tlsDelegate?.lastRejectedReason)
    }
}

/// Resumes a ping continuation at most once across URLSession callbacks and task cancellation.
private final class PingContinuationState: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, any Error>?
    private var result: Result<Void, any Error>?
    private var isCancelled = false

    /// Stores the continuation and returns `false` if it was already resumed by cancellation.
    func setContinuation(_ continuation: CheckedContinuation<Void, any Error>) -> Bool {
        let immediate: Result<Void, any Error>? = lock.withLock {
            if let result {
                return result
            }
            if isCancelled {
                let cancellation = Result<Void, any Error>.failure(CancellationError())
                result = cancellation
                return cancellation
            }
            self.continuation = continuation
            return nil
        }
        if let immediate {
            continuation.resume(with: immediate)
            return false
        }
        return true
    }

    func resume() {
        finish(.success(()))
    }

    func resume(throwing error: any Error) {
        finish(.failure(error))
    }

    func cancel() {
        let pending: CheckedContinuation<Void, any Error>? = lock.withLock {
            isCancelled = true
            guard result == nil else { return nil }
            result = .failure(CancellationError())
            let current = continuation
            continuation = nil
            return current
        }
        pending?.resume(throwing: CancellationError())
    }

    private func finish(_ newResult: Result<Void, any Error>) {
        let pending: CheckedContinuation<Void, any Error>? = lock.withLock {
            guard result == nil else { return nil }
            result = newResult
            let current = continuation
            continuation = nil
            return current
        }
        pending?.resume(with: newResult)
    }
}

public extension TVProfile {
    /// Returns a plaintext `ws://` fallback profile on port `3000` for legacy webOS firmware.
    func fallbackPlaintextProfile(port: Int = TVProfile.defaultPlaintextPort) -> TVProfile {
        TVProfile(
            id: id,
            name: name,
            host: host,
            port: port,
            useTLS: false,
            macAddress: macAddress,
            lastConnectedAt: lastConnectedAt
        )
    }
}
