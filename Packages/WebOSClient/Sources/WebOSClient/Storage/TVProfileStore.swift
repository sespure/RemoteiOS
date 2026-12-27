// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Minimal key-value data storage seam for TV profiles (unit-testable without `UserDefaults` pollution).
public protocol KeyValueDataStore: Sendable {
    func data(forKey key: String) -> Data?
    func set(_ data: Data?, forKey key: String)
    func string(forKey key: String) -> String?
    func setString(_ value: String?, forKey key: String)
}

public final class UserDefaultsDataStore: KeyValueDataStore, @unchecked Sendable {
    private let defaults: UserDefaults

    /// Pass `appGroupID: nil` on free Personal Team builds. Paid teams may supply an App Group ID.
    public init(appGroupID: String? = nil) {
        if let appGroupID, let suite = UserDefaults(suiteName: appGroupID) {
            self.defaults = suite
        } else {
            self.defaults = .standard
        }
    }

    public func data(forKey key: String) -> Data? {
        defaults.data(forKey: key)
    }

    public func set(_ data: Data?, forKey key: String) {
        if let data {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    public func string(forKey key: String) -> String? {
        defaults.string(forKey: key)
    }

    public func setString(_ value: String?, forKey key: String) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

/// Manages multi-TV profiles and the active/default TV selection.
/// Never stores `client-key` secrets (those belong strictly in `KeychainClientKeyStore`).
public actor TVProfileStore {
    private let store: any KeyValueDataStore
    private let profilesKey: String
    private let activeIDKey: String

    private var profiles: [TVProfile]
    private var activeProfileID: UUID?

    public init(
        store: any KeyValueDataStore = UserDefaultsDataStore(),
        profilesKey: String = "remoteios.tvProfiles",
        activeIDKey: String = "remoteios.activeTVProfileID"
    ) {
        self.store = store
        self.profilesKey = profilesKey
        self.activeIDKey = activeIDKey

        if let data = store.data(forKey: profilesKey),
           let decoded = try? JSONDecoder().decode([TVProfile].self, from: data) {
            self.profiles = decoded
        } else {
            self.profiles = []
        }

        if let rawID = store.string(forKey: activeIDKey),
           let uuid = UUID(uuidString: rawID),
           self.profiles.contains(where: { $0.id == uuid }) {
            self.activeProfileID = uuid
        } else {
            self.activeProfileID = self.profiles.first?.id
        }
    }

    public func allProfiles() -> [TVProfile] {
        profiles
    }

    public func activeProfile() -> TVProfile? {
        guard let activeProfileID else { return profiles.first }
        return profiles.first(where: { $0.id == activeProfileID }) ?? profiles.first
    }

    public func save(_ profile: TVProfile) throws {
        try Self.validate(profile)

        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }

        if activeProfileID == nil {
            activeProfileID = profile.id
        }
        persist()
    }

    public func setActive(id: UUID) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        activeProfileID = id
        persist()
    }

    public func delete(id: UUID) {
        profiles.removeAll { $0.id == id }
        if activeProfileID == id {
            activeProfileID = profiles.first?.id
        }
        persist()
    }

    /// Validates the profile before persistence: RFC1918/link-local IPv4 host, port `1...65535`,
    /// and optional MAC (an empty string is treated as unset; non-empty values must parse as six hex octets).
    private static func validate(_ profile: TVProfile) throws {
        _ = try IPAddressValidator.validateLocalIPv4(profile.host)
        _ = try IPAddressValidator.validatePort(profile.port)
        if let mac = profile.macAddress, !mac.isEmpty {
            _ = try IPAddressValidator.parseMACAddress(mac)
        }
    }

    private func persist() {
        // Never overwrite or remove previously persisted profiles when encoding fails.
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        store.set(data, forKey: profilesKey)
        store.setString(activeProfileID?.uuidString, forKey: activeIDKey)
    }
}
