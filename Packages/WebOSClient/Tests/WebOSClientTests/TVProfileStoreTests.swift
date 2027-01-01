// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation
import Testing
@testable import WebOSClient

private final class InMemoryKeyValueStore: KeyValueDataStore, @unchecked Sendable {
    private let lock = NSLock()
    private var dataMap: [String: Data] = [:]
    private var stringMap: [String: String] = [:]

    func data(forKey key: String) -> Data? { lock.withLock { dataMap[key] } }
    func set(_ data: Data?, forKey key: String) { lock.withLock { dataMap[key] = data } }
    func string(forKey key: String) -> String? { lock.withLock { stringMap[key] } }
    func setString(_ value: String?, forKey key: String) { lock.withLock { stringMap[key] = value } }
}

private let profilesKey = "remoteios.tvProfiles"
private let activeIDKey = "remoteios.activeTVProfileID"

@Suite("TVProfileStore")
struct TVProfileStoreTests {
    @Test func persistsProfilesAndActiveSelectionAcrossReloads() async throws {
        let kv = InMemoryKeyValueStore()
        let firstStore = TVProfileStore(store: kv)

        let tv1 = TVProfile(name: "Living Room", host: "192.168.1.10", macAddress: "AA:BB:CC:DD:EE:01")
        let tv2 = TVProfile(name: "Bedroom", host: "192.168.1.20", port: 3000, useTLS: false)

        try await firstStore.save(tv1)
        try await firstStore.save(tv2)
        await firstStore.setActive(id: tv2.id)

        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.allProfiles().count == 2)
        #expect(await reloaded.activeProfile()?.id == tv2.id)

        await reloaded.delete(id: tv2.id)
        #expect(await reloaded.allProfiles() == [tv1])
        #expect(await reloaded.activeProfile()?.id == tv1.id)
    }

    @Test func rejectsPublicIPAndInvalidMAC() async {
        let store = TVProfileStore(store: InMemoryKeyValueStore())
        await #expect(throws: WebOSError.nonPrivateAddress("8.8.8.8")) {
            try await store.save(TVProfile(name: "Bad", host: "8.8.8.8"))
        }
        await #expect(throws: WebOSError.invalidMACAddress("BAD")) {
            try await store.save(TVProfile(name: "Bad MAC", host: "192.168.1.10", macAddress: "BAD"))
        }
    }

    @Test func updatingExistingProfileByIDReplacesInPlaceAndPersists() async throws {
        let kv = InMemoryKeyValueStore()
        let store = TVProfileStore(store: kv)
        let original = TVProfile(name: "Living Room", host: "192.168.1.10")
        try await store.save(original)

        let updated = TVProfile(
            id: original.id,
            name: "Living Room TV",
            host: "192.168.1.11",
            port: 3000,
            useTLS: false,
            macAddress: "AA:BB:CC:DD:EE:01"
        )
        try await store.save(updated)

        #expect(await store.allProfiles() == [updated])
        #expect(await store.activeProfile() == updated)

        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.allProfiles() == [updated])
        #expect(await reloaded.activeProfile() == updated)
    }

    @Test func deletingInactiveProfileKeepsActiveSelection() async throws {
        let kv = InMemoryKeyValueStore()
        let store = TVProfileStore(store: kv)
        let tv1 = TVProfile(name: "One", host: "192.168.1.10")
        let tv2 = TVProfile(name: "Two", host: "192.168.1.20")
        let tv3 = TVProfile(name: "Three", host: "192.168.1.30")
        try await store.save(tv1)
        try await store.save(tv2)
        try await store.save(tv3)
        await store.setActive(id: tv2.id)

        await store.delete(id: tv1.id)

        #expect(await store.allProfiles() == [tv2, tv3])
        #expect(await store.activeProfile()?.id == tv2.id)
        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.activeProfile()?.id == tv2.id)
    }

    @Test func deletingActiveProfileSwitchesToRemainingFirst() async throws {
        let kv = InMemoryKeyValueStore()
        let store = TVProfileStore(store: kv)
        let tv1 = TVProfile(name: "One", host: "192.168.1.10")
        let tv2 = TVProfile(name: "Two", host: "192.168.1.20")
        let tv3 = TVProfile(name: "Three", host: "192.168.1.30")
        try await store.save(tv1)
        try await store.save(tv2)
        try await store.save(tv3)
        await store.setActive(id: tv2.id)

        await store.delete(id: tv2.id)

        #expect(await store.allProfiles() == [tv1, tv3])
        #expect(await store.activeProfile()?.id == tv1.id)
        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.activeProfile()?.id == tv1.id)
    }

    @Test func deletingLastProfileLeavesNoActiveProfile() async throws {
        let kv = InMemoryKeyValueStore()
        let store = TVProfileStore(store: kv)
        let tv = TVProfile(name: "Only", host: "192.168.1.10")
        try await store.save(tv)

        await store.delete(id: tv.id)

        #expect(await store.allProfiles().isEmpty)
        #expect(await store.activeProfile() == nil)
        #expect(kv.string(forKey: activeIDKey) == nil)

        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.allProfiles().isEmpty)
        #expect(await reloaded.activeProfile() == nil)
    }

    @Test(arguments: ["not json", "{\"profiles\":[]}", "null", "", "[] trailing"])
    func malformedPersistedJSONStartsEmpty(payload: String) async {
        let kv = InMemoryKeyValueStore()
        kv.set(Data(payload.utf8), forKey: profilesKey)
        kv.setString(UUID().uuidString, forKey: activeIDKey)

        let store = TVProfileStore(store: kv)

        #expect(await store.allProfiles().isEmpty)
        #expect(await store.activeProfile() == nil)
    }

    @Test func savingAfterCorruptLoadReplacesStoredData() async throws {
        let kv = InMemoryKeyValueStore()
        kv.set(Data("{corrupt".utf8), forKey: profilesKey)
        let store = TVProfileStore(store: kv)
        let tv = TVProfile(name: "Recovered", host: "192.168.1.10")

        try await store.save(tv)

        #expect(await store.allProfiles() == [tv])
        #expect(await store.activeProfile() == tv)
        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.allProfiles() == [tv])
        #expect(await reloaded.activeProfile() == tv)
    }

    @Test func invalidActiveProfileIDFallsBackToFirstProfile() async throws {
        let tv1 = TVProfile(name: "One", host: "192.168.1.10")
        let tv2 = TVProfile(name: "Two", host: "192.168.1.20")
        let encoded = try JSONEncoder().encode([tv1, tv2])

        for invalidActiveID in ["not-a-uuid", UUID().uuidString] {
            let kv = InMemoryKeyValueStore()
            kv.set(encoded, forKey: profilesKey)
            kv.setString(invalidActiveID, forKey: activeIDKey)

            let store = TVProfileStore(store: kv)

            #expect(await store.allProfiles() == [tv1, tv2])
            #expect(await store.activeProfile()?.id == tv1.id)
        }
    }

    @Test(arguments: [-1, 0, 65536, Int.max])
    func rejectsInvalidPort(port: Int) async {
        let store = TVProfileStore(store: InMemoryKeyValueStore())

        await #expect(throws: WebOSError.invalidPort(port)) {
            try await store.save(TVProfile(name: "Bad Port", host: "192.168.1.10", port: port))
        }
        #expect(await store.allProfiles().isEmpty)
    }

    @Test(arguments: [
        "192.168.1",
        "999.1.1.1",
        "192.168.01.1",
        "192.168.1.256",
        "192.168.1.10 ",
        " 192.168.1.10",
        "tv.local"
    ])
    func rejectsMalformedIPv4(host: String) async {
        let store = TVProfileStore(store: InMemoryKeyValueStore())

        await #expect(throws: WebOSError.invalidAddress(host)) {
            try await store.save(TVProfile(name: "Bad Host", host: host))
        }
        #expect(await store.allProfiles().isEmpty)
    }

    @Test(arguments: ["10.1.2.3", "172.16.0.1", "172.31.255.254", "192.168.1.10", "169.254.10.20"])
    func acceptsPrivateAndLinkLocalHosts(host: String) async throws {
        let store = TVProfileStore(store: InMemoryKeyValueStore())
        let profile = TVProfile(name: "TV", host: host)

        try await store.save(profile)

        #expect(await store.allProfiles() == [profile])
    }

    @Test func allowsEmptyMACAddress() async throws {
        let kv = InMemoryKeyValueStore()
        let store = TVProfileStore(store: kv)
        let profile = TVProfile(name: "No MAC", host: "192.168.1.10", macAddress: "")

        try await store.save(profile)

        #expect(await store.allProfiles() == [profile])
        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.allProfiles() == [profile])
        #expect(await reloaded.allProfiles().first?.macAddress == "")
    }

    @Test func rejectedUpdateDoesNotModifyPersistedProfile() async throws {
        let kv = InMemoryKeyValueStore()
        let store = TVProfileStore(store: kv)
        let original = TVProfile(
            name: "Living Room",
            host: "192.168.1.10",
            macAddress: "AA:BB:CC:DD:EE:01"
        )
        try await store.save(original)

        let invalid = TVProfile(id: original.id, name: "Changed", host: "8.8.8.8")
        await #expect(throws: WebOSError.nonPrivateAddress("8.8.8.8")) {
            try await store.save(invalid)
        }

        #expect(await store.allProfiles() == [original])
        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.allProfiles() == [original])
    }

    @Test func repeatedSavesPreservePriorProfilesAndSelection() async throws {
        let kv = InMemoryKeyValueStore()
        let store = TVProfileStore(store: kv)
        let first = TVProfile(name: "Living Room", host: "192.168.1.10", macAddress: "AA:BB:CC:DD:EE:01")
        let second = TVProfile(name: "Bedroom", host: "192.168.1.20")
        let third = TVProfile(name: "Kitchen", host: "10.0.0.30", port: 3000, useTLS: false)

        try await store.save(first)
        await store.setActive(id: first.id)
        try await store.save(second)
        try await store.save(first)
        try await store.save(third)

        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.allProfiles() == [first, second, third])
        #expect(await reloaded.activeProfile() == first)
    }

    @Test func encodeFailureDoesNotWipePreviouslyPersistedProfiles() async throws {
        let kv = InMemoryKeyValueStore()
        let store = TVProfileStore(store: kv)
        let saved = TVProfile(
            name: "Living Room",
            host: "192.168.1.10",
            macAddress: "AA:BB:CC:DD:EE:01"
        )
        try await store.save(saved)

        let originalData = try #require(kv.data(forKey: profilesKey))
        let originalActiveID = try #require(kv.string(forKey: activeIDKey))
        #expect(originalActiveID == saved.id.uuidString)

        // A NaN `Date` is valid for `TVProfile` validation but cannot be encoded by the
        // default `JSONEncoder` date strategy, deterministically exercising the failed-encode path.
        let unencodable = TVProfile(
            name: "Broken",
            host: "192.168.1.20",
            lastConnectedAt: Date(timeIntervalSinceReferenceDate: .nan)
        )
        try await store.save(unencodable)

        #expect(kv.data(forKey: profilesKey) == originalData)
        #expect(kv.string(forKey: activeIDKey) == originalActiveID)

        let reloaded = TVProfileStore(store: kv)
        #expect(await reloaded.allProfiles() == [saved])
        #expect(await reloaded.activeProfile() == saved)
    }

    @Test func persistedJSONContainsNoClientKeyFields() async throws {
        let kv = InMemoryKeyValueStore()
        let store = TVProfileStore(store: kv)
        let profile = TVProfile(
            name: "Living Room",
            host: "192.168.1.10",
            macAddress: "AA:BB:CC:DD:EE:01"
        )

        try await store.save(profile)
        await store.setActive(id: profile.id)

        let data = try #require(kv.data(forKey: profilesKey))
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains("192.168.1.10"))
        #expect(json.contains("macAddress"))
        for forbidden in ["client-key", "clientKey", "client_key", "clientkey"] {
            #expect(!json.contains(forbidden))
        }
        #expect(!json.lowercased().contains("client-key"))
        #expect(!json.lowercased().contains("clientkey"))
    }

    @Test func alwaysReadyRoundTripsAndLegacyJSONDefaultsToFalse() throws {
        let id = UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")!
        let profile = TVProfile(
            id: id,
            name: "Always Ready TV",
            host: "192.168.1.42",
            macAddress: "AA:BB:CC:DD:EE:FF",
            alwaysReady: true
        )
        let encoded = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(TVProfile.self, from: encoded)
        #expect(decoded.alwaysReady)

        let legacy = """
        {"id":"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee","name":"Legacy TV","host":"192.168.1.43","port":3001,"useTLS":true,"macAddress":"AA:BB:CC:DD:EE:FE","lastConnectedAt":null}
        """
        let legacyProfile = try JSONDecoder().decode(
            TVProfile.self,
            from: Data(legacy.utf8)
        )
        #expect(!legacyProfile.alwaysReady)
    }
}
