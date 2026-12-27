// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Testing
@testable import WebOSClient

@Suite("IPAddressValidator")
struct IPAddressValidatorTests {
    @Test(arguments: [
        "10.0.0.1",
        "10.255.255.254",
        "172.16.0.1",
        "172.31.255.255",
        "192.168.1.50",
        "169.254.10.20"
    ])
    func acceptsPrivateAndLinkLocalIPv4(address: String) throws {
        let validated = try IPAddressValidator.validateLocalIPv4(address)
        #expect(validated == address)
    }

    @Test(arguments: [
        "8.8.8.8",
        "1.1.1.1",
        "127.0.0.1",
        "172.15.255.255",
        "172.32.0.1",
        "192.169.0.1"
    ])
    func rejectsNonPrivateIPv4(address: String) {
        #expect(throws: WebOSError.nonPrivateAddress(address)) {
            _ = try IPAddressValidator.validateLocalIPv4(address)
        }
    }

    @Test(arguments: [
        "",
        "lg-tv.local",
        "192.168.1",
        "192.168.01.1",
        "999.168.1.1",
        " 192.168.1.1",
        "2001:db8::1"
    ])
    func rejectsMalformedAddresses(address: String) {
        #expect(throws: WebOSError.invalidAddress(address)) {
            _ = try IPAddressValidator.validateLocalIPv4(address)
        }
    }

    @Test func legacyLocalValidationRemainsMaskAgnosticForProfiles() throws {
        // Existing profile validation keeps its historical semantics for `.0`/`.255` suffixes.
        #expect(try IPAddressValidator.validateLocalIPv4("192.168.1.0") == "192.168.1.0")
        #expect(try IPAddressValidator.validateLocalIPv4("192.168.1.255") == "192.168.1.255")
        #expect(IPAddressValidator.isPrivateOrLinkLocalIPv4("192.168.1.255"))
    }

    @Test(arguments: [
        "192.168.1.42",
        "10.0.0.1",
        "10.255.255.254",
        "172.16.0.1",
        "172.31.255.254",
        "169.254.10.20"
    ])
    func strictUnicastValidationAcceptsHostAddresses(address: String) throws {
        #expect(try IPAddressValidator.validateUnicastLocalIPv4(address) == address)
    }

    @Test(arguments: [
        "192.168.1.0",
        "192.168.1.255",
        "10.0.0.255",
        "10.0.0.0",
        "172.16.0.0",
        "172.31.255.255",
        "169.254.0.255",
        "169.254.0.0",
        "255.255.255.255"
    ])
    func strictUnicastValidationRejectsNetworkAndBroadcastSuffixes(address: String) {
        #expect(throws: WebOSError.nonPrivateAddress(address)) {
            _ = try IPAddressValidator.validateUnicastLocalIPv4(address)
        }
    }

    @Test(arguments: ["8.8.8.8", "172.32.0.1", "192.169.0.1", "127.0.0.1"])
    func strictUnicastValidationRejectsNonPrivateIPv4(address: String) {
        #expect(throws: WebOSError.nonPrivateAddress(address)) {
            _ = try IPAddressValidator.validateUnicastLocalIPv4(address)
        }
    }

    @Test(arguments: ["", "tv.local", "192.168.1", "192.168.01.1", "2001:db8::1"])
    func strictUnicastValidationRejectsMalformedAddresses(address: String) {
        #expect(throws: WebOSError.invalidAddress(address)) {
            _ = try IPAddressValidator.validateUnicastLocalIPv4(address)
        }
    }

    @Test func validatesPorts() throws {
        #expect(try IPAddressValidator.validatePort(3000) == 3000)
        #expect(try IPAddressValidator.validatePort(3001) == 3001)
        #expect(throws: WebOSError.invalidPort(0)) {
            _ = try IPAddressValidator.validatePort(0)
        }
        #expect(throws: WebOSError.invalidPort(65536)) {
            _ = try IPAddressValidator.validatePort(65536)
        }
    }

    @Test func parsesMACAddresses() throws {
        #expect(try IPAddressValidator.parseMACAddress("AA:BB:CC:DD:EE:FF") == [0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF])
        #expect(try IPAddressValidator.parseMACAddress("00-11-22-33-44-55") == [0x00, 0x11, 0x22, 0x33, 0x44, 0x55])
        #expect(throws: WebOSError.invalidMACAddress("ZZ:BB:CC:DD:EE:FF")) {
            _ = try IPAddressValidator.parseMACAddress("ZZ:BB:CC:DD:EE:FF")
        }
        #expect(throws: WebOSError.invalidMACAddress("AA:BB:CC:DD:EE")) {
            _ = try IPAddressValidator.parseMACAddress("AA:BB:CC:DD:EE")
        }
    }
}
