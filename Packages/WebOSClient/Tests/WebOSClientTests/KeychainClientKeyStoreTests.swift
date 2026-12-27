// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Security
import Testing
@testable import WebOSClient

private let testService = "com.example.remoteios.webos"
private let testAccount = "A1B2C3D4-0000-0000-0000-000000000001|192.168.1.42"

/// Deterministic in-memory implementation of the internal `SecItem*` seam.
private final class FakeKeychainSecItemClient: KeychainSecItemClient, @unchecked Sendable {
    private let lock = NSLock()

    private var addStatusQueue: [OSStatus] = []
    private var updateStatusQueue: [OSStatus] = []
    private var deleteStatusQueue: [OSStatus] = []
    private var copyResponseQueue: [(status: OSStatus, result: CFTypeRef?)] = []

    private var holdoverAddStatus: OSStatus = errSecSuccess
    private var holdoverUpdateStatus: OSStatus = errSecItemNotFound
    private var holdoverDeleteStatus: OSStatus = errSecSuccess
    private var holdoverCopyResponse: (status: OSStatus, result: CFTypeRef?) = (errSecItemNotFound, nil)

    private var addQueriesStorage: [[String: Any]] = []
    private var updateCallsStorage: [(query: [String: Any], attributes: [String: Any])] = []
    private var copyQueriesStorage: [[String: Any]] = []
    private var deleteQueriesStorage: [[String: Any]] = []
    private var callLogStorage: [String] = []

    func enqueueAdd(_ status: OSStatus) {
        lock.withLock { addStatusQueue.append(status) }
    }

    func enqueueUpdate(_ status: OSStatus) {
        lock.withLock { updateStatusQueue.append(status) }
    }

    func enqueueDelete(_ status: OSStatus) {
        lock.withLock { deleteStatusQueue.append(status) }
    }

    func enqueueCopy(status: OSStatus, result: CFTypeRef? = nil) {
        lock.withLock { copyResponseQueue.append((status: status, result: result)) }
    }

    var addQueries: [[String: Any]] {
        lock.withLock { addQueriesStorage }
    }

    var updateCalls: [(query: [String: Any], attributes: [String: Any])] {
        lock.withLock { updateCallsStorage }
    }

    var copyQueries: [[String: Any]] {
        lock.withLock { copyQueriesStorage }
    }

    var deleteQueries: [[String: Any]] {
        lock.withLock { deleteQueriesStorage }
    }

    var callLog: [String] {
        lock.withLock { callLogStorage }
    }

    func add(_ query: CFDictionary) -> OSStatus {
        lock.withLock {
            callLogStorage.append("add")
            addQueriesStorage.append(Self.dictionary(from: query))
            return addStatusQueue.isEmpty ? holdoverAddStatus : addStatusQueue.removeFirst()
        }
    }

    func update(_ query: CFDictionary, attributesToUpdate: CFDictionary) -> OSStatus {
        lock.withLock {
            callLogStorage.append("update")
            updateCallsStorage.append((
                query: Self.dictionary(from: query),
                attributes: Self.dictionary(from: attributesToUpdate)
            ))
            return updateStatusQueue.isEmpty ? holdoverUpdateStatus : updateStatusQueue.removeFirst()
        }
    }

    func copyMatching(_ query: CFDictionary) -> (status: OSStatus, result: CFTypeRef?) {
        lock.withLock {
            callLogStorage.append("copyMatching")
            copyQueriesStorage.append(Self.dictionary(from: query))
            return copyResponseQueue.isEmpty ? holdoverCopyResponse : copyResponseQueue.removeFirst()
        }
    }

    func delete(_ query: CFDictionary) -> OSStatus {
        lock.withLock {
            callLogStorage.append("delete")
            deleteQueriesStorage.append(Self.dictionary(from: query))
            return deleteStatusQueue.isEmpty ? holdoverDeleteStatus : deleteStatusQueue.removeFirst()
        }
    }

    private static func dictionary(from cfDictionary: CFDictionary) -> [String: Any] {
        let nsDictionary = cfDictionary as NSDictionary
        var result: [String: Any] = [:]
        for (key, value) in nsDictionary {
            if let key = key as? String {
                result[key] = value
            }
        }
        return result
    }
}

private func makeStore(
    accessGroup: String? = nil,
    client: FakeKeychainSecItemClient
) -> KeychainClientKeyStore {
    KeychainClientKeyStore(service: testService, accessGroup: accessGroup, secItemClient: client)
}

private func utf8Data(_ string: String) -> CFTypeRef {
    Data(string.utf8) as CFData
}

@Suite("KeychainClientKeyStore")
struct KeychainClientKeyStoreTests {
    @Test func publicInitPreservesServiceAndAccessGroupSeam() {
        let personal = KeychainClientKeyStore()
        #expect(personal.queryBuilder.service == "com.example.remoteios.webos")
        #expect(personal.queryBuilder.accessGroup == nil)

        let paid = KeychainClientKeyStore(service: "com.example.custom", accessGroup: "TEAMID.com.example.shared")
        #expect(paid.queryBuilder.service == "com.example.custom")
        #expect(paid.queryBuilder.accessGroup == "TEAMID.com.example.shared")
    }

    @Test func readMissingReturnsNil() throws {
        let client = FakeKeychainSecItemClient()
        let store = makeStore(client: client)

        let value = try store.readString(forAccount: testAccount)

        #expect(value == nil)
        #expect(client.callLog == ["copyMatching"])
        let query = try #require(client.copyQueries.first)
        #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(query[kSecAttrService as String] as? String == testService)
        #expect(query[kSecAttrAccount as String] as? String == testAccount)
        #expect(query[kSecReturnData as String] as? Bool == true)
        #expect(query[kSecMatchLimit as String] as? String == kSecMatchLimitOne as String)
        #expect(query[kSecAttrAccessGroup as String] == nil)
        #expect(query[kSecValueData as String] == nil)
    }

    @Test func readSuccessReturnsUTF8String() throws {
        let client = FakeKeychainSecItemClient()
        client.enqueueCopy(status: errSecSuccess, result: utf8Data("tv-token-fixture-123"))
        let store = makeStore(client: client)

        let value = try store.readString(forAccount: testAccount)

        #expect(value == "tv-token-fixture-123")
    }

    @Test func readNonUTF8DataThrowsKeychainError() {
        let client = FakeKeychainSecItemClient()
        client.enqueueCopy(status: errSecSuccess, result: Data([0xFF, 0xFE, 0xFD]) as CFData)
        let store = makeStore(client: client)

        #expect(throws: WebOSError.keychainError(status: errSecDecode)) {
            _ = try store.readString(forAccount: testAccount)
        }
    }

    @Test func readNonDataResultThrowsKeychainError() {
        let client = FakeKeychainSecItemClient()
        client.enqueueCopy(status: errSecSuccess, result: "not-data" as CFString)
        let store = makeStore(client: client)

        #expect(throws: WebOSError.keychainError(status: errSecDecode)) {
            _ = try store.readString(forAccount: testAccount)
        }
    }

    @Test func readFailureStatusThrowsKeychainError() {
        let client = FakeKeychainSecItemClient()
        client.enqueueCopy(status: errSecInteractionNotAllowed, result: nil)
        let store = makeStore(client: client)

        #expect(throws: WebOSError.keychainError(status: errSecInteractionNotAllowed)) {
            _ = try store.readString(forAccount: testAccount)
        }
    }

    @Test func saveWhenMissingAddsWithExactDeviceOnlyQuery() throws {
        let client = FakeKeychainSecItemClient()
        let store = makeStore(client: client)
        let secret = "fixture-secret-0001"

        try store.saveString(secret, forAccount: testAccount)

        #expect(client.callLog == ["update", "add"])
        #expect(client.updateCalls.count == 1)
        let update = try #require(client.updateCalls.first)
        #expect(Set(update.query.keys) == [
            kSecClass as String,
            kSecAttrService as String,
            kSecAttrAccount as String
        ])
        #expect(update.query[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(update.query[kSecAttrService as String] as? String == testService)
        #expect(update.query[kSecAttrAccount as String] as? String == testAccount)
        #expect(update.query[kSecAttrAccessGroup as String] == nil)
        #expect(Set(update.attributes.keys) == [
            kSecValueData as String,
            kSecAttrAccessible as String
        ])
        #expect(update.attributes[kSecValueData as String] as? Data == Data(secret.utf8))
        #expect(update.attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)

        #expect(client.addQueries.count == 1)
        let add = try #require(client.addQueries.first)
        #expect(Set(add.keys) == [
            kSecClass as String,
            kSecAttrService as String,
            kSecAttrAccount as String,
            kSecValueData as String,
            kSecAttrAccessible as String
        ])
        #expect(add[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(add[kSecAttrService as String] as? String == testService)
        #expect(add[kSecAttrAccount as String] as? String == testAccount)
        #expect(add[kSecAttrAccessGroup as String] == nil)
        #expect(add[kSecValueData as String] as? Data == Data(secret.utf8))
        #expect(add[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }

    @Test func saveWhenExistingUpdatesWithoutAdding() throws {
        let client = FakeKeychainSecItemClient()
        client.enqueueUpdate(errSecSuccess)
        let store = makeStore(client: client)

        try store.saveString("existing-secret", forAccount: testAccount)

        #expect(client.callLog == ["update"])
        #expect(client.addQueries.isEmpty)
        let update = try #require(client.updateCalls.first)
        #expect(update.query[kSecAttrService as String] as? String == testService)
        #expect(update.query[kSecAttrAccount as String] as? String == testAccount)
        #expect(update.query[kSecAttrAccessGroup as String] == nil)
        #expect(update.attributes[kSecValueData as String] as? Data == Data("existing-secret".utf8))
        #expect(update.attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }

    @Test func saveRetriesUpdateOnceAfterDuplicateItemRace() throws {
        let client = FakeKeychainSecItemClient()
        client.enqueueUpdate(errSecItemNotFound)
        client.enqueueAdd(errSecDuplicateItem)
        client.enqueueUpdate(errSecSuccess)
        let store = makeStore(client: client)

        try store.saveString("raced-secret", forAccount: testAccount)

        #expect(client.callLog == ["update", "add", "update"])
        #expect(client.addQueries.count == 1)
        #expect(client.updateCalls.count == 2)
        for update in client.updateCalls {
            #expect(update.query[kSecAttrService as String] as? String == testService)
            #expect(update.query[kSecAttrAccount as String] as? String == testAccount)
            #expect(update.attributes[kSecValueData as String] as? Data == Data("raced-secret".utf8))
            #expect(update.attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        }
    }

    @Test func saveThrowsWhenDuplicateRetryUpdateFails() {
        let client = FakeKeychainSecItemClient()
        client.enqueueUpdate(errSecItemNotFound)
        client.enqueueAdd(errSecDuplicateItem)
        client.enqueueUpdate(errSecInteractionNotAllowed)
        let store = makeStore(client: client)

        #expect(throws: WebOSError.keychainError(status: errSecInteractionNotAllowed)) {
            try store.saveString("raced-secret", forAccount: testAccount)
        }
        #expect(client.callLog == ["update", "add", "update"])
    }

    @Test func saveThrowsAddFailureWithoutRetryingUpdate() {
        let client = FakeKeychainSecItemClient()
        client.enqueueUpdate(errSecItemNotFound)
        client.enqueueAdd(errSecInteractionNotAllowed)
        let store = makeStore(client: client)

        #expect(throws: WebOSError.keychainError(status: errSecInteractionNotAllowed)) {
            try store.saveString("secret", forAccount: testAccount)
        }
        #expect(client.callLog == ["update", "add"])
        #expect(client.updateCalls.count == 1)
    }

    @Test func saveThrowsUpdateFailureWithoutAdding() {
        let client = FakeKeychainSecItemClient()
        client.enqueueUpdate(errSecInteractionNotAllowed)
        let store = makeStore(client: client)

        #expect(throws: WebOSError.keychainError(status: errSecInteractionNotAllowed)) {
            try store.saveString("secret", forAccount: testAccount)
        }
        #expect(client.callLog == ["update"])
        #expect(client.addQueries.isEmpty)
    }

    @Test func deleteSucceedsForSuccessAndNotFound() throws {
        let client = FakeKeychainSecItemClient()
        client.enqueueDelete(errSecSuccess)
        client.enqueueDelete(errSecItemNotFound)
        let store = makeStore(client: client)

        try store.deleteValue(forAccount: testAccount)
        try store.deleteValue(forAccount: testAccount)

        #expect(client.callLog == ["delete", "delete"])
        #expect(client.deleteQueries.count == 2)
        for query in client.deleteQueries {
            #expect(Set(query.keys) == [
                kSecClass as String,
                kSecAttrService as String,
                kSecAttrAccount as String
            ])
            #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
            #expect(query[kSecAttrService as String] as? String == testService)
            #expect(query[kSecAttrAccount as String] as? String == testAccount)
            #expect(query[kSecAttrAccessGroup as String] == nil)
            #expect(query[kSecValueData as String] == nil)
            #expect(query[kSecAttrAccessible as String] == nil)
        }
    }

    @Test func deleteFailureStatusThrowsKeychainError() {
        let client = FakeKeychainSecItemClient()
        client.enqueueDelete(errSecInteractionNotAllowed)
        let store = makeStore(client: client)

        #expect(throws: WebOSError.keychainError(status: errSecInteractionNotAllowed)) {
            try store.deleteValue(forAccount: testAccount)
        }
    }

    @Test func accessGroupAppearsInAllQueriesWhenSet() throws {
        let client = FakeKeychainSecItemClient()
        client.enqueueUpdate(errSecItemNotFound)
        client.enqueueAdd(errSecSuccess)
        client.enqueueCopy(status: errSecSuccess, result: utf8Data("value"))
        client.enqueueDelete(errSecSuccess)
        let group = "TEAMID.com.example.remoteios.shared"
        let store = makeStore(accessGroup: group, client: client)

        try store.saveString("value", forAccount: testAccount)
        _ = try store.readString(forAccount: testAccount)
        try store.deleteValue(forAccount: testAccount)

        let updateQuery = try #require(client.updateCalls.first?.query)
        let addQuery = try #require(client.addQueries.first)
        let copyQuery = try #require(client.copyQueries.first)
        let deleteQuery = try #require(client.deleteQueries.first)

        for query in [updateQuery, addQuery, copyQuery, deleteQuery] {
            #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
            #expect(query[kSecAttrService as String] as? String == testService)
            #expect(query[kSecAttrAccount as String] as? String == testAccount)
            #expect(query[kSecAttrAccessGroup as String] as? String == group)
        }

        let updateAttributes = try #require(client.updateCalls.first?.attributes)
        #expect(updateAttributes[kSecAttrAccessGroup as String] == nil)
    }

    @Test(arguments: [nil, ""] as [String?])
    func accessGroupOmittedFromAllQueriesWhenNilOrEmpty(accessGroup: String?) throws {
        let client = FakeKeychainSecItemClient()
        client.enqueueUpdate(errSecItemNotFound)
        client.enqueueAdd(errSecSuccess)
        client.enqueueCopy(status: errSecSuccess, result: utf8Data("value"))
        client.enqueueDelete(errSecSuccess)
        let store = makeStore(accessGroup: accessGroup, client: client)

        try store.saveString("value", forAccount: testAccount)
        _ = try store.readString(forAccount: testAccount)
        try store.deleteValue(forAccount: testAccount)

        var queries: [[String: Any]] = [
            try #require(client.updateCalls.first?.query),
            try #require(client.addQueries.first),
            try #require(client.copyQueries.first),
            try #require(client.deleteQueries.first),
            try #require(client.updateCalls.first?.attributes)
        ]
        queries.append(contentsOf: client.addQueries)
        queries.append(contentsOf: client.copyQueries)
        queries.append(contentsOf: client.deleteQueries)

        for query in queries {
            #expect(query[kSecAttrAccessGroup as String] == nil)
        }
    }

    @Test func keychainErrorsNeverContainSecretValues() {
        let secret = "fixture-secret-9f8e7d"
        let client = FakeKeychainSecItemClient()
        client.enqueueUpdate(errSecItemNotFound)
        client.enqueueAdd(errSecInteractionNotAllowed)
        let store = makeStore(client: client)

        do {
            try store.saveString(secret, forAccount: testAccount)
            Issue.record("Expected saveString to throw")
        } catch {
            #expect(error as? WebOSError == .keychainError(status: errSecInteractionNotAllowed))
            let described = String(describing: error)
            let debug = String(reflecting: error)
            let interpolated = "\(error)"
            #expect(!described.contains(secret))
            #expect(!debug.contains(secret))
            #expect(!interpolated.contains(secret))
            #expect(!described.contains("fixture-secret"))
        }
    }

    @Test func duplicateRetryErrorNeverContainsSecretValue() {
        let secret = "fixture-secret-112233"
        let client = FakeKeychainSecItemClient()
        client.enqueueUpdate(errSecItemNotFound)
        client.enqueueAdd(errSecDuplicateItem)
        client.enqueueUpdate(errSecInteractionNotAllowed)
        let store = makeStore(client: client)

        do {
            try store.saveString(secret, forAccount: testAccount)
            Issue.record("Expected saveString to throw")
        } catch {
            #expect(error as? WebOSError == .keychainError(status: errSecInteractionNotAllowed))
            #expect(!String(describing: error).contains(secret))
            #expect(!String(reflecting: error).contains(secret))
        }
    }
}
