// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation
import SwiftUI
import Testing
import WebOSClient
@testable import RemoteiOS

@Suite("App settings")
struct AppSettingsTests {
    @Test func defaultsMatchProductSpec() {
        let settings = AppSettings()
        #expect(settings.appearance == .system)
        #expect(settings.accent == .neutral)
        #expect(settings.hapticsEnabled)
        #expect(settings.touchpadSensitivity == 1.0)
        #expect(!settings.invertTouchpadScroll)
        #expect(settings.prefersTLSByDefault)
        #expect(settings.autoReconnectToLastTV)
        #expect(settings.wolRetries == 3)
        #expect(settings.showScreenOffButton)
        #expect(settings.pinnedAppTileCount == 4)
        #expect(settings.pinnedAppIDs.isEmpty)
        #expect(!settings.swapVolumeAndBrightnessSides)

        #expect(AppSettings.defaultSwapVolumeAndBrightnessSides == false)
        #expect(AppSettings.allowedPinnedAppTileCounts == [4])
        #expect(AppSettings.defaultPinnedAppTileCount == 4)
        #expect(AppSettings.sensitivityRange == 0.5...2.0)
        #expect(AppSettings.defaultTouchpadSensitivity == 1.0)
        #expect(AppSettings.minWoLRetries == 2)
        #expect(AppSettings.maxWoLRetries == 3)
        #expect(AppSettings.wolRetryRange == 2...3)
        #expect(AppSettings.defaultAutoReconnectToLastTV)
        #expect(AppSettings().wolRetries == UnicastWoLClient.defaultRetries)
    }

    @Test func autoReconnectDefaultsToTrueAndIsConfigurable() {
        #expect(AppSettings().autoReconnectToLastTV == AppSettings.defaultAutoReconnectToLastTV)
        #expect(AppSettings().autoReconnectToLastTV)
        #expect(AppSettings(autoReconnectToLastTV: true).autoReconnectToLastTV)
        #expect(!AppSettings(autoReconnectToLastTV: false).autoReconnectToLastTV)
    }

    @Test func initClampsSensitivityAndWoLRetries() {
        #expect(AppSettings(touchpadSensitivity: 0.1).touchpadSensitivity == 0.5)
        #expect(AppSettings(touchpadSensitivity: 0.5).touchpadSensitivity == 0.5)
        #expect(AppSettings(touchpadSensitivity: 1.75).touchpadSensitivity == 1.75)
        #expect(AppSettings(touchpadSensitivity: 2.0).touchpadSensitivity == 2.0)
        #expect(AppSettings(touchpadSensitivity: 9.0).touchpadSensitivity == 2.0)

        #expect(AppSettings(touchpadSensitivity: .nan).touchpadSensitivity == 1.0)
        #expect(AppSettings(touchpadSensitivity: .infinity).touchpadSensitivity == 1.0)
        #expect(AppSettings(touchpadSensitivity: -.infinity).touchpadSensitivity == 1.0)

        #expect(AppSettings(wolRetries: -5).wolRetries == 2)
        #expect(AppSettings(wolRetries: 0).wolRetries == 2)
        #expect(AppSettings(wolRetries: 1).wolRetries == 2)
        #expect(AppSettings(wolRetries: 2).wolRetries == 2)
        #expect(AppSettings(wolRetries: 3).wolRetries == 3)
        #expect(AppSettings(wolRetries: 4).wolRetries == 3)
        #expect(AppSettings(wolRetries: 99).wolRetries == 3)

        #expect(AppSettings(pinnedAppTileCount: 4).pinnedAppTileCount == 4)
        #expect(AppSettings(pinnedAppTileCount: 6).pinnedAppTileCount == 4)
        #expect(AppSettings(pinnedAppTileCount: 0).pinnedAppTileCount == 4)
        #expect(AppSettings(pinnedAppTileCount: 5).pinnedAppTileCount == 4)
        #expect(AppSettings(pinnedAppTileCount: 8).pinnedAppTileCount == 4)
        #expect(
            AppSettings(pinnedAppIDs: [" netflix ", "youtube", "netflix", "", "   ", "disney"]).pinnedAppIDs
                == ["netflix", "youtube", "disney"]
        )
    }

    @Test func normalizedEnforcesRangesAndPreservesValidFields() {
        var settings = AppSettings()
        settings.appearance = .dark
        settings.accent = .amber
        settings.hapticsEnabled = false
        settings.touchpadSensitivity = 5.0
        settings.invertTouchpadScroll = true
        settings.prefersTLSByDefault = false
        settings.autoReconnectToLastTV = false
        settings.wolRetries = 10
        settings.showScreenOffButton = false
        settings.swapVolumeAndBrightnessSides = true

        let normalized = settings.normalized()
        #expect(normalized.appearance == .dark)
        #expect(normalized.accent == .amber)
        #expect(!normalized.hapticsEnabled)
        #expect(normalized.touchpadSensitivity == 2.0)
        #expect(normalized.invertTouchpadScroll)
        #expect(!normalized.prefersTLSByDefault)
        #expect(!normalized.autoReconnectToLastTV)
        #expect(normalized.wolRetries == 3)
        #expect(!normalized.showScreenOffButton)
        #expect(normalized.swapVolumeAndBrightnessSides)

        settings.touchpadSensitivity = -3.0
        settings.wolRetries = -1
        let low = settings.normalized()
        #expect(low.touchpadSensitivity == 0.5)
        #expect(low.wolRetries == 2)

        settings.touchpadSensitivity = .nan
        let nonFinite = settings.normalized()
        #expect(nonFinite.touchpadSensitivity == AppSettings.defaultTouchpadSensitivity)

        let valid = AppSettings(
            appearance: .light,
            accent: .green,
            hapticsEnabled: false,
            touchpadSensitivity: 1.5,
            invertTouchpadScroll: true,
            prefersTLSByDefault: false,
            autoReconnectToLastTV: false,
            wolRetries: 2,
            showScreenOffButton: false,
            swapVolumeAndBrightnessSides: true
        )
        #expect(valid.normalized() == valid)
        #expect(valid.normalized().swapVolumeAndBrightnessSides)
    }

    @Test func tolerantDecoderFallsBackToDefaultsForMissingKeys() throws {
        let emptyJSON = Data("{}".utf8)
        let decodedEmpty = try JSONDecoder().decode(AppSettings.self, from: emptyJSON)
        #expect(decodedEmpty == AppSettings())
        #expect(decodedEmpty.autoReconnectToLastTV == AppSettings.defaultAutoReconnectToLastTV)
        #expect(!decodedEmpty.swapVolumeAndBrightnessSides)

        let partialJSON = Data("""
        {
          "appearance": "dark",
          "hapticsEnabled": false,
          "touchpadSensitivity": 9.0,
          "wolRetries": 99
        }
        """.utf8)
        let partial = try JSONDecoder().decode(AppSettings.self, from: partialJSON)
        #expect(partial.appearance == .dark)
        #expect(partial.accent == .neutral)
        #expect(!partial.hapticsEnabled)
        #expect(partial.touchpadSensitivity == 2.0)
        #expect(!partial.invertTouchpadScroll)
        #expect(partial.prefersTLSByDefault)
        #expect(partial.autoReconnectToLastTV)
        #expect(partial.wolRetries == 3)
        #expect(partial.showScreenOffButton)
        #expect(!partial.swapVolumeAndBrightnessSides)

        let valid = AppSettings(
            appearance: .light,
            accent: .violet,
            hapticsEnabled: false,
            touchpadSensitivity: 1.25,
            invertTouchpadScroll: true,
            prefersTLSByDefault: false,
            autoReconnectToLastTV: false,
            wolRetries: 2,
            showScreenOffButton: false,
            pinnedAppTileCount: 4,
            pinnedAppIDs: ["netflix", "youtube"],
            swapVolumeAndBrightnessSides: true
        )
        let encoded = try JSONEncoder().encode(valid)
        let roundTripped = try JSONDecoder().decode(AppSettings.self, from: encoded)
        #expect(roundTripped == valid)
        #expect(!roundTripped.autoReconnectToLastTV)
        #expect(roundTripped.swapVolumeAndBrightnessSides)

        #expect(partial.pinnedAppTileCount == 4)
        #expect(partial.pinnedAppIDs.isEmpty)
    }

    @Test func tolerantDecoderFallsBackForInvalidAutoReconnectValue() throws {
        for invalidValue in ["\"not-a-bool\"", "{\"enabled\": true}", "[]"] {
            let json = Data("""
            {
              "appearance": "light",
              "autoReconnectToLastTV": \(invalidValue)
            }
            """.utf8)
            let decoded = try JSONDecoder().decode(AppSettings.self, from: json)
            #expect(decoded.appearance == .light)
            #expect(decoded.autoReconnectToLastTV == AppSettings.defaultAutoReconnectToLastTV)
        }
    }

    @Test func tolerantDecoderFallsBackForInvalidSwapSidesValue() throws {
        for invalidValue in ["\"yes\"", "{\"enabled\": true}", "[]"] {
            let json = Data("""
            {
              "appearance": "light",
              "swapVolumeAndBrightnessSides": \(invalidValue)
            }
            """.utf8)
            let decoded = try JSONDecoder().decode(AppSettings.self, from: json)
            #expect(decoded.appearance == .light)
            #expect(!decoded.swapVolumeAndBrightnessSides)
        }
    }

    @Test func appearanceCasesAndColorSchemes() {
        #expect(AppAppearance.allCases == [.system, .dark, .light])
        #expect(AppAppearance.system.colorScheme == nil)
        #expect(AppAppearance.dark.colorScheme == .dark)
        #expect(AppAppearance.light.colorScheme == .light)
        #expect(AppAppearance.system.id == "system")
        #expect(AppAppearance.dark.id == "dark")
        #expect(AppAppearance.light.id == "light")
    }

    @Test func accentCasesMatchPalette() {
        #expect(AccentChoice.allCases == [.neutral, .blue, .violet, .amber, .green])
        #expect(AccentChoice.neutral.id == "neutral")
        #expect(AccentChoice.amber.id == "amber")
    }

    @Test func compactHeightThresholdIs750() {
        #expect(RemoteiOSLayout.compactHeightThreshold == 750)
        #expect(!EnvironmentValues().isCompactHeight)
    }
}

@Suite("App settings store")
@MainActor
struct AppSettingsStoreTests {
    @Test func persistsEveryPropertyAcrossStoreInstances() {
        let dataStore = InMemoryKeyValueDataStore()
        let key = "test.settings.persist"
        let first = AppSettingsStore(dataStore: dataStore, storageKey: key)

        first.appearance = .dark
        first.accent = .amber
        first.hapticsEnabled = false
        first.touchpadSensitivity = 1.5
        first.invertTouchpadScroll = true
        first.prefersTLSByDefault = false
        first.autoReconnectToLastTV = false
        first.wolRetries = 2
        first.showScreenOffButton = false
        first.pinnedAppTileCount = 6
        first.pinnedAppIDs = ["netflix", "youtube"]
        first.swapVolumeAndBrightnessSides = true

        let reloaded = AppSettingsStore(dataStore: dataStore, storageKey: key)
        #expect(reloaded.settings.appearance == .dark)
        #expect(reloaded.settings.accent == .amber)
        #expect(!reloaded.settings.hapticsEnabled)
        #expect(reloaded.settings.touchpadSensitivity == 1.5)
        #expect(reloaded.settings.invertTouchpadScroll)
        #expect(!reloaded.settings.prefersTLSByDefault)
        #expect(!reloaded.settings.autoReconnectToLastTV)
        #expect(reloaded.settings.wolRetries == 2)
        #expect(!reloaded.settings.showScreenOffButton)
        #expect(reloaded.settings.pinnedAppTileCount == 4)
        #expect(reloaded.settings.pinnedAppIDs == ["netflix", "youtube"])
        #expect(reloaded.settings.swapVolumeAndBrightnessSides)
        #expect(reloaded.settings == first.settings)
    }

    @Test func swapSidesSettingPersistsAndOnlyWritesOnChange() {
        let dataStore = CountingKeyValueDataStore()
        let key = "test.settings.swapSides"
        let store = AppSettingsStore(dataStore: dataStore, storageKey: key)
        #expect(!store.swapVolumeAndBrightnessSides)
        #expect(dataStore.setCount == 0)

        store.swapVolumeAndBrightnessSides = true
        #expect(store.swapVolumeAndBrightnessSides)
        #expect(dataStore.setCount == 1)

        store.swapVolumeAndBrightnessSides = true
        #expect(store.swapVolumeAndBrightnessSides)
        #expect(dataStore.setCount == 1)

        let reloaded = AppSettingsStore(dataStore: dataStore, storageKey: key)
        #expect(reloaded.swapVolumeAndBrightnessSides)

        store.swapVolumeAndBrightnessSides = false
        #expect(!store.swapVolumeAndBrightnessSides)
        #expect(dataStore.setCount == 2)
    }

    @Test func toggleAndSetPinnedAppsRespectTileCountCap() {
        let dataStore = InMemoryKeyValueDataStore()
        let store = AppSettingsStore(dataStore: dataStore, storageKey: "test.settings.pins")

        store.togglePinnedApp("app1")
        store.togglePinnedApp("app2")
        store.togglePinnedApp("app3")
        store.togglePinnedApp("app4")
        #expect(store.pinnedAppIDs == ["app1", "app2", "app3", "app4"])
        #expect(store.isAppPinned("app2"))

        // Capped at 4 tiles
        store.togglePinnedApp("app5")
        #expect(store.pinnedAppIDs == ["app1", "app2", "app3", "app4"])

        // Tile count is fixed at 4 (M5.32); requesting 6 still caps at 4
        store.pinnedAppTileCount = 6
        #expect(store.pinnedAppTileCount == 4)
        store.togglePinnedApp("app5")
        #expect(store.pinnedAppIDs == ["app1", "app2", "app3", "app4"])

        // Toggling an existing pin removes it
        store.togglePinnedApp("app2")
        #expect(!store.isAppPinned("app2"))
        #expect(store.pinnedAppIDs == ["app1", "app3", "app4"])

        // setPinnedApps normalizes duplicates and blanks
        store.setPinnedApps(["  a  ", "", "b", "a"])
        #expect(store.pinnedAppIDs == ["a", "b"])
    }

    @Test func storeNormalizesValuesOnMutationAndOnLoad() throws {
        let dataStore = InMemoryKeyValueDataStore()
        let key = "test.settings.clamp"
        let store = AppSettingsStore(dataStore: dataStore, storageKey: key)

        store.touchpadSensitivity = 10.0
        #expect(store.touchpadSensitivity == 2.0)
        store.touchpadSensitivity = 0.0
        #expect(store.touchpadSensitivity == 0.5)
        store.touchpadSensitivity = .nan
        #expect(store.touchpadSensitivity == 1.0)
        store.wolRetries = 100
        #expect(store.wolRetries == 3)
        store.wolRetries = -100
        #expect(store.wolRetries == 2)
        store.autoReconnectToLastTV = false
        #expect(!store.autoReconnectToLastTV)

        let outOfRangeJSON = Data("""
        {
          "touchpadSensitivity": 42.0,
          "wolRetries": 1,
          "appearance": "light"
        }
        """.utf8)
        dataStore.set(outOfRangeJSON, forKey: "test.settings.load")
        let loaded = AppSettingsStore(dataStore: dataStore, storageKey: "test.settings.load")
        #expect(loaded.appearance == .light)
        #expect(loaded.touchpadSensitivity == 2.0)
        #expect(loaded.wolRetries == 2)
        #expect(loaded.autoReconnectToLastTV)

        let invalidAutoReconnectJSON = Data("""
        {
          "appearance": "dark",
          "autoReconnectToLastTV": "invalid"
        }
        """.utf8)
        dataStore.set(invalidAutoReconnectJSON, forKey: "test.settings.invalidAutoReconnect")
        let invalidLoaded = AppSettingsStore(
            dataStore: dataStore,
            storageKey: "test.settings.invalidAutoReconnect"
        )
        #expect(invalidLoaded.appearance == .dark)
        #expect(invalidLoaded.autoReconnectToLastTV == AppSettings.defaultAutoReconnectToLastTV)
    }

    @Test func corruptStoredDataFallsBackToDefaults() {
        let dataStore = InMemoryKeyValueDataStore()
        dataStore.set(Data("not-json".utf8), forKey: "test.settings.corrupt")
        let store = AppSettingsStore(dataStore: dataStore, storageKey: "test.settings.corrupt")
        #expect(store.settings == AppSettings())
    }

    @Test func resetToDefaultsResetsAndPersists() {
        let dataStore = InMemoryKeyValueDataStore()
        let key = "test.settings.reset"
        let store = AppSettingsStore(dataStore: dataStore, storageKey: key)
        store.appearance = .light
        store.accent = .blue
        store.hapticsEnabled = false
        store.touchpadSensitivity = 1.9
        store.invertTouchpadScroll = true
        store.prefersTLSByDefault = false
        store.autoReconnectToLastTV = false
        store.wolRetries = 2
        store.showScreenOffButton = false
        store.swapVolumeAndBrightnessSides = true

        store.resetToDefaults()
        #expect(store.settings == AppSettings())
        #expect(store.autoReconnectToLastTV)
        #expect(!store.swapVolumeAndBrightnessSides)

        let reloaded = AppSettingsStore(dataStore: dataStore, storageKey: key)
        #expect(reloaded.settings == AppSettings())
        #expect(reloaded.autoReconnectToLastTV)
        #expect(!reloaded.swapVolumeAndBrightnessSides)
    }

    @Test func previewNormalizesAndDoesNotTouchSharedDefaults() {
        let sharedKey = "remoteios.appSettings"
        let before = UserDefaults.standard.data(forKey: sharedKey)

        let preview = AppSettingsStore.preview(
            AppSettings(
                appearance: .dark,
                accent: .green,
                touchpadSensitivity: 99.0,
                wolRetries: 0
            )
        )
        #expect(preview.appearance == .dark)
        #expect(preview.accent == .green)
        #expect(preview.touchpadSensitivity == 2.0)
        #expect(preview.wolRetries == 2)

        preview.appearance = .light
        preview.accent = .amber
        preview.touchpadSensitivity = 1.25
        preview.wolRetries = 3
        let anotherPreview = AppSettingsStore.preview()
        #expect(anotherPreview.appearance == .system)
        #expect(anotherPreview.touchpadSensitivity == 1.0)
        #expect(anotherPreview.wolRetries == 3)
        #expect(UserDefaults.standard.data(forKey: sharedKey) == before)
    }
}

private final class CountingKeyValueDataStore: KeyValueDataStore, @unchecked Sendable {
    private let lock = NSLock()
    private let backing = InMemoryKeyValueDataStore()
    private var writes = 0

    var setCount: Int {
        lock.withLock { writes }
    }

    func data(forKey key: String) -> Data? {
        backing.data(forKey: key)
    }

    func set(_ data: Data?, forKey key: String) {
        lock.withLock { writes += 1 }
        backing.set(data, forKey: key)
    }

    func string(forKey key: String) -> String? {
        backing.string(forKey: key)
    }

    func setString(_ value: String?, forKey key: String) {
        backing.setString(value, forKey: key)
    }
}
