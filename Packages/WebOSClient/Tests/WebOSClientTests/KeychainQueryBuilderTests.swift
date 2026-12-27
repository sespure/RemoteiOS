// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import Security
import Testing
@testable import WebOSClient

@Suite("KeychainQueryBuilder")
struct KeychainQueryBuilderTests {
    @Test func personalTeamOmitsAccessGroupAndUsesDeviceOnlyAfterFirstUnlock() {
        let builder = KeychainQueryBuilder(service: "com.example.remoteios.webos", accessGroup: nil)
        let add = builder.addQuery(forAccount: "id|192.168.1.42", data: Data("secret".utf8))

        #expect(add[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(add[kSecAttrService as String] as? String == "com.example.remoteios.webos")
        #expect(add[kSecAttrAccount as String] as? String == "id|192.168.1.42")
        #expect(add[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        #expect(add[kSecAttrAccessGroup as String] == nil)
    }

    @Test func paidTeamSeamIncludesAccessGroup() {
        let builder = KeychainQueryBuilder(service: "com.example.remoteios.webos", accessGroup: "TEAMID.com.example.shared")
        let read = builder.readQuery(forAccount: "id|192.168.1.42")
        #expect(read[kSecAttrAccessGroup as String] as? String == "TEAMID.com.example.shared")
        #expect(read[kSecReturnData as String] as? Bool == true)
    }

    @Test(arguments: [nil, ""] as [String?])
    func omitsAccessGroupAcrossAllQueriesWhenNilOrEmpty(accessGroup: String?) {
        let builder = KeychainQueryBuilder(service: "com.example.remoteios.webos", accessGroup: accessGroup)
        let base = builder.baseQuery(forAccount: "id|192.168.1.42")
        let read = builder.readQuery(forAccount: "id|192.168.1.42")
        let add = builder.addQuery(forAccount: "id|192.168.1.42", data: Data("secret".utf8))

        for query in [base, read, add] {
            #expect(query[kSecAttrAccessGroup as String] == nil)
        }
    }

    @Test func scopesAllQueriesByServiceAccountAndAccessGroup() {
        let builder = KeychainQueryBuilder(
            service: "com.example.remoteios.webos",
            accessGroup: "TEAMID.com.example.shared"
        )
        let account = "A1B2C3D4-0000-0000-0000-000000000001|192.168.1.42"
        let base = builder.baseQuery(forAccount: account)
        let read = builder.readQuery(forAccount: account)
        let add = builder.addQuery(forAccount: account, data: Data("secret".utf8))

        for query in [base, read, add] {
            #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
            #expect(query[kSecAttrService as String] as? String == "com.example.remoteios.webos")
            #expect(query[kSecAttrAccount as String] as? String == account)
            #expect(query[kSecAttrAccessGroup as String] as? String == "TEAMID.com.example.shared")
        }

        #expect(Set(base.keys) == [
            kSecClass as String,
            kSecAttrService as String,
            kSecAttrAccount as String,
            kSecAttrAccessGroup as String
        ])
        #expect(read[kSecReturnData as String] as? Bool == true)
        #expect(read[kSecMatchLimit as String] as? String == kSecMatchLimitOne as String)
        #expect(add[kSecValueData as String] as? Data == Data("secret".utf8))
        #expect(add[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }

    @Test func defaultServiceIsDeviceScopedWebOSIdentifier() {
        let builder = KeychainQueryBuilder()
        #expect(builder.service == "com.example.remoteios.webos")
        #expect(builder.accessGroup == nil)
    }
}
