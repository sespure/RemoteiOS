// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Abstraction over per-TV Keychain persistence for `client-key` and optional TLS fingerprints.
public protocol KeychainStoring: Sendable {
    func readString(forAccount account: String) throws -> String?
    func saveString(_ value: String, forAccount account: String) throws
    func deleteValue(forAccount account: String) throws
}
