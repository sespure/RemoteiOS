// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation
import Observation
import SwiftUI
import WebOSClient

/// Appearance override persisted in Settings. `system` follows iOS.
enum AppAppearance: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case dark
    case light

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .dark: "Dark"
        case .light: "Light"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .dark: .dark
        case .light: .light
        }
    }
}

/// Locally persisted user preferences for RemoteiOS.
///
/// Contains no TV secrets; `client-key` lives strictly in the device-only Keychain.
struct AppSettings: Codable, Equatable, Sendable {
    static let sensitivityRange: ClosedRange<Double> = 0.5...2.0
    static let defaultTouchpadSensitivity: Double = 1.0
    static let minWoLRetries = 2
    static let maxWoLRetries = 3
    static let wolRetryRange: ClosedRange<Int> = minWoLRetries...maxWoLRetries
    static let allowedPinnedAppTileCounts: [Int] = [4]
    static let defaultPinnedAppTileCount = 4
    static let defaultAutoReconnectToLastTV = true
    static let defaultSwapVolumeAndBrightnessSides = false

    var appearance: AppAppearance
    var accent: AccentChoice
    var hapticsEnabled: Bool
    var touchpadSensitivity: Double
    var invertTouchpadScroll: Bool
    var prefersTLSByDefault: Bool
    var autoReconnectToLastTV: Bool
    var wolRetries: Int
    var showScreenOffButton: Bool
    var pinnedAppTileCount: Int
    var pinnedAppIDs: [String]
    var swapVolumeAndBrightnessSides: Bool

    init(
        appearance: AppAppearance = .system,
        accent: AccentChoice = .neutral,
        hapticsEnabled: Bool = true,
        touchpadSensitivity: Double = AppSettings.defaultTouchpadSensitivity,
        invertTouchpadScroll: Bool = false,
        prefersTLSByDefault: Bool = true,
        autoReconnectToLastTV: Bool = AppSettings.defaultAutoReconnectToLastTV,
        wolRetries: Int = UnicastWoLClient.defaultRetries,
        showScreenOffButton: Bool = true,
        pinnedAppTileCount: Int = AppSettings.defaultPinnedAppTileCount,
        pinnedAppIDs: [String] = [],
        swapVolumeAndBrightnessSides: Bool = AppSettings.defaultSwapVolumeAndBrightnessSides
    ) {
        self.appearance = appearance
        self.accent = accent
        self.hapticsEnabled = hapticsEnabled
        self.touchpadSensitivity = Self.clampSensitivity(touchpadSensitivity)
        self.invertTouchpadScroll = invertTouchpadScroll
        self.prefersTLSByDefault = prefersTLSByDefault
        self.autoReconnectToLastTV = autoReconnectToLastTV
        self.wolRetries = Self.clampWoLRetries(wolRetries)
        self.showScreenOffButton = showScreenOffButton
        self.pinnedAppTileCount = Self.normalizePinnedAppTileCount(pinnedAppTileCount)
        self.pinnedAppIDs = Self.normalizePinnedAppIDs(pinnedAppIDs)
        self.swapVolumeAndBrightnessSides = swapVolumeAndBrightnessSides
    }

    private enum CodingKeys: String, CodingKey {
        case appearance
        case accent
        case hapticsEnabled
        case touchpadSensitivity
        case invertTouchpadScroll
        case prefersTLSByDefault
        case autoReconnectToLastTV
        case wolRetries
        case showScreenOffButton
        case pinnedAppTileCount
        case pinnedAppIDs
        case swapVolumeAndBrightnessSides
    }

    /// Tolerant decoder so missing keys fall back to defaults across app updates.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let autoReconnectToLastTV = (try? container.decodeIfPresent(Bool.self, forKey: .autoReconnectToLastTV))
            ?? Self.defaultAutoReconnectToLastTV
        let swapVolumeAndBrightnessSides = (
            try? container.decodeIfPresent(Bool.self, forKey: .swapVolumeAndBrightnessSides)
        ) ?? Self.defaultSwapVolumeAndBrightnessSides
        self.init(
            appearance: try container.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .system,
            accent: try container.decodeIfPresent(AccentChoice.self, forKey: .accent) ?? .neutral,
            hapticsEnabled: try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true,
            touchpadSensitivity: try container.decodeIfPresent(Double.self, forKey: .touchpadSensitivity)
                ?? Self.defaultTouchpadSensitivity,
            invertTouchpadScroll: try container.decodeIfPresent(Bool.self, forKey: .invertTouchpadScroll) ?? false,
            prefersTLSByDefault: try container.decodeIfPresent(Bool.self, forKey: .prefersTLSByDefault) ?? true,
            autoReconnectToLastTV: autoReconnectToLastTV,
            wolRetries: try container.decodeIfPresent(Int.self, forKey: .wolRetries)
                ?? UnicastWoLClient.defaultRetries,
            showScreenOffButton: try container.decodeIfPresent(Bool.self, forKey: .showScreenOffButton) ?? true,
            pinnedAppTileCount: try container.decodeIfPresent(Int.self, forKey: .pinnedAppTileCount)
                ?? Self.defaultPinnedAppTileCount,
            pinnedAppIDs: try container.decodeIfPresent([String].self, forKey: .pinnedAppIDs) ?? [],
            swapVolumeAndBrightnessSides: swapVolumeAndBrightnessSides
        )
    }

    func normalized() -> AppSettings {
        AppSettings(
            appearance: appearance,
            accent: accent,
            hapticsEnabled: hapticsEnabled,
            touchpadSensitivity: touchpadSensitivity,
            invertTouchpadScroll: invertTouchpadScroll,
            prefersTLSByDefault: prefersTLSByDefault,
            autoReconnectToLastTV: autoReconnectToLastTV,
            wolRetries: wolRetries,
            showScreenOffButton: showScreenOffButton,
            pinnedAppTileCount: pinnedAppTileCount,
            pinnedAppIDs: pinnedAppIDs,
            swapVolumeAndBrightnessSides: swapVolumeAndBrightnessSides
        )
    }

    private static func clampSensitivity(_ value: Double) -> Double {
        guard value.isFinite else { return defaultTouchpadSensitivity }
        return min(max(value, sensitivityRange.lowerBound), sensitivityRange.upperBound)
    }

    private static func clampWoLRetries(_ value: Int) -> Int {
        min(max(value, minWoLRetries), maxWoLRetries)
    }

    static func normalizePinnedAppTileCount(_ value: Int) -> Int {
        _ = value
        return defaultPinnedAppTileCount
    }

    static func normalizePinnedAppIDs(_ ids: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for rawID in ids {
            let trimmed = rawID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }
}

/// Lightweight in-memory `KeyValueDataStore` for previews and deterministic tests.
final class InMemoryKeyValueDataStore: KeyValueDataStore, @unchecked Sendable {
    private let lock = NSLock()
    private var dataMap: [String: Data] = [:]
    private var stringMap: [String: String] = [:]

    func data(forKey key: String) -> Data? {
        lock.withLock { dataMap[key] }
    }

    func set(_ data: Data?, forKey key: String) {
        lock.withLock { dataMap[key] = data }
    }

    func string(forKey key: String) -> String? {
        lock.withLock { stringMap[key] }
    }

    func setString(_ value: String?, forKey key: String) {
        lock.withLock { stringMap[key] = value }
    }
}

/// Observable owner of `AppSettings` backed by a `KeyValueDataStore`.
@Observable
@MainActor
final class AppSettingsStore {
    private(set) var settings: AppSettings

    @ObservationIgnored private let dataStore: any KeyValueDataStore
    @ObservationIgnored private let storageKey: String

    init(
        dataStore: any KeyValueDataStore = UserDefaultsDataStore(),
        storageKey: String = "remoteios.appSettings"
    ) {
        self.dataStore = dataStore
        self.storageKey = storageKey
        if let data = dataStore.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            self.settings = decoded.normalized()
        } else {
            self.settings = AppSettings()
        }
    }

    /// Creates an ephemeral store for previews without touching `UserDefaults`.
    static func preview(_ settings: AppSettings = AppSettings()) -> AppSettingsStore {
        let store = AppSettingsStore(dataStore: InMemoryKeyValueDataStore(), storageKey: "preview.settings")
        store.settings = settings.normalized()
        return store
    }

    // MARK: - Individual bindings

    var appearance: AppAppearance {
        get { settings.appearance }
        set { update { $0.appearance = newValue } }
    }

    var accent: AccentChoice {
        get { settings.accent }
        set { update { $0.accent = newValue } }
    }

    var hapticsEnabled: Bool {
        get { settings.hapticsEnabled }
        set { update { $0.hapticsEnabled = newValue } }
    }

    var touchpadSensitivity: Double {
        get { settings.touchpadSensitivity }
        set { update { $0.touchpadSensitivity = newValue } }
    }

    var invertTouchpadScroll: Bool {
        get { settings.invertTouchpadScroll }
        set { update { $0.invertTouchpadScroll = newValue } }
    }

    var prefersTLSByDefault: Bool {
        get { settings.prefersTLSByDefault }
        set { update { $0.prefersTLSByDefault = newValue } }
    }

    var autoReconnectToLastTV: Bool {
        get { settings.autoReconnectToLastTV }
        set { update { $0.autoReconnectToLastTV = newValue } }
    }

    var wolRetries: Int {
        get { settings.wolRetries }
        set { update { $0.wolRetries = newValue } }
    }

    var showScreenOffButton: Bool {
        get { settings.showScreenOffButton }
        set { update { $0.showScreenOffButton = newValue } }
    }

    var pinnedAppTileCount: Int {
        get { settings.pinnedAppTileCount }
        set { update { $0.pinnedAppTileCount = newValue } }
    }

    var pinnedAppIDs: [String] {
        get { settings.pinnedAppIDs }
        set { update { $0.pinnedAppIDs = newValue } }
    }

    var swapVolumeAndBrightnessSides: Bool {
        get { settings.swapVolumeAndBrightnessSides }
        set { update { $0.swapVolumeAndBrightnessSides = newValue } }
    }

    func isAppPinned(_ appID: String) -> Bool {
        let trimmed = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return settings.pinnedAppIDs.contains(trimmed)
    }

    func togglePinnedApp(_ appID: String) {
        let trimmed = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        update { copy in
            if let existingIndex = copy.pinnedAppIDs.firstIndex(of: trimmed) {
                copy.pinnedAppIDs.remove(at: existingIndex)
            } else if copy.pinnedAppIDs.count < copy.pinnedAppTileCount {
                copy.pinnedAppIDs.append(trimmed)
            }
        }
    }

    func setPinnedApps(_ appIDs: [String]) {
        update { copy in
            copy.pinnedAppIDs = appIDs
        }
    }

    func resetToDefaults() {
        settings = AppSettings()
        persist()
    }

    private func update(_ mutate: (inout AppSettings) -> Void) {
        var copy = settings
        mutate(&copy)
        let normalized = copy.normalized()
        guard normalized != settings else { return }
        settings = normalized
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        dataStore.set(data, forKey: storageKey)
    }
}
