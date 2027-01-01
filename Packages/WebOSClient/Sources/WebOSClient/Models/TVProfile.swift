// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation

/// Persisted configuration for a paired or pending LG webOS TV.
public struct TVProfile: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: UUID
    public var name: String
    public var host: String
    public var port: Int
    public var useTLS: Bool
    public var macAddress: String?
    public var lastConnectedAt: Date?
    /// Keeps the app's SSAP session eligible for standby/deep-sleep power transitions.
    /// Network standby support is TV-model dependent and may require WoL as a fallback.
    public var alwaysReady: Bool

    public static let defaultTLSPort = 3001
    public static let defaultPlaintextPort = 3000

    public init(
        id: UUID = UUID(),
        name: String,
        host: String,
        port: Int = defaultTLSPort,
        useTLS: Bool = true,
        macAddress: String? = nil,
        lastConnectedAt: Date? = nil,
        alwaysReady: Bool = false
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.useTLS = useTLS
        self.macAddress = macAddress
        self.lastConnectedAt = lastConnectedAt
        self.alwaysReady = alwaysReady
    }

    /// WebSocket endpoint URL derived from the profile's host, port, and TLS preference.
    public var webSocketURL: URL? {
        var components = URLComponents()
        components.scheme = useTLS ? "wss" : "ws"
        components.host = host
        components.port = port
        return components.url
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case host
        case port
        case useTLS
        case macAddress
        case lastConnectedAt
        case alwaysReady
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        host = try container.decode(String.self, forKey: .host)
        port = try container.decode(Int.self, forKey: .port)
        useTLS = try container.decode(Bool.self, forKey: .useTLS)
        macAddress = try container.decodeIfPresent(String.self, forKey: .macAddress)
        lastConnectedAt = try container.decodeIfPresent(Date.self, forKey: .lastConnectedAt)
        alwaysReady = try container.decodeIfPresent(Bool.self, forKey: .alwaysReady) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(host, forKey: .host)
        try container.encode(port, forKey: .port)
        try container.encode(useTLS, forKey: .useTLS)
        try container.encodeIfPresent(macAddress, forKey: .macAddress)
        try container.encodeIfPresent(lastConnectedAt, forKey: .lastConnectedAt)
        try container.encode(alwaysReady, forKey: .alwaysReady)
    }

    /// Scoped Keychain account identifier (never contains secret material).
    public var keychainAccount: String {
        "\(id.uuidString)|\(host)"
    }
}
