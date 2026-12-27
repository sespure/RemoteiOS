// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import CryptoKit
import Foundation
import Security

/// Outcome of evaluating a server certificate against RemoteiOS's strict LAN trust rule.
public enum TLSTrustDecision: Sendable, Equatable {
    case accept(shouldPinFingerprint: String?)
    case reject(reason: String)
}

/// Shared Keychain account derivation for optional Trust-On-First-Use certificate pinning.
public enum TLSPinning {
    public static let defaultAccountPrefix = "tls-pin|"

    public static func pinAccount(prefix: String = defaultAccountPrefix, host: String) -> String {
        "\(prefix)\(host)"
    }
}

/// Pure, unit-testable evaluator enforcing exact-host private/link-local IPv4 matching
/// and optional Trust-On-First-Use (TOFU) leaf certificate SHA-256 pinning.
public enum LocalTLSTrustEvaluator {
    public static func evaluate(
        challengeHost: String,
        allowedLocalHost: String,
        leafSHA256Fingerprint: String?,
        pinnedSHA256Fingerprint: String?,
        enableTOFUPinning: Bool
    ) -> TLSTrustDecision {
        guard challengeHost == allowedLocalHost else {
            return .reject(reason: "Certificate host does not match selected TV host")
        }
        guard IPAddressValidator.isPrivateOrLinkLocalIPv4(challengeHost) else {
            return .reject(reason: "Host is not a private or link-local IPv4 address")
        }

        guard enableTOFUPinning else {
            return .accept(shouldPinFingerprint: nil)
        }

        guard let leaf = leafSHA256Fingerprint, !leaf.isEmpty else {
            return .reject(reason: "Missing leaf certificate for fingerprint verification")
        }

        if let pinned = pinnedSHA256Fingerprint, !pinned.isEmpty {
            if pinned.caseInsensitiveCompare(leaf) == .orderedSame {
                return .accept(shouldPinFingerprint: nil)
            }
            return .reject(reason: "TV certificate fingerprint changed; reset trust in TV Manager to re-pair")
        }

        return .accept(shouldPinFingerprint: leaf)
    }

    /// Computes lowercase hex SHA-256 fingerprint of raw DER certificate bytes.
    public static func sha256Hex(of derData: Data) -> String {
        SHA256.hash(data: derData)
            .map { String(format: "%02x", $0) }
            .joined()
    }

    /// Extracts the leaf certificate's SHA-256 hex fingerprint from a `SecTrust`.
    public static func leafFingerprint(from serverTrust: SecTrust) -> String? {
        guard let chain = SecTrustCopyCertificateChain(serverTrust) as? [SecCertificate],
              let leaf = chain.first else {
            return nil
        }
        let derData = SecCertificateCopyData(leaf) as Data
        return sha256Hex(of: derData)
    }
}

/// `URLSessionDelegate` allowing self-signed certificates strictly for the selected TV's local IPv4.
public final class LocalTLSDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let allowedLocalHost: String
    private let pinAccount: String
    private let keychain: (any KeychainStoring)?
    private let enableTOFUPinning: Bool

    private var _lastRejectedReason: String?
    public var lastRejectedReason: String? {
        lock.withLock { _lastRejectedReason }
    }

    public init(
        allowedLocalHost: String,
        pinAccount: String = "",
        keychain: (any KeychainStoring)? = nil,
        enableTOFUPinning: Bool = true
    ) {
        self.allowedLocalHost = allowedLocalHost
        self.pinAccount = pinAccount
        self.keychain = keychain
        self.enableTOFUPinning = enableTOFUPinning
    }

    public func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = space.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let leafFingerprint = LocalTLSTrustEvaluator.leafFingerprint(from: serverTrust)
        let decision = evaluateTrust(challengeHost: space.host, leafSHA256Fingerprint: leafFingerprint)

        switch decision {
        case .accept:
            lock.withLock { _lastRejectedReason = nil }
            completionHandler(.useCredential, URLCredential(trust: serverTrust))

        case .reject(let reason):
            lock.withLock { _lastRejectedReason = reason }
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }

    /// Evaluates trust and performs TOFU pin reads/writes without requiring a live `SecTrust`.
    func evaluateTrust(challengeHost: String, leafSHA256Fingerprint: String?) -> TLSTrustDecision {
        let pinningEnabled = enableTOFUPinning && keychain != nil && !pinAccount.isEmpty
        guard pinningEnabled else {
            return LocalTLSTrustEvaluator.evaluate(
                challengeHost: challengeHost,
                allowedLocalHost: allowedLocalHost,
                leafSHA256Fingerprint: leafSHA256Fingerprint,
                pinnedSHA256Fingerprint: nil,
                enableTOFUPinning: false
            )
        }

        let pinnedFingerprint: String?
        do {
            pinnedFingerprint = try keychain?.readString(forAccount: pinAccount)
        } catch {
            return .reject(reason: "Unable to read pinned certificate fingerprint from Keychain")
        }

        let decision = LocalTLSTrustEvaluator.evaluate(
            challengeHost: challengeHost,
            allowedLocalHost: allowedLocalHost,
            leafSHA256Fingerprint: leafSHA256Fingerprint,
            pinnedSHA256Fingerprint: pinnedFingerprint,
            enableTOFUPinning: true
        )

        if case .accept(let fingerprintToPin?) = decision {
            do {
                try keychain?.saveString(fingerprintToPin, forAccount: pinAccount)
            } catch {
                return .reject(reason: "Unable to store pinned certificate fingerprint in Keychain")
            }
        }

        return decision
    }
}
