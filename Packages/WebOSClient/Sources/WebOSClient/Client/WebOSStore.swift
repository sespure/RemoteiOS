// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation
import Observation

private struct CachedAppsAndInputs: Codable, Sendable {
    let apps: [AppInfo]
    let inputs: [InputInfo]
}

/// Observable application store bridging `WebOSClient`, `PointerInputClient`,
/// `TVProfileStore`, Wake-on-LAN, and app foreground/background lifecycle.
@Observable
@MainActor
public final class WebOSStore {
    public enum LifecycleState: Sendable, Equatable {
        case active
        case inactive
        case background
    }

    // MARK: - Observable UI state

    public private(set) var profiles: [TVProfile] = []
    public private(set) var activeProfile: TVProfile?
    public private(set) var connectionState: ConnectionState = .disconnected
    public private(set) var tvState: TVState = TVState()
    public private(set) var lastError: WebOSError?
    public private(set) var isWakingTV = false
    public private(set) var lastWakeDate: Date?
    public private(set) var lifecycleState: LifecycleState = .active
    public private(set) var isObserving = false
    /// Deadline for accepting the on-TV pairing prompt while in `.pairingPromptWaiting`.
    public private(set) var pairingDeadline: Date?
    /// Configured pairing confirmation timeout exposed for the countdown UI.
    public let pairingTimeoutSeconds: Double
    /// Deduplicated Bonjour results from the current optional local-network scan.
    public private(set) var discoveredTVs: [DiscoveredTV] = []
    /// Whether a Bonjour scan is currently consuming its discovery stream.
    public private(set) var isDiscoveringTVs = false
    public var wakeOnLANRetries: Int
    public var wakeOnLANRetryIntervalSeconds: Double
    /// Best-known mute state across Remote and Touchpad, surviving stale or missing `getVolume` updates.
    public private(set) var effectiveIsMuted: Bool = false
    /// Local playback toggle state updated by `.play`, `.pause`, and `.stop` commands.
    public private(set) var isPlaying: Bool = false
    /// Suppresses reconnect status cards during an automatic foreground return.
    /// The top-left TV connection pill remains the only reconnect feedback.
    public private(set) var isSilentForegroundReconnect = false

    // MARK: - Dependencies & internal state

    @ObservationIgnored private let client: WebOSClient
    @ObservationIgnored private let pointerClient: PointerInputClient
    @ObservationIgnored private let profileStore: TVProfileStore
    @ObservationIgnored private let dataStore: any KeyValueDataStore
    @ObservationIgnored private let keychain: any KeychainStoring
    @ObservationIgnored private let wakeOnLAN: any WakeOnLANSender
    @ObservationIgnored private let discovery: any TVDiscovering
    @ObservationIgnored private var connectionObservationTask: Task<Void, Never>?
    @ObservationIgnored private var tvStateObservationTask: Task<Void, Never>?
    @ObservationIgnored private var discoveryTask: Task<Void, Never>?
    @ObservationIgnored private var discoveryGeneration: UInt64 = 0
    @ObservationIgnored private var shouldReconnectOnForeground = false
    @ObservationIgnored private var foregroundReconnectProfileID: UUID?
    @ObservationIgnored private var isStoreInitiatedConnect = false
    @ObservationIgnored private var appsInputsProfileID: UUID?
    @ObservationIgnored private var appsInputsCache: [UUID: CachedAppsAndInputs] = [:]
    @ObservationIgnored private var appsInputsRefreshTask: Task<Void, Never>?
    @ObservationIgnored private var autoReconnectEnabled = true
    @ObservationIgnored private var autoReconnectAttempted = false
    @ObservationIgnored private var localMuteOverride: Bool?
    @ObservationIgnored private var lastReportedMute: Bool?

    public init(
        transport: (any WebSocketTransport)? = nil,
        pointerTransport: (any WebSocketTransport)? = nil,
        keychain: any KeychainStoring = KeychainClientKeyStore(),
        profileStore: TVProfileStore = TVProfileStore(),
        dataStore: any KeyValueDataStore = UserDefaultsDataStore(),
        wakeOnLAN: any WakeOnLANSender = UnicastWoLClient(),
        sleeper: any TaskSleeper = ContinuousClockSleeper(),
        randomSource: any RandomUnitSource = SystemRandomUnitSource(),
        pointerConfiguration: PointerInputConfiguration = PointerInputConfiguration(),
        clientConfiguration: WebOSClientConfiguration = WebOSClientConfiguration(),
        discovery: any TVDiscovering = BonjourTVBrowser()
    ) {
        let resolvedTransport = transport ?? Self.makeDefaultTransport(keychain: keychain)
        let resolvedPointerTransport = pointerTransport ?? Self.makeDefaultTransport(keychain: keychain)
        let client = WebOSClient(
            transport: resolvedTransport,
            keychain: keychain,
            sleeper: sleeper,
            randomSource: randomSource,
            configuration: clientConfiguration
        )
        self.client = client
        self.pointerClient = PointerInputClient(
            provider: client,
            transport: resolvedPointerTransport,
            sleeper: sleeper,
            configuration: pointerConfiguration
        )
        self.profileStore = profileStore
        self.dataStore = dataStore
        self.keychain = keychain
        self.wakeOnLAN = wakeOnLAN
        self.discovery = discovery
        self.pairingTimeoutSeconds = clientConfiguration.pairingTimeoutSeconds
        self.wakeOnLANRetries = UnicastWoLClient.defaultRetries
        self.wakeOnLANRetryIntervalSeconds = UnicastWoLClient.defaultRetryIntervalSeconds
    }

    /// Production transports must share the store's Keychain so `LocalTLSDelegate`
    /// can persist and verify TOFU certificate fingerprints for `wss://`.
    static func makeDefaultTransport(keychain: any KeychainStoring) -> any WebSocketTransport {
        URLSessionWebSocketTransport(keychain: keychain)
    }

    deinit {
        connectionObservationTask?.cancel()
        tvStateObservationTask?.cancel()
        discoveryTask?.cancel()
        appsInputsRefreshTask?.cancel()
    }

    // MARK: - Observation lifecycle

    /// Loads persisted profiles, starts observation tasks if not already observing,
    /// and synchronizes the published state with the client actor.
    public func bootstrap() async {
        await reloadProfiles()
        if let activeProfile {
            restoreAppsAndInputs(for: activeProfile.id)
        }
        if !isObserving {
            isObserving = true
            startObservationTasks()
            await pointerClient.startObservingConnection()
        }
        await syncSnapshotFromClient()
    }

    /// Stops observation, disconnects the primary session, and stops pointer observation.
    public func shutdown() async {
        stopObservationTasks()
        isObserving = false
        shouldReconnectOnForeground = false
        foregroundReconnectProfileID = nil
        appsInputsRefreshTask?.cancel()
        appsInputsRefreshTask = nil
        await stopDiscovery()
        await client.disconnect()
        await pointerClient.stop()
        await syncSnapshotFromClient()
    }

    public func reloadProfiles() async {
        let loadedProfiles = await profileStore.allProfiles()
        let loadedActive = await profileStore.activeProfile()
        profiles = loadedProfiles
        activeProfile = loadedActive
    }

    private func startObservationTasks() {
        let client = self.client
        connectionObservationTask?.cancel()
        connectionObservationTask = Task { [weak self, client] in
            let stream = await client.connectionStates()
            for await state in stream {
                if Task.isCancelled { break }
                guard let self else { break }
                self.applyConnectionState(state)
            }
        }
        tvStateObservationTask?.cancel()
        tvStateObservationTask = Task { [weak self, client] in
            let stream = await client.tvStates()
            for await state in stream {
                if Task.isCancelled { break }
                guard let self else { break }
                self.applyTVState(state)
            }
        }
    }

    private func stopObservationTasks() {
        connectionObservationTask?.cancel()
        connectionObservationTask = nil
        tvStateObservationTask?.cancel()
        tvStateObservationTask = nil
    }

    private func applyConnectionState(_ state: ConnectionState) {
        let wasConnected = connectionState == .connected
        connectionState = state
        switch state {
        case .pairingPromptWaiting:
            if pairingDeadline == nil {
                pairingDeadline = Date().addingTimeInterval(pairingTimeoutSeconds)
            }
        case .failed(let error):
            pairingDeadline = nil
            isSilentForegroundReconnect = false
            lastError = error
        case .connected:
            pairingDeadline = nil
            isSilentForegroundReconnect = false
            lastError = nil
        case .disconnected:
            pairingDeadline = nil
        case .connecting, .reconnecting:
            pairingDeadline = nil
        }

        if state == .connected, !wasConnected, !isStoreInitiatedConnect {
            appsInputsRefreshTask?.cancel()
            appsInputsRefreshTask = Task { [weak self] in
                _ = await self?.refreshAppsAndInputs()
            }
        }
    }

    /// Seconds left to accept the on-TV pairing prompt, or `nil` when not pairing.
    public func pairingSecondsRemaining(at date: Date = Date()) -> Double? {
        guard let pairingDeadline else { return nil }
        return max(0, pairingDeadline.timeIntervalSince(date))
    }

    private func syncSnapshotFromClient() async {
        let state = await client.connectionState
        let stateTV = await client.tvState
        applyConnectionState(state)
        applyTVState(stateTV)
    }

    private func applyTVState(_ state: TVState) {
        var scopedState = state
        if let appsInputsProfileID {
            let cached = appsInputsCache[appsInputsProfileID]
            scopedState.apps = cached?.apps ?? []
            scopedState.inputs = cached?.inputs ?? []
        }
        tvState = scopedState
        if let reported = state.volume?.isMuted {
            if reported != lastReportedMute {
                lastReportedMute = reported
                localMuteOverride = nil
                effectiveIsMuted = reported
            } else if localMuteOverride == nil {
                effectiveIsMuted = reported
            }
        } else if localMuteOverride == nil {
            effectiveIsMuted = false
        }
    }

    private func restoreAppsAndInputs(for profileID: UUID) {
        appsInputsProfileID = profileID
        if appsInputsCache[profileID] == nil,
           let data = dataStore.data(forKey: Self.appsInputsCacheKey(for: profileID)),
           let cached = try? JSONDecoder().decode(CachedAppsAndInputs.self, from: data) {
            appsInputsCache[profileID] = cached
        }
        let cached = appsInputsCache[profileID]
        tvState.apps = cached?.apps ?? []
        tvState.inputs = cached?.inputs ?? []
    }

    private func persistAppsAndInputs(_ state: TVState, for profileID: UUID) {
        let cached = CachedAppsAndInputs(apps: state.apps, inputs: state.inputs)
        guard let data = try? JSONEncoder().encode(cached) else { return }
        appsInputsCache[profileID] = cached
        dataStore.set(data, forKey: Self.appsInputsCacheKey(for: profileID))
    }

    private static func appsInputsCacheKey(for profileID: UUID) -> String {
        "remoteios.tvAppsInputs.\(profileID.uuidString)"
    }

    // MARK: - Profiles

    @discardableResult
    public func saveProfile(_ profile: TVProfile) async -> Bool {
        do {
            try await profileStore.save(profile)
            await reloadProfiles()
            lastError = nil
            return true
        } catch {
            lastError = Self.mapError(error)
            return false
        }
    }

    public func deleteProfile(id: UUID) async {
        let clientProfileID = await client.activeProfile?.id
        if activeProfile?.id == id || clientProfileID == id {
            await disconnect()
        }
        dataStore.set(nil, forKey: Self.appsInputsCacheKey(for: id))
        appsInputsCache[id] = nil
        if appsInputsProfileID == id {
            appsInputsProfileID = nil
        }
        await profileStore.delete(id: id)
        await reloadProfiles()
        if let activeProfile {
            restoreAppsAndInputs(for: activeProfile.id)
        } else {
            tvState.apps = []
            tvState.inputs = []
        }
    }

    public func selectProfile(id: UUID) async {
        await profileStore.setActive(id: id)
        await reloadProfiles()
        guard let selected = activeProfile, selected.id == id else { return }
        restoreAppsAndInputs(for: selected.id)

        let state = await client.connectionState
        let sessionProfile = await client.activeProfile
        guard Self.isActiveOrPendingSession(state),
              let sessionProfile,
              sessionProfile.id != selected.id else {
            return
        }
        await disconnect()
        _ = await connect(to: selected)
    }

    public func clearLastError() {
        lastError = nil
    }

    // MARK: - Connection

    /// Updates the user preference controlling startup and foreground auto-reconnect.
    public func setAutoReconnectEnabled(_ enabled: Bool) {
        guard autoReconnectEnabled != enabled else { return }
        autoReconnectEnabled = enabled
        if enabled {
            autoReconnectAttempted = false
        } else {
            shouldReconnectOnForeground = false
            foregroundReconnectProfileID = nil
        }
    }

    /// Reconnects once to the profile with the most recent successful connection timestamp.
    /// A configured profile without a successful connection is never selected automatically.
    public func autoReconnectIfNeeded() async {
        guard autoReconnectEnabled,
              !autoReconnectAttempted,
              lifecycleState == .active,
              connectionState == .disconnected else { return }
        // Claim the one-shot before crossing the profileStore actor boundary so
        // concurrent cold-launch and lifecycle triggers cannot start duplicate connects.
        autoReconnectAttempted = true
        let mostRecentProfile = await profileStore.allProfiles()
            .filter { $0.lastConnectedAt != nil }
            .max { lhs, rhs in
                (lhs.lastConnectedAt ?? .distantPast) < (rhs.lastConnectedAt ?? .distantPast)
            }
        guard let mostRecentProfile else { return }
        _ = await connect(to: mostRecentProfile)
    }

    @discardableResult
    public func connect(to profile: TVProfile? = nil) async -> Bool {
        let target = profile ?? activeProfile
        guard let target else { return false }

        if let supplied = profile {
            let persistedActive = await profileStore.activeProfile()
            if persistedActive != supplied {
                do {
                    try await profileStore.save(supplied)
                    await profileStore.setActive(id: supplied.id)
                } catch {
                    lastError = Self.mapError(error)
                    return false
                }
            }
            await reloadProfiles()
        }

        restoreAppsAndInputs(for: target.id)
        isStoreInitiatedConnect = true
        defer { isStoreInitiatedConnect = false }
        lastError = nil
        do {
            try await client.connect(to: target)
            await syncSnapshotFromClient()
            lastError = nil
            await persistLastConnected(for: target.id)
            _ = await refreshAppsAndInputs()
            return true
        } catch {
            let mapped = Self.mapError(error)
            await syncSnapshotFromClient()
            lastError = mapped
            return false
        }
    }

    private func persistLastConnected(for id: UUID) async {
        let existing = await profileStore.allProfiles().first(where: { $0.id == id })
        if var updated = existing {
            updated.lastConnectedAt = Date()
            _ = try? await profileStore.save(updated)
        }
        await reloadProfiles()
    }

    /// Manually disconnects the primary session and clears the transient error surface.
    public func disconnect() async {
        isSilentForegroundReconnect = false
        shouldReconnectOnForeground = false
        foregroundReconnectProfileID = nil
        await client.disconnect()
        await syncSnapshotFromClient()
        lastError = nil
    }

    /// Cancels an in-flight connect or pairing prompt wait and clears the error surface.
    public func cancelConnection() async {
        await disconnect()
    }

    @discardableResult
    public func reconnect() async -> Bool {
        isSilentForegroundReconnect = false
        return await connect(to: activeProfile)
    }

    // MARK: - Commands

    @discardableResult
    public func sendCommand(_ command: RemoteCommand) async -> Bool {
        do {
            if command.pointerButtonName != nil {
                do {
                    try await pointerClient.button(for: command)
                } catch {
                    // Recover transparently once if the idle pointer socket closed.
                    guard connectionState == .connected, Self.shouldRetryPointerError(error) else {
                        throw error
                    }
                    try await pointerClient.button(for: command)
                }
            } else {
                _ = try await client.sendCommand(command)
            }
            applyOptimisticState(for: command)
            await syncTVStateFromClient()
            lastError = nil
            return true
        } catch {
            lastError = Self.mapError(error)
            return false
        }
    }

    /// Toggles mute reliably even if live `tvState.volume?.isMuted` is stale or missing.
    @discardableResult
    public func toggleMute() async -> Bool {
        let previousOverride = localMuteOverride
        let previousEffective = effectiveIsMuted
        let target = !effectiveIsMuted
        localMuteOverride = target
        effectiveIsMuted = target
        let succeeded = await sendCommand(.setMute(target))
        if !succeeded {
            localMuteOverride = previousOverride
            effectiveIsMuted = previousEffective
        }
        return succeeded
    }

    /// Toggles media playback between `.play` and `.pause`.
    @discardableResult
    public func togglePlayPause() async -> Bool {
        let target = !isPlaying
        let command: RemoteCommand = target ? .play : .pause
        return await sendCommand(command)
    }

    private func applyOptimisticState(for command: RemoteCommand) {
        switch command {
        case .setMute(let muted):
            localMuteOverride = muted
            effectiveIsMuted = muted
        case .play:
            isPlaying = true
        case .pause, .stop:
            isPlaying = false
        case .screenOff:
            tvState.powerState = .screenOff
        case .screenOn:
            tvState.powerState = .active
        case .setPictureMode(let mode):
            tvState.pictureMode = mode
        default:
            break
        }
    }

    @discardableResult
    public func refreshAppsAndInputs() async -> Bool {
        do {
            _ = try await client.sendCommand(.listLaunchPoints)
            _ = try await client.sendCommand(.listExternalInputs)
            var refreshedState = await client.tvState
            if let profileID = appsInputsProfileID {
                // A transient empty listing should not erase a previously useful
                // per-TV cache. Keep legitimate non-empty server results current.
                if refreshedState.apps.isEmpty,
                   let cachedApps = appsInputsCache[profileID]?.apps,
                   !cachedApps.isEmpty {
                    refreshedState.apps = cachedApps
                }
                if refreshedState.inputs.isEmpty,
                   let cachedInputs = appsInputsCache[profileID]?.inputs,
                   !cachedInputs.isEmpty {
                    refreshedState.inputs = cachedInputs
                }
                persistAppsAndInputs(refreshedState, for: profileID)
            }
            await syncTVStateFromClient()
            lastError = nil
            return true
        } catch {
            lastError = Self.mapError(error)
            await syncTVStateFromClient()
            return false
        }
    }

    private func syncTVStateFromClient() async {
        let state = await client.tvState
        applyTVState(state)
    }

    // MARK: - Wake-on-LAN

    @discardableResult
    public func wakeTV() async -> Bool {
        let profile = activeProfile
        guard let profile,
              let mac = profile.macAddress,
              !mac.isEmpty,
              (try? IPAddressValidator.parseMACAddress(mac)) != nil else {
            lastError = .invalidMACAddress(profile?.macAddress ?? "")
            return false
        }

        isWakingTV = true
        defer { isWakingTV = false }

        do {
            try await wakeOnLAN.sendMagicPacket(
                macAddress: mac,
                toStaticIP: profile.host,
                port: UnicastWoLClient.defaultPort,
                retries: wakeOnLANRetries,
                retryIntervalSeconds: wakeOnLANRetryIntervalSeconds
            )
            lastWakeDate = Date()
            lastError = nil
            return true
        } catch {
            lastError = Self.mapWakeError(error)
            return false
        }
    }

    // MARK: - Diagnostics & certificate pinning

    /// Builds a privacy-safe diagnostics snapshot from the active session.
    /// Never reads or exposes `client-key`; only the optional TLS pin account
    /// (`tls-pin|<host>`) is inspected for the certificate fingerprint.
    public func makeDiagnosticsSnapshot() async -> DiagnosticsSnapshot {
        let sessionProfile = await client.activeProfile
        let profile = sessionProfile ?? activeProfile
        let latency = await client.lastConnectLatencySeconds

        var errorCode = lastError?.diagnosticCode
        var reconnectAttempt: Int?
        switch connectionState {
        case .reconnecting(let attempt, _):
            reconnectAttempt = attempt
        case .failed(let error):
            errorCode = errorCode ?? error.diagnosticCode
        case .disconnected, .connecting, .pairingPromptWaiting, .connected:
            break
        }

        var fingerprint: String?
        if let host = profile?.host {
            let account = TLSPinning.pinAccount(prefix: TLSPinning.defaultAccountPrefix, host: host)
            if let stored = try? keychain.readString(forAccount: account), !stored.isEmpty {
                fingerprint = stored
            }
        }

        return DiagnosticsSnapshot(
            endpointHost: profile?.host,
            endpointPort: profile?.port,
            scheme: profile.map { $0.useTLS ? "wss" : "ws" },
            connectionState: connectionState,
            lastErrorCode: errorCode,
            latencyMilliseconds: latency.map { Int(($0 * 1_000).rounded()) },
            reconnectAttempt: reconnectAttempt,
            certificateFingerprint: fingerprint
        )
    }

    /// Removes any Trust-on-First-Use certificate fingerprint for the profile's host.
    public func resetCertificatePin(for profile: TVProfile) async -> Bool {
        let account = TLSPinning.pinAccount(prefix: TLSPinning.defaultAccountPrefix, host: profile.host)
        do {
            try keychain.deleteValue(forAccount: account)
            lastError = nil
            return true
        } catch {
            lastError = Self.mapError(error)
            return false
        }
    }

    // MARK: - Optional Bonjour discovery

    /// Starts a fresh optional Bonjour scan, replacing any active scan.
    public func startDiscovery() {
        discoveryTask?.cancel()
        discoveryGeneration &+= 1
        let generation = discoveryGeneration
        discoveredTVs = []
        isDiscoveringTVs = true
        let stream = discovery.discover()
        discoveryTask = Task { [weak self] in
            for await tv in stream {
                if Task.isCancelled { break }
                guard let self, self.discoveryGeneration == generation else { return }
                if let index = self.discoveredTVs.firstIndex(where: { $0.id == tv.id }) {
                    self.discoveredTVs[index] = tv
                } else {
                    self.discoveredTVs.append(tv)
                }
            }
            guard let self, self.discoveryGeneration == generation else { return }
            self.isDiscoveringTVs = false
            self.discoveryTask = nil
        }
    }

    /// Stops an active Bonjour scan and cancels its underlying browser session.
    public func stopDiscovery() async {
        discoveryTask?.cancel()
        discoveryTask = nil
        discoveryGeneration &+= 1
        isDiscoveringTVs = false
        await discovery.stop()
    }

    // MARK: - Preview & testing state seam

    /// Deterministic state-injection seam for previews and UI tests.
    ///
    /// This never touches the network, Keychain, or persisted profiles. It is
    /// intended for `#Preview` canvases and DEBUG launch-argument mock scenarios.
    public func applyPreviewState(
        profiles: [TVProfile],
        activeProfileID: UUID? = nil,
        connectionState: ConnectionState = .disconnected,
        tvState: TVState = TVState(),
        lastError: WebOSError? = nil,
        isWakingTV: Bool = false,
        discoveredTVs: [DiscoveredTV] = [],
        isDiscoveringTVs: Bool = false
    ) {
        self.profiles = profiles
        if let activeProfileID, let match = profiles.first(where: { $0.id == activeProfileID }) {
            self.activeProfile = match
        } else {
            self.activeProfile = profiles.first
        }
        self.connectionState = connectionState
        self.localMuteOverride = nil
        self.lastReportedMute = tvState.volume?.isMuted
        self.tvState = tvState
        self.effectiveIsMuted = tvState.volume?.isMuted ?? false
        self.isPlaying = false
        self.lastError = lastError
        self.isWakingTV = isWakingTV
        self.discoveredTVs = discoveredTVs
        self.isDiscoveringTVs = isDiscoveringTVs
        if connectionState == .pairingPromptWaiting {
            self.pairingDeadline = Date().addingTimeInterval(pairingTimeoutSeconds)
        } else {
            self.pairingDeadline = nil
        }
    }

    // MARK: - Touchpad bridge

    public func movePointer(dx: Int, dy: Int, down: Bool) async {
        await pointerClient.move(dx: dx, dy: dy, down: down)
    }

    @discardableResult
    public func clickTouchpad() async -> Bool {
        do {
            try await pointerClient.click()
            return true
        } catch {
            lastError = Self.mapError(error)
            return false
        }
    }

    @discardableResult
    public func scrollTouchpad(dx: Int, dy: Int) async -> Bool {
        do {
            try await pointerClient.scroll(dx: dx, dy: dy)
            return true
        } catch {
            lastError = Self.mapError(error)
            return false
        }
    }

    @discardableResult
    public func sendPointerButton(_ command: RemoteCommand) async -> Bool {
        guard command.pointerButtonName != nil else {
            lastError = .pointerSocketUnavailable
            return false
        }
        do {
            do {
                try await pointerClient.button(for: command)
            } catch {
                guard connectionState == .connected, Self.shouldRetryPointerError(error) else {
                    throw error
                }
                try await pointerClient.button(for: command)
            }
            lastError = nil
            return true
        } catch {
            lastError = Self.mapError(error)
            return false
        }
    }

    public func pointerIsConnected() async -> Bool {
        await pointerClient.isConnected
    }

    // MARK: - App lifecycle

    public func handleLifecycleChange(_ state: LifecycleState) async {
        guard lifecycleState != state else { return }
        let previousState = lifecycleState
        lifecycleState = state

        switch state {
        case .inactive:
            break

        case .background:
            if activeProfile?.alwaysReady == true {
                break
            }
            if autoReconnectEnabled && Self.isActiveOrPendingSession(connectionState) {
                foregroundReconnectProfileID = await client.activeProfile?.id
                shouldReconnectOnForeground = foregroundReconnectProfileID != nil
            }
            await client.disconnect()
            await syncSnapshotFromClient()

        case .active:
            if activeProfile?.alwaysReady == true,
               previousState == .background,
               let profile = activeProfile {
                let currentState = await client.connectionState
                if currentState == .disconnected {
                    isSilentForegroundReconnect = true
                    _ = await connect(to: profile)
                }
            } else if previousState == .background || shouldReconnectOnForeground {
                guard shouldReconnectOnForeground, autoReconnectEnabled else {
                    shouldReconnectOnForeground = false
                    break
                }
                shouldReconnectOnForeground = false
                let profileID = foregroundReconnectProfileID
                foregroundReconnectProfileID = nil
                guard let profileID,
                      let profile = profiles.first(where: { $0.id == profileID }) else { break }
                let currentState = await client.connectionState
                if currentState == .disconnected {
                    isSilentForegroundReconnect = true
                    _ = await connect(to: profile)
                }
            } else if previousState == .inactive && connectionState == .connected {
                // Verify an idle session is still responsive after brief system overlays.
                Task { [weak self] in
                    guard let self else { return }
                    _ = await self.client.sendKeepalivePing()
                }
            }
        }
    }

    private static func shouldRetryPointerError(_ error: any Error) -> Bool {
        switch mapError(error) {
        case .disconnected, .connectionFailed, .pointerSocketUnavailable:
            return true
        default:
            return false
        }
    }

    private static func isActiveOrPendingSession(_ state: ConnectionState) -> Bool {
        switch state {
        case .connected, .connecting, .pairingPromptWaiting, .reconnecting:
            return true
        case .disconnected, .failed:
            return false
        }
    }

    // MARK: - Error mapping

    private static func mapError(_ error: any Error) -> WebOSError {
        if let webOSError = error as? WebOSError {
            return webOSError
        }
        if error is CancellationError {
            return .cancelled
        }
        return .connectionFailed(underlying: error.localizedDescription)
    }

    private static func mapWakeError(_ error: any Error) -> WebOSError {
        if let webOSError = error as? WebOSError {
            return webOSError
        }
        if error is CancellationError {
            return .cancelled
        }
        return .wakeOnLANFailed(underlying: error.localizedDescription)
    }
}
