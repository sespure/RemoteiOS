// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Sends Wake-on-LAN magic packets via unicast UDP port 9 (Personal Team safe).
///
/// - `retries` is the **total number of send attempts** (not additional attempts after the first).
///   Implementations clamp it to the SPEC 6.7 envelope of `2...3` attempts (default `3`).
/// - `retryIntervalSeconds` is the delay between consecutive attempts, clamped to
///   `150...250ms` (default `200ms`).
public protocol WakeOnLANSender: Sendable {
    func sendMagicPacket(
        macAddress: String,
        toStaticIP host: String,
        port: UInt16,
        retries: Int,
        retryIntervalSeconds: Double
    ) async throws
}
