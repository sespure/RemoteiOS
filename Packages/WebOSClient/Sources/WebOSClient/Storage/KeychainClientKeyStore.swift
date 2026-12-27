// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Security

/// Builds deterministic Security.framework Keychain query dictionaries.
/// Extracted for unit testing without simulator Keychain entitlements.
public struct KeychainQueryBuilder: Sendable {
    public let service: String
    /// Optional shared Keychain access group (paid Apple Developer seam; always `nil` on Personal Team).
    public let accessGroup: String?

    public init(service: String = "com.example.remoteios.webos", accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    public func baseQuery(forAccount account: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if let accessGroup, !accessGroup.isEmpty {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    public func readQuery(forAccount account: String) -> [String: Any] {
        var query = baseQuery(forAccount: account)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        return query
    }

    public func addQuery(forAccount account: String, data: Data) -> [String: Any] {
        var query = baseQuery(forAccount: account)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return query
    }
}

/// Internal seam over the four `Security.framework` `SecItem*` calls used by `KeychainClientKeyStore`.
/// Enables exhaustive wrapper-contract tests without touching the real simulator or device Keychain.
protocol KeychainSecItemClient: Sendable {
    func add(_ query: CFDictionary) -> OSStatus
    func update(_ query: CFDictionary, attributesToUpdate: CFDictionary) -> OSStatus
    func copyMatching(_ query: CFDictionary) -> (status: OSStatus, result: CFTypeRef?)
    func delete(_ query: CFDictionary) -> OSStatus
}

/// Production implementation calling `Security.framework` directly.
struct SystemKeychainSecItemClient: KeychainSecItemClient {
    func add(_ query: CFDictionary) -> OSStatus {
        SecItemAdd(query, nil)
    }

    func update(_ query: CFDictionary, attributesToUpdate: CFDictionary) -> OSStatus {
        SecItemUpdate(query, attributesToUpdate)
    }

    func copyMatching(_ query: CFDictionary) -> (status: OSStatus, result: CFTypeRef?) {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query, &result)
        return (status, result)
    }

    func delete(_ query: CFDictionary) -> OSStatus {
        SecItemDelete(query)
    }
}

/// Device-only Keychain storage backed directly by `Security.framework`.
/// Never logs or prints secret values, and maps failures to status-only `WebOSError.keychainError`.
public final class KeychainClientKeyStore: KeychainStoring {
    public let queryBuilder: KeychainQueryBuilder
    private let secItemClient: any KeychainSecItemClient

    public init(
        service: String = "com.example.remoteios.webos",
        accessGroup: String? = nil
    ) {
        self.queryBuilder = KeychainQueryBuilder(service: service, accessGroup: accessGroup)
        self.secItemClient = SystemKeychainSecItemClient()
    }

    init(
        service: String = "com.example.remoteios.webos",
        accessGroup: String? = nil,
        secItemClient: any KeychainSecItemClient
    ) {
        self.queryBuilder = KeychainQueryBuilder(service: service, accessGroup: accessGroup)
        self.secItemClient = secItemClient
    }

    public func readString(forAccount account: String) throws -> String? {
        let query = queryBuilder.readQuery(forAccount: account) as CFDictionary
        let response = secItemClient.copyMatching(query)

        switch response.status {
        case errSecSuccess:
            guard let data = response.result as? Data,
                  let value = String(data: data, encoding: .utf8) else {
                throw WebOSError.keychainError(status: errSecDecode)
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            throw WebOSError.keychainError(status: response.status)
        }
    }

    public func saveString(_ value: String, forAccount account: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw WebOSError.keychainError(status: errSecParam)
        }

        let baseQuery = queryBuilder.baseQuery(forAccount: account) as CFDictionary
        let updateAttributes = Self.updateAttributes(for: data)
        let updateQuery = updateAttributes as CFDictionary

        let updateStatus = secItemClient.update(baseQuery, attributesToUpdate: updateQuery)
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw WebOSError.keychainError(status: updateStatus)
        }

        let addQuery = queryBuilder.addQuery(forAccount: account, data: data) as CFDictionary
        let addStatus = secItemClient.add(addQuery)
        if addStatus == errSecSuccess {
            return
        }
        guard addStatus == errSecDuplicateItem else {
            throw WebOSError.keychainError(status: addStatus)
        }

        // Another writer created the item between the update and add calls; retry the update once.
        let retryStatus = secItemClient.update(baseQuery, attributesToUpdate: updateQuery)
        guard retryStatus == errSecSuccess else {
            throw WebOSError.keychainError(status: retryStatus)
        }
    }

    public func deleteValue(forAccount account: String) throws {
        let query = queryBuilder.baseQuery(forAccount: account) as CFDictionary
        let status = secItemClient.delete(query)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw WebOSError.keychainError(status: status)
        }
    }

    private static func updateAttributes(for data: Data) -> [String: Any] {
        [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
    }
}
