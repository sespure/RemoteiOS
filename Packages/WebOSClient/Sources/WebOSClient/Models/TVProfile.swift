// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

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

    public static let defaultTLSPort = 3001
    public static let defaultPlaintextPort = 3000

    public init(
        id: UUID = UUID(),
        name: String,
        host: String,
        port: Int = defaultTLSPort,
        useTLS: Bool = true,
        macAddress: String? = nil,
        lastConnectedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.useTLS = useTLS
        self.macAddress = macAddress
        self.lastConnectedAt = lastConnectedAt
    }

    /// WebSocket endpoint URL derived from the profile's host, port, and TLS preference.
    public var webSocketURL: URL? {
        var components = URLComponents()
        components.scheme = useTLS ? "wss" : "ws"
        components.host = host
        components.port = port
        return components.url
    }

    /// Scoped Keychain account identifier (never contains secret material).
    public var keychainAccount: String {
        "\(id.uuidString)|\(host)"
    }
}
