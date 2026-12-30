// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Privacy-safe snapshot of connection and session diagnostics for TV Manager.
///
/// The snapshot is intentionally limited to non-secret metadata. It never
/// carries `client-key`, raw SSAP payloads, or unredacted underlying error
/// strings, so it can be rendered, copied, or exported safely.
public struct DiagnosticsSnapshot: Sendable, Equatable {
    public let endpointHost: String?
    public let endpointPort: Int?
    public let scheme: String?
    public let connectionState: ConnectionState
    public let lastErrorCode: String?
    public let latencyMilliseconds: Int?
    public let reconnectAttempt: Int?
    public let certificateFingerprint: String?

    public init(
        endpointHost: String? = nil,
        endpointPort: Int? = nil,
        scheme: String? = nil,
        connectionState: ConnectionState = .disconnected,
        lastErrorCode: String? = nil,
        latencyMilliseconds: Int? = nil,
        reconnectAttempt: Int? = nil,
        certificateFingerprint: String? = nil
    ) {
        self.endpointHost = endpointHost
        self.endpointPort = endpointPort
        self.scheme = scheme
        self.connectionState = connectionState
        self.lastErrorCode = lastErrorCode
        self.latencyMilliseconds = latencyMilliseconds
        self.reconnectAttempt = reconnectAttempt
        self.certificateFingerprint = certificateFingerprint
    }

    /// Stable, non-localized text export for support and debugging.
    /// Never includes `client-key` or other secret material.
    public var exportedText: String {
        let endpoint: String
        if let endpointHost, let endpointPort {
            endpoint = "\(endpointHost):\(endpointPort)"
        } else if let endpointHost {
            endpoint = endpointHost
        } else {
            endpoint = "none"
        }

        let lines = [
            "endpoint: \(endpoint)",
            "scheme: \(scheme ?? "none")",
            "connectionState: \(Self.stateCode(connectionState))",
            "lastErrorCode: \(lastErrorCode ?? "none")",
            "latencyMs: \(latencyMilliseconds.map(String.init) ?? "n/a")",
            "reconnectAttempt: \(reconnectAttempt.map(String.init) ?? "none")",
            "certificateSHA256: \(certificateFingerprint ?? "none")"
        ]
        return lines.joined(separator: "\n")
    }

    /// Stable, non-localized connection state code used in diagnostics exports.
    public static func stateCode(_ state: ConnectionState) -> String {
        switch state {
        case .disconnected:
            return "disconnected"
        case .connecting:
            return "connecting"
        case .pairingPromptWaiting:
            return "pairingPromptWaiting"
        case .connected:
            return "connected"
        case .reconnecting(let attempt, _):
            return "reconnecting(attempt: \(attempt))"
        case .failed(let error):
            return "failed(\(error.diagnosticCode))"
        }
    }
}

extension WebOSError {
    /// Stable, privacy-safe diagnostic code. Never includes `client-key`,
    /// raw user input, or arbitrary underlying error descriptions.
    public var diagnosticCode: String {
        switch self {
        case .invalidAddress:
            return "invalidAddress"
        case .nonPrivateAddress:
            return "nonPrivateAddress"
        case .invalidPort:
            return "invalidPort"
        case .invalidMACAddress:
            return "invalidMACAddress"
        case .localNetworkPermissionDenied:
            return "localNetworkPermissionDenied"
        case .connectionFailed:
            return "connectionFailed"
        case .tlsValidationFailed:
            return "tlsValidationFailed"
        case .pairingRejected:
            return "pairingRejected"
        case .pairingTimedOut:
            return "pairingTimedOut"
        case .clientKeyExpired:
            return "clientKeyExpired"
        case .requestTimedOut:
            return "requestTimedOut"
        case .tvError(let code, _):
            return code.map { "tvError(\($0))" } ?? "tvError"
        case .authorizationRequired(let code, _):
            return code.map { "authorizationRequired(\($0))" } ?? "authorizationRequired"
        case .malformedMessage:
            return "malformedMessage"
        case .pointerSocketUnavailable:
            return "pointerSocketUnavailable"
        case .unsupportedOnModel:
            return "unsupportedOnModel"
        case .wakeOnLANFailed:
            return "wakeOnLANFailed"
        case .keychainError(let status):
            return "keychainError(\(status))"
        case .notConnected:
            return "notConnected"
        case .disconnected:
            return "disconnected"
        case .cancelled:
            return "cancelled"
        }
    }
}
