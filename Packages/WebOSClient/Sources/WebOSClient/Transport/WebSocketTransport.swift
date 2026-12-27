// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Abstraction over a text-frame WebSocket connection for TV-free testing.
public protocol WebSocketTransport: Sendable {
    func connect(to url: URL, allowedLocalHost: String) async throws
    func send(_ text: String) async throws
    func receive() async throws -> String
    func ping() async throws
    func disconnect() async
}
