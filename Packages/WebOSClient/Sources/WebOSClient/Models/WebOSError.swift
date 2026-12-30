// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Typed, `Sendable` error surface for `WebOSClient` operations.
/// Never includes secret values such as `client-key`.
public enum WebOSError: Error, Sendable, Equatable {
    case invalidAddress(String)
    case nonPrivateAddress(String)
    case invalidPort(Int)
    case invalidMACAddress(String)
    case localNetworkPermissionDenied
    case connectionFailed(underlying: String)
    case tlsValidationFailed(reason: String)
    case pairingRejected
    case pairingTimedOut
    case clientKeyExpired
    case requestTimedOut(uri: String)
    case tvError(code: Int?, message: String)
    /// A TV rejected a settings request with an authorization response. The original
    /// code/message are retained for diagnosis; the saved client key is not changed.
    case authorizationRequired(code: Int?, message: String)
    case malformedMessage(String)
    case pointerSocketUnavailable
    case unsupportedOnModel(command: String)
    case wakeOnLANFailed(underlying: String)
    case keychainError(status: Int32)
    case notConnected
    case disconnected
    case cancelled

    /// Indicates whether automatic reconnection can reasonably recover from this error.
    public var isRetryable: Bool {
        switch self {
        case .connectionFailed, .disconnected, .requestTimedOut:
            return true
        case .invalidAddress, .nonPrivateAddress, .invalidPort, .invalidMACAddress,
             .localNetworkPermissionDenied, .tlsValidationFailed, .pairingRejected,
             .pairingTimedOut, .clientKeyExpired, .tvError, .authorizationRequired, .malformedMessage,
             .pointerSocketUnavailable, .unsupportedOnModel, .wakeOnLANFailed,
             .keychainError, .notConnected, .cancelled:
            return false
        }
    }
}
