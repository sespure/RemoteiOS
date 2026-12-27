// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Discovered TV entry emitted by optional local-network browsers (e.g. Bonjour).
public struct DiscoveredTV: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let host: String?
    public let port: Int?

    public init(id: String, name: String, host: String? = nil, port: Int? = nil) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
    }
}

/// Optional local discovery seam (manual IP entry remains primary on free Personal Team).
public protocol TVDiscovering: Sendable {
    func discover() -> AsyncStream<DiscoveredTV>
    func stop() async
}
