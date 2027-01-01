// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import SwiftUI
import UIKit
import WebOSClient

// MARK: - Filtering and grouping

/// Deterministic, locale-aware filtering and grouping for the Apps tab.
enum AppsListFilter {
    static func normalizedQuery(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func matches(_ query: String, fields: [String]) -> Bool {
        fields.contains { field in
            field.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    static func filteredInputs(_ inputs: [InputInfo], query: String) -> [InputInfo] {
        let trimmed = normalizedQuery(query)
        let matching: [InputInfo]
        if trimmed.isEmpty {
            matching = inputs
        } else {
            matching = inputs.filter { input in
                matches(trimmed, fields: [input.label, input.id])
            }
        }
        return matching.sorted { lhs, rhs in
            if lhs.isConnected != rhs.isConnected {
                return lhs.isConnected
            }
            let comparison = lhs.label.localizedCaseInsensitiveCompare(rhs.label)
            if comparison != .orderedSame {
                return comparison == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    static func filteredApps(_ apps: [AppInfo], query: String) -> [AppInfo] {
        let trimmed = normalizedQuery(query)
        let matching: [AppInfo]
        if trimmed.isEmpty {
            matching = apps
        } else {
            matching = apps.filter { app in
                matches(trimmed, fields: [app.title])
            }
        }
        return matching.sorted { lhs, rhs in
            let comparison = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
            if comparison != .orderedSame {
                return comparison == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    static func appGroups(_ apps: [AppInfo], isSearching: Bool) -> [AppGroup] {
        let sortedApps = apps.sorted { lhs, rhs in
            let comparison = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
            if comparison != .orderedSame {
                return comparison == .orderedAscending
            }
            return lhs.id < rhs.id
        }
        guard !sortedApps.isEmpty else { return [] }
        if isSearching {
            return [
                AppGroup(
                    id: "search-results",
                    header: String(localized: "Apps"),
                    apps: sortedApps
                )
            ]
        }

        var buckets: [String: [AppInfo]] = [:]
        for app in sortedApps {
            let trimmedTitle = app.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let key: String
            if let first = trimmedTitle.first, first.isLetter {
                key = String(first).uppercased()
            } else {
                key = "#"
            }
            buckets[key, default: []].append(app)
        }

        let orderedKeys = buckets.keys.sorted { lhs, rhs in
            if lhs == "#" { return false }
            if rhs == "#" { return true }
            return lhs < rhs
        }
        return orderedKeys.map { key in
            AppGroup(id: key, header: key, apps: buckets[key] ?? [])
        }
    }

    static func isInputForeground(_ input: InputInfo, foregroundAppID: String?) -> Bool {
        guard let foregroundAppID else { return false }
        if foregroundAppID == input.id { return true }
        if let appID = input.appID, foregroundAppID == appID { return true }
        return false
    }
}

struct AppGroup: Identifiable, Equatable {
    let id: String
    let header: String
    let apps: [AppInfo]
}

// MARK: - Search field

struct AppsSearchField: View {
    @Binding var text: String
    let theme: RemoteiOSTheme
    let isCompactHeight: Bool

    var body: some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Image(systemName: "magnifyingglass")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .accessibilityHidden(true)

                TextField("Search apps and inputs", text: $text)
                    .textFieldStyle(.plain)
                    .font(RemoteiOSTypography.body)
                    .foregroundStyle(theme.colors.primaryText)
                    .tint(theme.accentColor)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
                    .accessibilityLabel(Text("Search apps and inputs"))
                    .accessibilityIdentifier("apps.searchField")

                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(RemoteiOSTypography.headline)
                            .foregroundStyle(theme.colors.secondaryText)
                            .frame(
                                width: RemoteiOSLayout.minimumHitTarget,
                                height: RemoteiOSLayout.minimumHitTarget
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .remoteHitTarget()
                    .accessibilityLabel(Text("Clear search"))
                    .accessibilityHint(Text("Clears the current search"))
                    .accessibilityIdentifier("apps.clearSearchButton")
                }
            }
            .padding(.leading, RemoteiOSSpacing.md)
            .padding(.trailing, text.isEmpty ? RemoteiOSSpacing.md : RemoteiOSSpacing.xs)
            .padding(.vertical, isCompactHeight ? 0 : RemoteiOSSpacing.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .remoteGlass(.glassControl, in: Capsule())
        }
    }
}

// MARK: - Headers and badges

struct AppsGroupHeader: View {
    let title: String

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        Text(verbatim: title)
            .font(RemoteiOSTypography.headline)
            .foregroundStyle(theme.colors.primaryText)
            .accessibilityAddTraits(.isHeader)
    }
}

struct AppsStatusBadge: View {
    let title: LocalizedStringKey
    let systemImage: String?
    let tint: Color
    let theme: RemoteiOSTheme

    var body: some View {
        HStack(spacing: RemoteiOSSpacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(RemoteiOSTypography.caption)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(RemoteiOSTypography.caption.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, RemoteiOSSpacing.sm)
        .padding(.vertical, RemoteiOSSpacing.xs)
        .background(theme.colors.elevatedFill, in: Capsule())
        .overlay {
            Capsule()
                .stroke(
                    tint.opacity(0.6),
                    lineWidth: theme.contrast == .increased ? 2 : 1
                )
        }
    }
}

// MARK: - Tiles

private enum AppsTileStyle {
    /// Matches `RemoteiOSShape.card`'s 20pt minimum corner radius.
    static let cornerRadius: CGFloat = 20
}

/// Applies native interactive Liquid Glass press/hold/drag feedback to
/// full-card Apps tiles while keeping the active accent border highlight.
/// The native `.glass` button style owns the glass surface (never nest
/// `.remoteGlass` or `.glassEffect` inside it) and uses the rounded card
/// border shape. When Reduce Transparency is enabled, falls back to the
/// design-system opaque glass treatment so tiles stay solid with a hairline
/// border and no translucent material.
private struct AppsTileButtonStyleModifier: ViewModifier {
    let token: GlassToken
    let theme: RemoteiOSTheme
    let isEnabled: Bool
    let isActive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var activeGlass: Glass {
        let isDark = colorScheme == .dark
        let tintOpacity: Double
        if colorSchemeContrast == .increased {
            tintOpacity = 0.42
        } else {
            tintOpacity = isDark ? 0.24 : 0.18
        }
        return .regular.tint(theme.accentColor.opacity(tintOpacity)).interactive()
    }

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        let isIncreased = colorSchemeContrast == .increased
        let borderShape = RoundedRectangle(
            cornerRadius: AppsTileStyle.cornerRadius,
            style: .continuous
        )
        Group {
            if reduceTransparency {
                content.buttonStyle(
                    RemoteGlassButtonStyle(
                        token: token,
                        shape: RemoteiOSShape.card,
                        isEnabled: isEnabled
                    )
                )
            } else {
                content
                    .buttonStyle(.glass(isActive ? activeGlass : theme.glass(token)))
                    .buttonBorderShape(.roundedRectangle(radius: AppsTileStyle.cornerRadius))
            }
        }
        .overlay {
            if isActive && !reduceTransparency {
                // Subtle diagonal specular sheen gives the active card
                // dimensional Liquid Glass depth instead of a flat slab (M5.64).
                borderShape
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.18 : 0.42),
                                Color.white.opacity(isDark ? 0.04 : 0.10),
                                Color.clear,
                                theme.accentColor.opacity(isDark ? 0.14 : 0.08)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if isActive {
                // Directional specular rim highlights the accent without
                // flattening the glass edge into a dull uniform outline (M5.64).
                borderShape
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isIncreased ? 0.90 : (isDark ? 0.58 : 0.85)),
                                theme.accentColor.opacity(isIncreased ? 1.0 : (isDark ? 0.72 : 0.62)),
                                theme.accentColor.opacity(isIncreased ? 0.85 : (isDark ? 0.42 : 0.34)),
                                Color.white.opacity(isIncreased ? 0.55 : (isDark ? 0.28 : 0.48))
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isIncreased ? 2.5 : 1.5
                    )
                    .allowsHitTesting(false)
            }
        }
        .shadow(
            color: isActive && !reduceTransparency
                ? (isDark ? theme.accentColor.opacity(0.24) : Color.black.opacity(0.12))
                : .clear,
            radius: isDark ? 10 : 8,
            x: 0,
            y: isDark ? 4 : 5
        )
    }
}

struct AppsInputTile: View {
    let input: InputInfo
    let isForeground: Bool
    let isTVConnected: Bool
    let theme: RemoteiOSTheme
    let isCompactHeight: Bool

    @Environment(WebOSStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var tapTick = 0

    private var isEnabled: Bool {
        isTVConnected && input.isConnected
    }

    private var minHeight: CGFloat {
        isCompactHeight ? 96 : 112
    }

    var body: some View {
        let shape = RemoteiOSShape.card
        let token: GlassToken = isForeground ? .glassPrimary : .glassControl
        Button {
            tapTick &+= 1
            Task {
                _ = await store.sendCommand(.switchInput(id: input.id))
            }
        } label: {
            tileContent
                .contentShape(shape)
        }
        .modifier(
            AppsTileButtonStyleModifier(
                token: token,
                theme: theme,
                isEnabled: isEnabled,
                isActive: isForeground
            )
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(shape)
        .remoteHitTarget()
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.6)
        .remoteSensoryFeedback(.press, trigger: tapTick)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: tileAccessibilityLabel))
        .accessibilityValue(Text(verbatim: isForeground ? String(localized: "Active") : ""))
        .accessibilityHint(Text("Switches the TV to \(input.label)"))
        .accessibilityIdentifier("apps.input.\(input.id)")
    }

    private var tileContent: some View {
        VStack(alignment: .center, spacing: RemoteiOSSpacing.sm) {
            icon

            Text(verbatim: input.label)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)

            if !isForeground {
                connectionBadge
            }
        }
        .padding(isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md)
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .center)
    }

    @ViewBuilder
    private var topRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                icon
            }
        } else {
            HStack(alignment: .top, spacing: RemoteiOSSpacing.xs) {
                icon
                Spacer(minLength: 0)
            }
        }
    }

    private var icon: some View {
        Image(systemName: "cable.connector")
            .font(RemoteiOSTypography.headline)
            .foregroundStyle(input.isConnected ? theme.accentColor : theme.colors.tertiaryText)
            .frame(width: 42, height: 42)
            .background(theme.colors.elevatedFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)
    }

    private var connectionBadge: some View {
        let label: LocalizedStringKey = input.isConnected ? "Connected" : "Not connected"
        let tint = input.isConnected ? theme.colors.success : theme.colors.tertiaryText
        return AppsStatusBadge(
            title: label,
            systemImage: nil,
            tint: tint,
            theme: theme
        )
    }

    private var tileAccessibilityLabel: String {
        var parts: [String] = [input.label]
        parts.append(
            input.isConnected
                ? String(localized: "Connected")
                : String(localized: "Not connected")
        )
        if isForeground {
            parts.append(String(localized: "Active"))
        }
        parts.append(String(localized: "input"))
        return parts.joined(separator: ", ")
    }
}

struct AppsAppTile: View {
    let app: AppInfo
    let isForeground: Bool
    let isTVConnected: Bool
    let theme: RemoteiOSTheme
    let isCompactHeight: Bool

    @Environment(WebOSStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var tapTick = 0
    @State private var loadedIcon: UIImage?

    private var isEnabled: Bool {
        isTVConnected
    }

    private var minHeight: CGFloat {
        isCompactHeight ? 96 : 112
    }

    var body: some View {
        let shape = RemoteiOSShape.card
        let token: GlassToken = isForeground ? .glassPrimary : .glassControl
        Button {
            tapTick &+= 1
            Task {
                _ = await store.sendCommand(.launchApp(id: app.id))
            }
        } label: {
            tileContent
                .contentShape(shape)
        }
        .modifier(
            AppsTileButtonStyleModifier(
                token: token,
                theme: theme,
                isEnabled: isEnabled,
                isActive: isForeground
            )
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(shape)
        .remoteHitTarget()
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.6)
        .remoteSensoryFeedback(.press, trigger: tapTick)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: tileAccessibilityLabel))
        .accessibilityValue(Text(verbatim: isForeground ? String(localized: "Active") : ""))
        .accessibilityHint(Text("Launches \(app.title) on the TV"))
        .accessibilityIdentifier("apps.app.\(app.id)")
        .task(id: app.iconURL) {
            loadedIcon = nil
            guard let rawURL = app.iconURL, let url = URL(string: rawURL) else { return }
            let image = await TVAppIconLoader.shared.image(for: url)
            if !Task.isCancelled {
                loadedIcon = image
            }
        }
    }

    private var tileContent: some View {
        VStack(alignment: .center, spacing: RemoteiOSSpacing.sm) {
            icon

            Text(verbatim: app.title)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)

        }
        .padding(isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md)
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .center)
    }

    @ViewBuilder
    private var topRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                icon
            }
        } else {
            HStack(alignment: .top, spacing: RemoteiOSSpacing.xs) {
                icon
                Spacer(minLength: 0)
            }
        }
    }

    private var icon: some View {
        Group {
            if let loadedIcon {
                Image(uiImage: loadedIcon)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "app.fill")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.accentColor)
            }
        }
        .frame(width: 42, height: 42)
        .background(theme.colors.elevatedFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityHidden(true)
    }

    private var tileAccessibilityLabel: String {
        var parts: [String] = [app.title]
        if isForeground {
            parts.append(String(localized: "Active"))
        }
        parts.append(String(localized: "app"))
        return parts.joined(separator: ", ")
    }
}
