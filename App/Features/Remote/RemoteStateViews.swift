// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import SwiftUI
import WebOSClient

// MARK: - Empty state

/// Static onboarding card shown when no TV profile is configured.
struct RemoteEmptyStateCard: View {
    let theme: RemoteiOSTheme

    var body: some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Image(systemName: "tv")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .accessibilityHidden(true)
                Text("No TV configured")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
            }
            Text("Add your LG webOS TV in TV Manager to get started.")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("remote.statusCard")
    }
}

// MARK: - Active TV summary

/// Static semantic status card summarizing the active TV during non-connected
/// lifecycle states (disconnected, connecting, failed).
struct RemoteTVSummaryCard: View {
    let profile: TVProfile
    let status: ShellConnectionStatus
    let theme: RemoteiOSTheme
    var badge: String?
    var badgeTint: Color?
    var note: LocalizedStringKey?

    var body: some View {
        let statusTint = status.tint(in: theme)
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            Text("Active TV")
                .font(RemoteiOSTypography.caption.weight(.semibold))
                .foregroundStyle(theme.colors.tertiaryText)
            Text(verbatim: profile.name)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: "\(profile.host):\(profile.port)")
                .font(RemoteiOSTypography.numericCaption)
                .foregroundStyle(theme.colors.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Rectangle()
                .fill(theme.colors.separator)
                .frame(height: 1)
                .accessibilityHidden(true)

            HStack(spacing: RemoteiOSSpacing.sm) {
                ShellStatusIndicator(status: status, tint: statusTint)
                Text(status.label)
                    .font(RemoteiOSTypography.subheadline.weight(.semibold))
                    .foregroundStyle(statusTint)
                Spacer(minLength: RemoteiOSSpacing.sm)
                if let badge {
                    Text(verbatim: badge)
                        .font(RemoteiOSTypography.caption.weight(.semibold))
                        .foregroundStyle(badgeTint ?? theme.colors.secondaryText)
                        .padding(.horizontal, RemoteiOSSpacing.sm)
                        .padding(.vertical, RemoteiOSSpacing.xs)
                        .background(
                            (badgeTint ?? theme.colors.secondaryText).opacity(0.18),
                            in: Capsule()
                        )
                }
            }

            if let note {
                Text(note)
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("remote.statusCard")
    }
}

// MARK: - Pairing prompt

/// Static card with an updating pairing countdown driven by the store deadline.
struct RemotePairingCard: View {
    let profileName: String?
    let deadline: Date?
    let theme: RemoteiOSTheme

    var body: some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            HStack(alignment: .top, spacing: RemoteiOSSpacing.sm) {
                Image(systemName: "key.fill")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.accentColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    Text("Accept the pairing request on your TV")
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    if let profileName, !profileName.isEmpty {
                        Text(verbatim: profileName)
                            .font(RemoteiOSTypography.footnote)
                            .foregroundStyle(theme.colors.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Text("Confirm the pairing prompt on the TV screen to finish connecting.")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Rectangle()
                .fill(theme.colors.separator)
                .frame(height: 1)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.sm) {
                Text("Time remaining")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                Spacer(minLength: RemoteiOSSpacing.sm)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let countdown = Self.formattedCountdown(
                        deadline: deadline,
                        at: context.date
                    )
                    Text(verbatim: countdown)
                        .font(RemoteiOSTypography.numericTitle)
                        .foregroundStyle(theme.colors.primaryText)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Pairing time remaining"))
                        .accessibilityValue(Text(verbatim: countdown))
                        .accessibilityIdentifier("remote.pairingCountdown")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("remote.statusCard")
    }

    static func formattedCountdown(deadline: Date?, at date: Date) -> String {
        let remaining = max(0, deadline?.timeIntervalSince(date) ?? 0)
        let totalSeconds = Int(remaining)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - Reconnecting

/// Static card describing the current reconnect attempt and next retry delay.
struct RemoteReconnectingCard: View {
    let attempt: Int
    let nextDelaySeconds: Double
    let theme: RemoteiOSTheme

    var body: some View {
        let status = ShellConnectionStatus.reconnecting
        let tint = status.tint(in: theme)
        let delay = max(0, Int(nextDelaySeconds.rounded(.up)))
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Circle()
                    .fill(theme.colors.warning)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                Text("Reconnecting…")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(tint)
            }
            Text(verbatim: "Attempt \(attempt), retrying in \(delay)s")
                .font(RemoteiOSTypography.numericBody)
                .foregroundStyle(theme.colors.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text("Controls return when reconnected.")
                .font(RemoteiOSTypography.footnote)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("remote.statusCard")
    }
}

// MARK: - Pinned apps grid

/// 2-column grid of pinned TV app tiles (4 = 2x2 or 6 = 2x3) replacing the
/// old connected TV summary card at the top of the Remote screen.
struct RemotePinnedAppsGrid: View {
    @Environment(WebOSStore.self) private var store
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.isCompactHeight) private var isCompactHeight

    let theme: RemoteiOSTheme
    let isConnected: Bool
    let onEditPinnedApps: () -> Void

    @State private var pressTick = 0

    private var tileCount: Int {
        AppSettings.normalizePinnedAppTileCount(appSettings.pinnedAppTileCount)
    }

    private var visiblePinnedIDs: [String] {
        Array(appSettings.pinnedAppIDs.prefix(tileCount))
    }

    private var appsByID: [String: AppInfo] {
        Dictionary(store.tvState.apps.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var columns: [GridItem] {
        [
            GridItem(.flexible(), spacing: RemoteiOSLayout.glassClusterSpacing),
            GridItem(.flexible(), spacing: RemoteiOSLayout.glassClusterSpacing)
        ]
    }

    private var tileHeight: CGFloat {
        isCompactHeight ? 50 : 56
    }

    var body: some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Text("Pinned Apps")
                    .font(RemoteiOSTypography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.tertiaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: RemoteiOSSpacing.sm)
                Button {
                    onEditPinnedApps()
                } label: {
                    HStack(spacing: RemoteiOSSpacing.xs) {
                        Image(systemName: "pencil")
                            .font(RemoteiOSTypography.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("Edit")
                            .font(RemoteiOSTypography.caption.weight(.semibold))
                    }
                    .foregroundStyle(theme.accentColor)
                    .padding(.horizontal, RemoteiOSSpacing.sm)
                    .padding(.vertical, RemoteiOSSpacing.xs)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Edit Pinned Apps"))
                .accessibilityHint(Text("Choose which apps appear in the Remote grid and switch between 4 or 6 tiles"))
                .accessibilityIdentifier("remote.editPinnedAppsButton")
            }

            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                LazyVGrid(columns: columns, spacing: RemoteiOSLayout.glassClusterSpacing) {
                    ForEach(0..<tileCount, id: \.self) { index in
                        if index < visiblePinnedIDs.count {
                            let appID = visiblePinnedIDs[index]
                            if let app = appsByID[appID] {
                                filledTile(app: app)
                            } else {
                                missingAppTile(appID: appID)
                            }
                        } else {
                            emptySlotTile(index: index)
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("remote.pinnedAppsGrid")
        }
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }

    private func filledTile(app: AppInfo) -> some View {
        let isForeground = store.tvState.foregroundAppID == app.id
        let shape = RemoteiOSShape.card
        return Button {
            guard isConnected else { return }
            pressTick &+= 1
            Task {
                _ = await store.sendCommand(.launchApp(id: app.id))
            }
        } label: {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Image(systemName: isForeground ? "play.rectangle.fill" : "app.fill")
                    .font(RemoteiOSTypography.subheadline.weight(.semibold))
                    .foregroundStyle(isForeground ? theme.colors.primaryText : theme.colors.secondaryText)
                    .accessibilityHidden(true)
                Text(verbatim: app.title)
                    .font(RemoteiOSTypography.subheadline.weight(.semibold))
                    .foregroundStyle(theme.colors.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, RemoteiOSSpacing.md)
            .padding(.vertical, RemoteiOSSpacing.xs)
            .frame(maxWidth: .infinity, minHeight: tileHeight, alignment: .leading)
            .contentShape(shape)
        }
        .buttonStyle(
            RemoteGlassButtonStyle(
                token: isForeground ? .glassPrimary : .glassControl,
                shape: shape,
                isEnabled: isConnected
            )
        )
        .contentShape(shape)
        .disabled(!isConnected)
        .opacity(isConnected ? 1 : 0.5)
        .contextMenu {
            Button(role: .destructive) {
                appSettings.togglePinnedApp(app.id)
            } label: {
                Label("Unpin", systemImage: "pin.slash")
            }
            Button {
                onEditPinnedApps()
            } label: {
                Label("Edit Pinned Apps", systemImage: "pencil")
            }
        }
        .accessibilityLabel(Text(verbatim: app.title))
        .accessibilityValue(isForeground ? Text("Active") : Text(""))
        .accessibilityHint(Text("Launches \(app.title) on the TV"))
        .accessibilityIdentifier("remote.pinnedApp.\(app.id)")
    }

    private func missingAppTile(appID: String) -> some View {
        let shape = RemoteiOSShape.card
        let fallbackName = Self.fallbackTitle(for: appID)
        return Button {
            onEditPinnedApps()
        } label: {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Image(systemName: "app.dashed")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.tertiaryText)
                    .accessibilityHidden(true)
                Text(verbatim: fallbackName)
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, RemoteiOSSpacing.md)
            .padding(.vertical, RemoteiOSSpacing.xs)
            .frame(maxWidth: .infinity, minHeight: tileHeight, alignment: .leading)
            .contentShape(shape)
        }
        .buttonStyle(
            RemoteGlassButtonStyle(
                token: .glassControl,
                shape: shape,
                isEnabled: true
            )
        )
        .contentShape(shape)
        .opacity(0.75)
        .contextMenu {
            Button(role: .destructive) {
                appSettings.togglePinnedApp(appID)
            } label: {
                Label("Unpin", systemImage: "pin.slash")
            }
            Button {
                onEditPinnedApps()
            } label: {
                Label("Edit Pinned Apps", systemImage: "pencil")
            }
        }
        .accessibilityLabel(Text(verbatim: fallbackName))
        .accessibilityValue(Text("Unavailable"))
        .accessibilityHint(Text("Opens Pinned Apps to manage this slot"))
        .accessibilityIdentifier("remote.pinnedApp.\(appID)")
    }

    private func emptySlotTile(index: Int) -> some View {
        let shape = RemoteiOSShape.card
        return Button {
            onEditPinnedApps()
        } label: {
            HStack(spacing: RemoteiOSSpacing.xs) {
                Image(systemName: "plus")
                    .font(RemoteiOSTypography.subheadline.weight(.semibold))
                    .foregroundStyle(theme.colors.secondaryText)
                    .accessibilityHidden(true)
                Text("Pin App")
                    .font(RemoteiOSTypography.subheadline.weight(.medium))
                    .foregroundStyle(theme.colors.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, RemoteiOSSpacing.md)
            .padding(.vertical, RemoteiOSSpacing.xs)
            .frame(maxWidth: .infinity, minHeight: tileHeight, alignment: .center)
            .overlay {
                shape.stroke(
                    theme.cardBorderColor,
                    style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                )
                .accessibilityHidden(true)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Pin App"))
        .accessibilityHint(Text("Opens Pinned Apps to add an app to slot \(index + 1)"))
        .accessibilityIdentifier("remote.pinSlot.\(index)")
    }

    static func fallbackTitle(for appID: String) -> String {
        let tail = appID.split(separator: ".").last.map(String.init) ?? appID
        return tail.isEmpty ? appID : tail
    }
}

// MARK: - Pinned apps picker sheet

/// Reusable sheet shared between Remote and Settings to choose 4 or 6 pinned
/// app tiles and pin/unpin installed TV apps (including removing stale IDs).
struct PinnedAppsPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WebOSStore.self) private var store
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice

    private var tileCountBinding: Binding<Int> {
        Binding(
            get: { appSettings.pinnedAppTileCount },
            set: { appSettings.pinnedAppTileCount = $0 }
        )
    }

    private var appsByID: [String: AppInfo] {
        Dictionary(store.tvState.apps.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var isAtCapacity: Bool {
        appSettings.pinnedAppIDs.count >= appSettings.pinnedAppTileCount
    }

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        NavigationStack {
            List {
                Section {
                    Picker("Tile Count", selection: tileCountBinding) {
                        Text("4 Tiles").tag(4)
                        Text("6 Tiles").tag(6)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("pinnedAppsPicker.tileCountPicker")
                } header: {
                    Text("Grid Size")
                } footer: {
                    Text("Shows a 2×2 or 2×3 quick-launch grid at the top of the Remote screen.")
                }

                Section {
                    if appSettings.pinnedAppIDs.isEmpty {
                        Text("No apps pinned yet. Select apps below to pin them.")
                            .font(RemoteiOSTypography.subheadline)
                            .foregroundStyle(theme.colors.secondaryText)
                    } else {
                        ForEach(Array(appSettings.pinnedAppIDs.enumerated()), id: \.element) { index, appID in
                            pinnedRow(index: index, appID: appID, theme: theme)
                        }
                    }
                } header: {
                    Text("Pinned (\(appSettings.pinnedAppIDs.count) of \(appSettings.pinnedAppTileCount))")
                } footer: {
                    if appSettings.pinnedAppIDs.count > appSettings.pinnedAppTileCount {
                        Text("Extra pinned apps stay saved and appear if you switch to 6 tiles.")
                    }
                }

                Section {
                    if store.tvState.apps.isEmpty {
                        Text("Connect to your TV to load installed apps.")
                            .font(RemoteiOSTypography.subheadline)
                            .foregroundStyle(theme.colors.secondaryText)
                    } else {
                        ForEach(store.tvState.apps) { app in
                            availableAppRow(app: app, theme: theme)
                        }
                    }
                } header: {
                    Text("Available Apps")
                } footer: {
                    if !store.tvState.apps.isEmpty && isAtCapacity {
                        Text("Unpin an app or switch to 6 tiles to add more.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background {
                RemoteiOSBackdrop()
                    .ignoresSafeArea()
            }
            .accessibilityIdentifier("pinnedAppsPicker.content")
            .navigationTitle("Pinned Apps")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("pinnedAppsPicker.doneButton")
                }
            }
        }
        .tint(theme.accentColor)
    }

    private func pinnedRow(index: Int, appID: String, theme: RemoteiOSTheme) -> some View {
        let resolved = appsByID[appID]
        let title = resolved?.title ?? RemotePinnedAppsGrid.fallbackTitle(for: appID)
        let isHiddenByCap = index >= appSettings.pinnedAppTileCount
        return HStack(spacing: RemoteiOSSpacing.md) {
            Image(systemName: resolved != nil ? "app.fill" : "app.dashed")
                .foregroundStyle(resolved != nil ? theme.accentColor : theme.colors.tertiaryText)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(RemoteiOSTypography.body)
                    .foregroundStyle(theme.colors.primaryText)
                if resolved == nil {
                    Text("Not in current TV app list")
                        .font(RemoteiOSTypography.caption)
                        .foregroundStyle(theme.colors.secondaryText)
                } else if isHiddenByCap {
                    Text("Hidden with \(appSettings.pinnedAppTileCount) tiles")
                        .font(RemoteiOSTypography.caption)
                        .foregroundStyle(theme.colors.secondaryText)
                }
            }
            Spacer(minLength: RemoteiOSSpacing.sm)
            Button(role: .destructive) {
                appSettings.togglePinnedApp(appID)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.error)
                    .frame(
                        minWidth: RemoteiOSLayout.minimumHitTarget,
                        minHeight: RemoteiOSLayout.minimumHitTarget
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Unpin \(title)"))
        }
    }

    private func availableAppRow(app: AppInfo, theme: RemoteiOSTheme) -> some View {
        let isPinned = appSettings.isAppPinned(app.id)
        let canToggle = isPinned || !isAtCapacity
        return Button {
            guard canToggle else { return }
            appSettings.togglePinnedApp(app.id)
        } label: {
            HStack(spacing: RemoteiOSSpacing.md) {
                Image(systemName: isPinned ? "pin.fill" : "app")
                    .foregroundStyle(isPinned ? theme.accentColor : theme.colors.secondaryText)
                    .accessibilityHidden(true)
                Text(verbatim: app.title)
                    .font(RemoteiOSTypography.body)
                    .foregroundStyle(theme.colors.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isPinned {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(theme.accentColor)
                        .accessibilityHidden(true)
                } else if canToggle {
                    Image(systemName: "plus.circle")
                        .foregroundStyle(theme.colors.secondaryText)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canToggle)
        .opacity(canToggle ? 1 : 0.45)
        .accessibilityLabel(Text(verbatim: app.title))
        .accessibilityAddTraits(isPinned ? .isSelected : [])
        .accessibilityHint(
            isPinned
                ? Text("Unpins \(app.title)")
                : Text("Pins \(app.title) to the Remote grid")
        )
        .accessibilityIdentifier("pinnedAppsPicker.app.\(app.id)")
    }
}
