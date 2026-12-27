// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Testing
@testable import WebOSClient

@Suite("LocalTLSTrustEvaluator")
struct LocalTLSTrustTests {
    @Test func rejectsHostMismatch() {
        let decision = LocalTLSTrustEvaluator.evaluate(
            challengeHost: "192.168.1.99",
            allowedLocalHost: "192.168.1.42",
            leafSHA256Fingerprint: "abcd",
            pinnedSHA256Fingerprint: nil,
            enableTOFUPinning: true
        )
        guard case .reject = decision else {
            Issue.record("Expected rejection for mismatched host")
            return
        }
    }

    @Test(arguments: ["8.8.8.8", "127.0.0.1", "tv.local"])
    func rejectsNonPrivateHostEvenIfAllowedMatches(host: String) {
        let decision = LocalTLSTrustEvaluator.evaluate(
            challengeHost: host,
            allowedLocalHost: host,
            leafSHA256Fingerprint: "abcd",
            pinnedSHA256Fingerprint: nil,
            enableTOFUPinning: false
        )
        guard case .reject = decision else {
            Issue.record("Expected rejection for non-private host \(host)")
            return
        }
    }

    @Test func tofuPinsFirstUseAcceptsMatchAndRejectsMismatch() {
        let first = LocalTLSTrustEvaluator.evaluate(
            challengeHost: "192.168.1.42",
            allowedLocalHost: "192.168.1.42",
            leafSHA256Fingerprint: "aabbccdd",
            pinnedSHA256Fingerprint: nil,
            enableTOFUPinning: true
        )
        #expect(first == .accept(shouldPinFingerprint: "aabbccdd"))

        let match = LocalTLSTrustEvaluator.evaluate(
            challengeHost: "192.168.1.42",
            allowedLocalHost: "192.168.1.42",
            leafSHA256Fingerprint: "AABBCCDD",
            pinnedSHA256Fingerprint: "aabbccdd",
            enableTOFUPinning: true
        )
        #expect(match == .accept(shouldPinFingerprint: nil))

        let mismatch = LocalTLSTrustEvaluator.evaluate(
            challengeHost: "192.168.1.42",
            allowedLocalHost: "192.168.1.42",
            leafSHA256Fingerprint: "deadbeef",
            pinnedSHA256Fingerprint: "aabbccdd",
            enableTOFUPinning: true
        )
        guard case .reject = mismatch else {
            Issue.record("Expected rejection on changed certificate fingerprint")
            return
        }
    }

    @Test func computesLowercaseSHA256Hex() {
        let digest = LocalTLSTrustEvaluator.sha256Hex(of: Data("abc".utf8))
        #expect(digest == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test func createsPlaintextFallbackProfile() {
        let tls = TVProfile(name: "OLED", host: "192.168.1.42", port: 3001, useTLS: true, macAddress: "AA:BB:CC:DD:EE:FF")
        let fallback = tls.fallbackPlaintextProfile()
        #expect(fallback.id == tls.id)
        #expect(fallback.useTLS == false)
        #expect(fallback.port == 3000)
        #expect(fallback.webSocketURL?.absoluteString == "ws://192.168.1.42:3000")
    }

    @Test func derivesDefaultAndCustomPinAccounts() {
        #expect(TLSPinning.pinAccount(host: "192.168.1.42") == "tls-pin|192.168.1.42")
        #expect(TLSPinning.pinAccount(prefix: "custom|", host: "10.0.0.5") == "custom|10.0.0.5")
    }

    @Test func delegatePinsFirstUseAcceptsMatchAndRejectsChangedFingerprint() throws {
        let keychain = InMemoryKeychainStore()
        let account = TLSPinning.pinAccount(host: "192.168.1.42")
        let delegate = LocalTLSDelegate(
            allowedLocalHost: "192.168.1.42",
            pinAccount: account,
            keychain: keychain,
            enableTOFUPinning: true
        )

        let first = delegate.evaluateTrust(challengeHost: "192.168.1.42", leafSHA256Fingerprint: "aabbccdd")
        #expect(first == .accept(shouldPinFingerprint: "aabbccdd"))
        #expect(try keychain.readString(forAccount: account) == "aabbccdd")

        let matching = delegate.evaluateTrust(challengeHost: "192.168.1.42", leafSHA256Fingerprint: "AABBCCDD")
        #expect(matching == .accept(shouldPinFingerprint: nil))
        #expect(try keychain.readString(forAccount: account) == "aabbccdd")

        let changed = delegate.evaluateTrust(challengeHost: "192.168.1.42", leafSHA256Fingerprint: "deadbeef")
        #expect(
            changed == .reject(
                reason: "TV certificate fingerprint changed; reset trust in TV Manager to re-pair"
            )
        )
        #expect(try keychain.readString(forAccount: account) == "aabbccdd")
    }

    @Test func delegateRejectsHostMismatchWithoutPinning() throws {
        let keychain = InMemoryKeychainStore()
        let account = TLSPinning.pinAccount(host: "192.168.1.42")
        let delegate = LocalTLSDelegate(
            allowedLocalHost: "192.168.1.42",
            pinAccount: account,
            keychain: keychain,
            enableTOFUPinning: true
        )

        let decision = delegate.evaluateTrust(challengeHost: "192.168.1.43", leafSHA256Fingerprint: "aabbccdd")
        #expect(decision == .reject(reason: "Certificate host does not match selected TV host"))
        #expect(try keychain.readString(forAccount: account) == nil)
    }

    @Test func delegateAcceptsWithoutPinningWhenTOFUDisabledOrKeychainMissing() throws {
        let keychain = InMemoryKeychainStore()
        let account = TLSPinning.pinAccount(host: "192.168.1.42")
        let disabled = LocalTLSDelegate(
            allowedLocalHost: "192.168.1.42",
            pinAccount: account,
            keychain: keychain,
            enableTOFUPinning: false
        )
        #expect(
            disabled.evaluateTrust(challengeHost: "192.168.1.42", leafSHA256Fingerprint: "aabbccdd")
                == .accept(shouldPinFingerprint: nil)
        )
        #expect(try keychain.readString(forAccount: account) == nil)

        let noKeychain = LocalTLSDelegate(
            allowedLocalHost: "192.168.1.42",
            pinAccount: account,
            keychain: nil,
            enableTOFUPinning: true
        )
        #expect(
            noKeychain.evaluateTrust(challengeHost: "192.168.1.42", leafSHA256Fingerprint: "aabbccdd")
                == .accept(shouldPinFingerprint: nil)
        )
    }

    @Test func delegateRejectsWhenPinReadOrWriteFails() {
        let readFailure = LocalTLSDelegate(
            allowedLocalHost: "192.168.1.42",
            pinAccount: "tls-pin|192.168.1.42",
            keychain: FailingKeychainStore(mode: .read),
            enableTOFUPinning: true
        )
        #expect(
            readFailure.evaluateTrust(challengeHost: "192.168.1.42", leafSHA256Fingerprint: "aabbccdd")
                == .reject(reason: "Unable to read pinned certificate fingerprint from Keychain")
        )

        let writeFailure = LocalTLSDelegate(
            allowedLocalHost: "192.168.1.42",
            pinAccount: "tls-pin|192.168.1.42",
            keychain: FailingKeychainStore(mode: .write),
            enableTOFUPinning: true
        )
        #expect(
            writeFailure.evaluateTrust(challengeHost: "192.168.1.42", leafSHA256Fingerprint: "aabbccdd")
                == .reject(reason: "Unable to store pinned certificate fingerprint in Keychain")
        )
    }
}

private struct FailingKeychainStore: KeychainStoring, Sendable {
    enum FailureMode: Sendable {
        case read
        case write
    }

    let mode: FailureMode

    func readString(forAccount account: String) throws -> String? {
        switch mode {
        case .read:
            throw WebOSError.keychainError(status: -1)
        case .write:
            return nil
        }
    }

    func saveString(_ value: String, forAccount account: String) throws {
        switch mode {
        case .read:
            break
        case .write:
            throw WebOSError.keychainError(status: -1)
        }
    }

    func deleteValue(forAccount account: String) throws {
        throw WebOSError.keychainError(status: -1)
    }
}
