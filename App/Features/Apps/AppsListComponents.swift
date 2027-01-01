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

/// Full-card interactive Liquid Glass button style for Apps tiles.
///
/// The standard `.buttonStyle(.glass(...))` adds default control padding around
/// its label, which inflates full-card grid tiles past their 112pt row bounds.
/// This style keeps the tile's exact grid geometry while using the native
/// `.glassEffect(.regular.interactive(), in:)` surface (via `.remoteGlass`) and
/// a spring press/hold scale so long-press feedback is a genuine interactive
/// glass animation rather than an opacity overlay.
private struct AppsTileButtonStyle: ButtonStyle {
    let token: GlassToken
    let shape: ConcentricRectangle
    let isEnabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        AppsTileButtonBody(
            configuration: configuration,
            token: token,
            shape: shape,
            isEnabled: isEnabled
        )
    }
}

private struct AppsTileButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let token: GlassToken
    let shape: ConcentricRectangle
    let isEnabled: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isEnabled) private var envIsEnabled

    private var pressAnimation: Animation? {
        reduceMotion
            ? nil
            : .spring(response: 0.3, dampingFraction: 0.62, blendDuration: 0)
    }

    var body: some View {
        let isPressed = configuration.isPressed && isEnabled && envIsEnabled
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        configuration.label
            .remoteGlass(token, in: shape)
            .overlay {
                if isPressed && reduceTransparency {
                    shape
                        .stroke(
                            theme.glassBorderColor(token),
                            lineWidth: colorSchemeContrast == .increased ? 2.5 : 1.5
                        )
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(isPressed && !reduceMotion ? 0.96 : 1.0)
            .animation(pressAnimation, value: isPressed)
            .animation(
                reduceMotion ? nil : .smooth(duration: 0.24),
                value: token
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
        .buttonStyle(
            AppsTileButtonStyle(
                token: token,
                shape: shape,
                isEnabled: isEnabled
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

            if isForeground {
                foregroundBadge
            } else {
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
                if isForeground {
                    foregroundBadge
                }
            }
        } else {
            HStack(alignment: .top, spacing: RemoteiOSSpacing.xs) {
                icon
                Spacer(minLength: 0)
                if isForeground {
                    foregroundBadge
                }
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

    private var foregroundBadge: some View {
        AppsStatusBadge(
            title: "Active",
            systemImage: "play.circle.fill",
            tint: theme.accentColor,
            theme: theme
        )
        .accessibilityIdentifier("apps.input.\(input.id).foregroundBadge")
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
        .buttonStyle(
            AppsTileButtonStyle(
                token: token,
                shape: shape,
                isEnabled: isEnabled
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

            if isForeground {
                foregroundBadge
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
                if isForeground {
                    foregroundBadge
                }
            }
        } else {
            HStack(alignment: .top, spacing: RemoteiOSSpacing.xs) {
                icon
                Spacer(minLength: 0)
                if isForeground {
                    foregroundBadge
                }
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

    private var foregroundBadge: some View {
        AppsStatusBadge(
            title: "Active",
            systemImage: "play.circle.fill",
            tint: theme.accentColor,
            theme: theme
        )
        .accessibilityIdentifier("apps.app.\(app.id).foregroundBadge")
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
