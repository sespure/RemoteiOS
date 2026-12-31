// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// TV Manager modal sheet: saved TV profiles CRUD, RFC1918/link-local IPv4
/// validation, optional Bonjour scan, live pairing countdown, and
/// privacy-safe Diagnostics.
struct TVManagerSheet: View {
    @Environment(WebOSStore.self) private var store
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var path: [TVManagerRoute] = []
    @State private var profilePendingDeletion: TVProfile?
    @State private var showDeleteConfirmation = false
    @State private var deleteHapticTrigger = 0
    @State private var scanCompleted = false

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        NavigationStack(path: $path) {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(
                        alignment: .leading,
                        spacing: isCompactHeight ? RemoteiOSSpacing.lg : RemoteiOSSpacing.xl
                    ) {
                        if showsPairingCard {
                            PairingStatusCard()
                        }

                        headerActions(theme: theme)

                        if store.profiles.isEmpty {
                            emptyStateCard(theme: theme)
                        } else {
                            savedTVsSection(theme: theme)
                        }

                        if showsDiscoverySection {
                            discoverySection(theme: theme)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                    .padding(.top, isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md)
                    .padding(.bottom, RemoteiOSSpacing.huge)
                }
                .scrollContentBackground(.hidden)
                .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
                .accessibilityIdentifier("tvManagerContent")
            }
            .navigationTitle("TV Manager")
            .toolbar {
                if path.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            dismiss()
                        }
                        .accessibilityIdentifier("tvManager.doneButton")
                    }
                }
            }
            .navigationDestination(for: TVManagerRoute.self) { route in
                switch route {
                case .add(let prefill):
                    ProfileEditorView(
                        existingProfile: nil,
                        prefill: prefill,
                        defaultPrefersTLS: appSettings.prefersTLSByDefault
                    ) { profile, shouldConnect in
                        if shouldConnect {
                            Task { @MainActor in
                                _ = await store.connect(to: profile)
                            }
                        }
                    }
                case .edit(let profile):
                    ProfileEditorView(
                        existingProfile: profile,
                        prefill: nil,
                        defaultPrefersTLS: appSettings.prefersTLSByDefault
                    ) { updated, shouldConnect in
                        if shouldConnect {
                            Task { @MainActor in
                                _ = await store.connect(to: updated)
                            }
                        }
                    }
                case .diagnostics:
                    DiagnosticsView()
                }
            }
        }
        .alert(
            "Delete TV?",
            isPresented: $showDeleteConfirmation,
            presenting: profilePendingDeletion
        ) { profile in
            Button("Delete", role: .destructive) {
                deleteHapticTrigger += 1
                Task { @MainActor in
                    await store.deleteProfile(id: profile.id)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { profile in
            Text("This removes \(profile.name) and its saved pairing from this device.")
        }
        .onChange(of: store.isDiscoveringTVs) { oldValue, newValue in
            if newValue {
                scanCompleted = false
            } else if oldValue {
                scanCompleted = true
            }
        }
        .onDisappear {
            Task { @MainActor in
                await store.stopDiscovery()
            }
        }
        .presentationBackground {
            Color(uiColor: .systemGroupedBackground)
        }
        .remoteSensoryFeedback(
            .release,
            trigger: deleteHapticTrigger,
            condition: { $0 != $1 }
        )
        #if DEBUG
        .debugAccessibilityOverrides()
        #endif
    }

    // MARK: - Visibility

    private var showsPairingCard: Bool {
        if store.lastError != nil {
            return true
        }
        switch store.connectionState {
        case .disconnected:
            return false
        case .connecting, .pairingPromptWaiting, .connected, .reconnecting, .failed:
            return true
        }
    }

    private var showsDiscoverySection: Bool {
        store.isDiscoveringTVs || !store.discoveredTVs.isEmpty || scanCompleted
    }

    private func isConnecting(to profile: TVProfile) -> Bool {
        guard profile.id == store.activeProfile?.id else { return false }
        switch store.connectionState {
        case .connecting, .pairingPromptWaiting, .reconnecting:
            return true
        case .disconnected, .connected, .failed:
            return false
        }
    }

    // MARK: - Header actions

    @ViewBuilder
    private func headerActions(theme: RemoteiOSTheme) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    if !store.profiles.isEmpty {
                        addButton(theme: theme)
                    }
                    scanButton(theme: theme)
                    diagnosticsButton(theme: theme)
                }
            } else {
                VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                        if !store.profiles.isEmpty {
                            addButton(theme: theme)
                        }
                        scanButton(theme: theme)
                    }
                    diagnosticsButton(theme: theme)
                }
            }
        }
    }

    private func addButton(theme: RemoteiOSTheme) -> some View {
        Button {
            path.append(.add(prefill: nil))
        } label: {
            TVManagerActionLabel(
                title: String(localized: "Add TV"),
                systemImage: "plus",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassPrimary)
        .accessibilityHint(Text("Opens the form to add a TV"))
        .accessibilityIdentifier("tvManager.addButton")
    }

    private func scanButton(theme: RemoteiOSTheme) -> some View {
        Button {
            store.startDiscovery()
        } label: {
            TVManagerActionLabel(
                title: store.isDiscoveringTVs
                    ? String(localized: "Scanning…")
                    : String(localized: "Scan Local Network"),
                systemImage: "wifi",
                theme: theme,
                isLoading: store.isDiscoveringTVs
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassControl)
        .disabled(store.isDiscoveringTVs)
        .accessibilityLabel(Text("Scan Local Network"))
        .accessibilityHint(Text("Searches the local network with Bonjour for LG TVs"))
        .accessibilityIdentifier("tvManager.scanButton")
    }

    private func diagnosticsButton(theme: RemoteiOSTheme) -> some View {
        Button {
            path.append(.diagnostics)
        } label: {
            TVManagerActionLabel(
                title: String(localized: "Diagnostics"),
                systemImage: "doc.text.magnifyingglass",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassControl)
        .accessibilityHint(Text("Opens privacy-safe connection diagnostics"))
        .accessibilityIdentifier("tvManager.diagnosticsButton")
    }

    // MARK: - Saved TVs

    private func savedTVsSection(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            ShellSectionHeader(title: "Saved TVs")
            VStack(spacing: RemoteiOSSpacing.sm) {
                ForEach(Array(store.profiles.enumerated()), id: \.element.id) { pair in
                    profileCard(
                        pair.element,
                        index: pair.offset,
                        theme: theme
                    )
                }
            }
        }
    }

    private func profileCard(
        _ profile: TVProfile,
        index: Int,
        theme: RemoteiOSTheme
    ) -> some View {
        let isActive = profile.id == store.activeProfile?.id
        let isConnected = isActive && store.connectionState == .connected
        let isConnectingToProfile = isConnecting(to: profile)
        return VStack(
            alignment: .leading,
            spacing: isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md
        ) {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.sm) {
                    Text(verbatim: profile.name)
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: RemoteiOSSpacing.sm)
                    VStack(alignment: .trailing, spacing: RemoteiOSSpacing.xs) {
                        if isActive {
                            TVManagerBadge(
                                text: String(localized: "Active"),
                                theme: theme,
                                tint: theme.accentColor
                            )
                        }
                        if isConnected {
                            TVManagerBadge(
                                text: String(localized: "Connected"),
                                theme: theme,
                                tint: theme.colors.success
                            )
                        }
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.sm) {
                    Text(verbatim: "\(profile.host):\(profile.port)")
                        .font(RemoteiOSTypography.numericBody)
                        .foregroundStyle(theme.colors.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer(minLength: RemoteiOSSpacing.sm)
                    TVManagerBadge(
                        text: profile.useTLS ? "wss" : "ws",
                        theme: theme
                    )
                }

                if let mac = profile.macAddress, !mac.isEmpty {
                    HStack(spacing: RemoteiOSSpacing.xs) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(RemoteiOSTypography.caption)
                            .foregroundStyle(theme.colors.secondaryText)
                            .accessibilityHidden(true)
                        Text("Wake-on-LAN")
                            .font(RemoteiOSTypography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.secondaryText)
                        Text(verbatim: mac)
                            .font(RemoteiOSTypography.numericCaption)
                            .foregroundStyle(theme.colors.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }

                if let lastConnectedAt = profile.lastConnectedAt {
                    Text(
                        "Last connected \(lastConnectedAt.formatted(date: .abbreviated, time: .shortened))"
                    )
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("tvManager.profile.\(index)")

            profileActions(
                profile,
                index: index,
                isConnected: isConnected,
                isConnecting: isConnectingToProfile,
                theme: theme
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(
            padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding
        )
    }

    @ViewBuilder
    private func profileActions(
        _ profile: TVProfile,
        index: Int,
        isConnected: Bool,
        isConnecting: Bool,
        theme: RemoteiOSTheme
    ) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: RemoteiOSSpacing.sm) {
                connectButton(
                    profile,
                    index: index,
                    isConnected: isConnected,
                    isConnecting: isConnecting,
                    theme: theme
                )
                HStack(spacing: RemoteiOSSpacing.sm) {
                    editButton(profile, index: index, theme: theme)
                    deleteButton(profile, index: index, theme: theme)
                }
            }
        } else {
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                HStack(spacing: RemoteiOSSpacing.sm) {
                    connectButton(
                        profile,
                        index: index,
                        isConnected: isConnected,
                        isConnecting: isConnecting,
                        theme: theme
                    )
                    editButton(profile, index: index, theme: theme)
                    deleteButton(profile, index: index, theme: theme)
                }
            }
        }
    }

    private func connectButton(
        _ profile: TVProfile,
        index: Int,
        isConnected: Bool,
        isConnecting: Bool,
        theme: RemoteiOSTheme
    ) -> some View {
        Button {
            if isConnected {
                Task { @MainActor in
                    await store.disconnect()
                }
            } else {
                Task { @MainActor in
                    _ = await store.connect(to: profile)
                }
            }
        } label: {
            TVManagerActionLabel(
                title: connectButtonTitle(
                    isConnected: isConnected,
                    isConnecting: isConnecting
                ),
                systemImage: isConnected ? "wifi.slash" : "wifi",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(isConnected ? .glassControl : .glassPrimary)
        .disabled(isConnecting)
        .accessibilityLabel(
            Text(
                verbatim: connectButtonTitle(
                    isConnected: isConnected,
                    isConnecting: isConnecting
                )
            )
        )
        .accessibilityHint(
            Text(
                verbatim: isConnected
                    ? String(localized: "Disconnects from this TV")
                    : String(localized: "Connects to this TV and starts pairing")
            )
        )
        .accessibilityIdentifier("tvManager.connect.\(index)")
    }

    private func connectButtonTitle(isConnected: Bool, isConnecting: Bool) -> String {
        if isConnected {
            return String(localized: "Disconnect")
        }
        if isConnecting {
            return String(localized: "Connecting…")
        }
        return String(localized: "Connect")
    }

    private func editButton(
        _ profile: TVProfile,
        index: Int,
        theme: RemoteiOSTheme
    ) -> some View {
        Button {
            path.append(.edit(profile))
        } label: {
            TVManagerActionLabel(
                title: String(localized: "Edit"),
                systemImage: "pencil",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassControl)
        .accessibilityHint(Text("Edits this TV profile"))
        .accessibilityIdentifier("tvManager.edit.\(index)")
    }

    private func deleteButton(
        _ profile: TVProfile,
        index: Int,
        theme: RemoteiOSTheme
    ) -> some View {
        Button {
            profilePendingDeletion = profile
            showDeleteConfirmation = true
        } label: {
            TVManagerActionLabel(
                title: String(localized: "Delete"),
                systemImage: "trash",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassTintedDestructive)
        .accessibilityHint(Text("Removes this TV from this device"))
        .accessibilityIdentifier("tvManager.delete.\(index)")
    }

    private func emptyStateCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
                HStack(spacing: RemoteiOSSpacing.sm) {
                    Image(systemName: "tv")
                        .font(RemoteiOSTypography.subheadline)
                        .foregroundStyle(theme.colors.secondaryText)
                        .accessibilityHidden(true)
                    Text("No TVs saved")
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                }
                Text("Add your LG webOS TV to get started.")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                addButton(theme: theme)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(
            padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding
        )
    }

    // MARK: - Optional Bonjour discovery

    private func discoverySection(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            ShellSectionHeader(title: "Nearby TVs")

            if store.isDiscoveringTVs {
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
                    HStack(spacing: RemoteiOSSpacing.sm) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(theme.accentColor)
                        Text("Scanning local network…")
                            .font(RemoteiOSTypography.subheadline)
                            .foregroundStyle(theme.colors.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("tvManager.scanningStatus")
                    }
                    stopScanButton(theme: theme)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .remoteCardSurface(
                    padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding
                )
            }

            if !store.discoveredTVs.isEmpty {
                VStack(spacing: RemoteiOSSpacing.sm) {
                    ForEach(store.discoveredTVs) { tv in
                        discoveredCard(tv, theme: theme)
                    }
                }
            } else if scanCompleted && !store.isDiscoveringTVs {
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    Text("No TVs found on the local network")
                        .font(RemoteiOSTypography.subheadline.weight(.semibold))
                        .foregroundStyle(theme.colors.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("LG webOS TVs do not always advertise over Bonjour. Allow Local Network access when prompted; if access was denied earlier, enable RemoteiOS in Settings > Privacy & Security > Local Network. Make sure both devices share the same network, or add the TV manually with its IPv4 address.")
                        .font(RemoteiOSTypography.footnote)
                        .foregroundStyle(theme.colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .remoteCardSurface(padding: RemoteiOSSpacing.md)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("tvManager.scanEmptyHint")
            }
        }
    }

    private func stopScanButton(theme: RemoteiOSTheme) -> some View {
        Button {
            Task { @MainActor in
                await store.stopDiscovery()
            }
        } label: {
            TVManagerActionLabel(
                title: String(localized: "Stop Scan"),
                systemImage: "stop.circle",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassControl)
        .accessibilityLabel(Text("Stop Scan"))
        .accessibilityHint(Text("Stops searching the local network"))
        .accessibilityIdentifier("tvManager.stopScanButton")
    }

    private func discoveredCard(_ tv: DiscoveredTV, theme: RemoteiOSTheme) -> some View {
        let endpoint: String? = {
            guard let host = tv.host, !host.isEmpty else { return nil }
            if let port = tv.port {
                return "\(host):\(port)"
            }
            return host
        }()
        return VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            Text(verbatim: tv.name)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            if let endpoint {
                Text(verbatim: endpoint)
                    .font(RemoteiOSTypography.numericBody)
                    .foregroundStyle(theme.colors.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Text("Address not resolved")
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                Button {
                    path.append(.add(prefill: tv))
                } label: {
                    TVManagerActionLabel(
                        title: String(localized: "Add"),
                        systemImage: "plus",
                        theme: theme
                    )
                }
                .buttonStyle(.plain)
                .remoteHitTarget()
                .remoteGlass(.glassPrimary)
                .accessibilityLabel(Text("Add \(tv.name)"))
                .accessibilityHint(
                    Text(
                        verbatim: endpoint == nil
                            ? String(localized: "Opens the add form with this TV's name")
                            : String(localized: "Opens the add form prefilled with this TV's details")
                    )
                )
                .accessibilityIdentifier("tvManager.discovered.\(tv.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: RemoteiOSSpacing.md)
    }
}
