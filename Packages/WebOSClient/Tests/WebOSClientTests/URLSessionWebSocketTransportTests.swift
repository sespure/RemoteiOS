// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Darwin
import Foundation
import Testing
@testable import WebOSClient

@Suite("URLSessionWebSocketTransport Validation")
struct URLSessionWebSocketTransportValidationTests {
    @Test func validatesSecureAndPlaintextEndpointsWithoutNetworking() throws {
        let secure = try URLSessionWebSocketTransport.validateEndpoint(
            url: URL(string: "wss://192.168.1.42:3001")!,
            allowedLocalHost: "192.168.1.42"
        )
        #expect(secure == URLSessionWebSocketTransport.ValidatedEndpoint(
            host: "192.168.1.42",
            port: 3001,
            isSecure: true
        ))

        let plaintext = try URLSessionWebSocketTransport.validateEndpoint(
            url: URL(string: "ws://192.168.1.42:3000")!,
            allowedLocalHost: "192.168.1.42"
        )
        #expect(plaintext == URLSessionWebSocketTransport.ValidatedEndpoint(
            host: "192.168.1.42",
            port: 3000,
            isSecure: false
        ))

        let defaultSecure = try URLSessionWebSocketTransport.validateEndpoint(
            url: URL(string: "wss://10.0.0.5")!,
            allowedLocalHost: "10.0.0.5"
        )
        #expect(defaultSecure.port == 443)
        #expect(defaultSecure.isSecure)

        let defaultPlaintext = try URLSessionWebSocketTransport.validateEndpoint(
            url: URL(string: "ws://169.254.10.20")!,
            allowedLocalHost: "169.254.10.20"
        )
        #expect(defaultPlaintext.port == 80)
        #expect(!defaultPlaintext.isSecure)
    }

    @Test(arguments: [
        "http://192.168.1.42:3001",
        "https://192.168.1.42:3001",
        "ftp://192.168.1.42:3001"
    ])
    func connectRejectsNonWebSocketSchemes(rawURL: String) async {
        let transport = URLSessionWebSocketTransport(keychain: InMemoryKeychainStore())
        let url = URL(string: rawURL)!
        await #expect(throws: WebOSError.invalidAddress(rawURL)) {
            try await transport.connect(to: url, allowedLocalHost: "192.168.1.42")
        }
    }

    @Test func connectRejectsHostMismatch() async {
        let transport = URLSessionWebSocketTransport(keychain: InMemoryKeychainStore())
        let url = URL(string: "wss://192.168.1.99:3001")!
        await #expect(throws: WebOSError.tlsValidationFailed(reason: "URL host does not match allowed TV host")) {
            try await transport.connect(to: url, allowedLocalHost: "192.168.1.42")
        }
    }

    @Test(arguments: ["8.8.8.8", "127.0.0.1", "172.32.0.1", "192.169.0.1"])
    func connectRejectsNonPrivateAllowedHost(host: String) async {
        let transport = URLSessionWebSocketTransport(keychain: InMemoryKeychainStore())
        let url = URL(string: "wss://\(host):3001")!
        await #expect(throws: WebOSError.nonPrivateAddress(host)) {
            try await transport.connect(to: url, allowedLocalHost: host)
        }
    }

    @Test func connectRejectsHostnameAllowedHost() async {
        let transport = URLSessionWebSocketTransport(keychain: InMemoryKeychainStore())
        let url = URL(string: "wss://tv.local:3001")!
        await #expect(throws: WebOSError.invalidAddress("tv.local")) {
            try await transport.connect(to: url, allowedLocalHost: "tv.local")
        }
    }

    @Test func connectRejectsInvalidPort() async throws {
        var components = URLComponents()
        components.scheme = "wss"
        components.host = "192.168.1.42"
        components.port = 0
        let url = try #require(components.url)

        let transport = URLSessionWebSocketTransport(keychain: InMemoryKeychainStore())
        await #expect(throws: WebOSError.invalidPort(0)) {
            try await transport.connect(to: url, allowedLocalHost: "192.168.1.42")
        }
    }

    @Test func connectRejectsMissingURLHost() async {
        let transport = URLSessionWebSocketTransport(keychain: InMemoryKeychainStore())
        let url = URL(string: "ws:///socket")!
        await #expect(throws: WebOSError.invalidAddress(url.absoluteString)) {
            try await transport.connect(to: url, allowedLocalHost: "192.168.1.42")
        }
    }

    @Test func methodsRequireConnectedTransport() async {
        let transport = URLSessionWebSocketTransport()
        await #expect(throws: WebOSError.notConnected) {
            try await transport.ping()
        }
        await #expect(throws: WebOSError.notConnected) {
            try await transport.send("frame")
        }
        await #expect(throws: WebOSError.notConnected) {
            _ = try await transport.receive()
        }
        await transport.disconnect()
    }
}

@Suite("URLSessionWebSocketTransport Error Mapping")
struct URLSessionWebSocketTransportErrorMappingTests {
    @Test func mapsURLErrorCancellationAndCancellationErrorToCancelled() {
        let cancelled = NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)
        #expect(URLSessionWebSocketTransport.mapTransportError(cancelled) == .cancelled)
        #expect(URLSessionWebSocketTransport.mapTransportError(CancellationError()) == .cancelled)
        #expect(URLSessionWebSocketTransport.mapTransportError(WebOSError.cancelled) == .cancelled)
    }

    @Test func mapsUntrustedCertificateToTLSValidationFailure() {
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorServerCertificateUntrusted)
        #expect(
            URLSessionWebSocketTransport.mapTransportError(error)
                == .tlsValidationFailed(reason: error.localizedDescription)
        )
    }

    @Test func mapsPOSIXEPERMToLocalNetworkPermissionDenied() {
        let eperm = NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))
        #expect(URLSessionWebSocketTransport.mapTransportError(eperm) == .localNetworkPermissionDenied)

        let legacyDenied = NSError(domain: NSPOSIXErrorDomain, code: 50)
        #expect(URLSessionWebSocketTransport.mapTransportError(legacyDenied) == .localNetworkPermissionDenied)
    }

    @Test func mapsConnectionLostToDisconnected() {
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorNetworkConnectionLost)
        #expect(URLSessionWebSocketTransport.mapTransportError(error) == .disconnected)
    }

    @Test func mapsGenericErrorToConnectionFailed() {
        let error = NSError(
            domain: "TransportTestDomain",
            code: 7,
            userInfo: [NSLocalizedDescriptionKey: "boom"]
        )
        #expect(URLSessionWebSocketTransport.mapTransportError(error) == .connectionFailed(underlying: "boom"))
    }

    @Test func mapsRejectedTLSReasonBeforeGenericError() {
        let error = NSError(domain: "TransportTestDomain", code: 7)
        let mapped = URLSessionWebSocketTransport.mapTransportError(
            error,
            lastRejectedTLSReason: "TV certificate fingerprint changed"
        )
        #expect(mapped == .tlsValidationFailed(reason: "TV certificate fingerprint changed"))
    }
}

@Suite("TLS Pin Reset")
struct TLSPinResetTests {
    @Test func clearPinnedFingerprintDeletesOnlyRequestedHost() async throws {
        let keychain = InMemoryKeychainStore()
        let transport = URLSessionWebSocketTransport(keychain: keychain)
        let hostAccount = TLSPinning.pinAccount(host: "192.168.1.42")
        let otherAccount = TLSPinning.pinAccount(host: "10.0.0.7")
        try keychain.saveString("aabbccdd", forAccount: hostAccount)
        try keychain.saveString("keep-me", forAccount: otherAccount)

        try await transport.clearPinnedFingerprint(forHost: "192.168.1.42")

        #expect(try keychain.readString(forAccount: hostAccount) == nil)
        #expect(try keychain.readString(forAccount: otherAccount) == "keep-me")
    }

    @Test func clearPinnedFingerprintUsesCustomPrefix() async throws {
        let keychain = InMemoryKeychainStore()
        let transport = URLSessionWebSocketTransport(keychain: keychain, pinAccountPrefix: "custom-pin|")
        let account = TLSPinning.pinAccount(prefix: "custom-pin|", host: "192.168.1.42")
        try keychain.saveString("aabbccdd", forAccount: account)

        try await transport.clearPinnedFingerprint(forHost: "192.168.1.42")

        #expect(try keychain.readString(forAccount: account) == nil)
    }

    @Test func clearPinnedFingerprintRejectsNonPrivateHostWithoutDeleting() async throws {
        let keychain = InMemoryKeychainStore()
        let transport = URLSessionWebSocketTransport(keychain: keychain)
        let account = TLSPinning.pinAccount(host: "8.8.8.8")
        try keychain.saveString("aabbccdd", forAccount: account)

        await #expect(throws: WebOSError.nonPrivateAddress("8.8.8.8")) {
            try await transport.clearPinnedFingerprint(forHost: "8.8.8.8")
        }
        #expect(try keychain.readString(forAccount: account) == "aabbccdd")
    }

    @Test func clearPinnedFingerprintIsNoOpWithoutKeychain() async throws {
        let transport = URLSessionWebSocketTransport()
        try await transport.clearPinnedFingerprint(forHost: "192.168.1.42")
    }
}
