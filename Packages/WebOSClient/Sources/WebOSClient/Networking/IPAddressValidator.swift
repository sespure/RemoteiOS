// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Strict local-network validator enforcing RFC1918 private or link-local IPv4 literals.
public enum IPAddressValidator {
    /// Parses a strict dotted-quad IPv4 literal (no whitespace, leading zeros, or hostnames).
    public static func parseIPv4Octets(_ host: String) -> (UInt8, UInt8, UInt8, UInt8)? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }

        var octets: [UInt8] = []
        octets.reserveCapacity(4)

        for part in parts {
            guard !part.isEmpty, part.count <= 3, part.allSatisfy({ $0.isASCII && $0.isNumber }) else {
                return nil
            }
            if part.count > 1 && part.first == "0" {
                return nil
            }
            guard let value = UInt8(part) else { return nil }
            octets.append(value)
        }
        return (octets[0], octets[1], octets[2], octets[3])
    }

    /// Returns `true` only for RFC1918 (`10/8`, `172.16/12`, `192.168/16`) or link-local (`169.254/16`).
    public static func isPrivateOrLinkLocalIPv4(_ host: String) -> Bool {
        guard let (a, b, _, _) = parseIPv4Octets(host) else { return false }
        if a == 10 { return true }
        if a == 172 && (16...31).contains(b) { return true }
        if a == 192 && b == 168 { return true }
        if a == 169 && b == 254 { return true }
        return false
    }

    /// Validates that `host` is a syntactically valid private or link-local IPv4 address.
    ///
    /// This is mask-agnostic and accepts every host suffix, including `.0` and `.255`.
    /// Use ``validateUnicastLocalIPv4(_:)`` when the address is used as a point-to-point
    /// unicast destination (for example Wake-on-LAN).
    public static func validateLocalIPv4(_ host: String) throws(WebOSError) -> String {
        guard parseIPv4Octets(host) != nil else {
            throw .invalidAddress(host)
        }
        guard isPrivateOrLinkLocalIPv4(host) else {
            throw .nonPrivateAddress(host)
        }
        return host
    }

    /// Validates a strict unicast local IPv4 target.
    ///
    /// Applies the same literal-syntax and RFC1918/link-local rules as
    /// ``validateLocalIPv4(_:)`` and additionally rejects addresses whose last octet is `0`
    /// or `255` (subnet network and directed-broadcast addresses). Because the destination
    /// subnet mask is unknown, this rule is intentionally mask-agnostic: every `.0` and
    /// `.255` suffix is treated as non-unicast and throws ``WebOSError/nonPrivateAddress(_:)``.
    public static func validateUnicastLocalIPv4(_ host: String) throws(WebOSError) -> String {
        let validated = try validateLocalIPv4(host)
        guard let (_, _, _, lastOctet) = parseIPv4Octets(validated),
              lastOctet != 0,
              lastOctet != 255 else {
            throw .nonPrivateAddress(host)
        }
        return validated
    }

    /// Validates a TCP/UDP port number (`1...65535`).
    public static func validatePort(_ port: Int) throws(WebOSError) -> Int {
        guard (1...65535).contains(port) else {
            throw .invalidPort(port)
        }
        return port
    }

    /// Parses a MAC address separated by `:` or `-` into exactly 6 bytes.
    public static func parseMACAddress(_ mac: String) throws(WebOSError) -> [UInt8] {
        let trimmed = mac.trimmingCharacters(in: .whitespacesAndNewlines)
        let separator: Character = trimmed.contains(":") ? ":" : "-"
        let parts = trimmed.split(separator: separator, omittingEmptySubsequences: false)
        guard parts.count == 6 else {
            throw .invalidMACAddress(mac)
        }

        var bytes: [UInt8] = []
        bytes.reserveCapacity(6)
        for part in parts {
            guard part.count == 2, let byte = UInt8(part, radix: 16) else {
                throw .invalidMACAddress(mac)
            }
            bytes.append(byte)
        }
        return bytes
    }
}
