// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

// MARK: - Layout metrics

/// Spacing helpers for the Settings sheet. Every value stays on the 4pt grid
/// and compresses when the viewport is short.
enum SettingsMetrics {
    static func sheetTopPadding(isCompactHeight: Bool) -> CGFloat {
        isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md
    }

    static func sheetBottomPadding(isCompactHeight: Bool) -> CGFloat {
        isCompactHeight ? RemoteiOSSpacing.xxl : RemoteiOSSpacing.xxxl
    }

    static func sectionSpacing(isCompactHeight: Bool) -> CGFloat {
        isCompactHeight ? RemoteiOSSpacing.lg : RemoteiOSSpacing.xl
    }

    static func sectionHeaderSpacing(isCompactHeight: Bool) -> CGFloat {
        isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md
    }

    static func cardPadding(isCompactHeight: Bool) -> CGFloat {
        isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding
    }

    static func rowVerticalPadding(isCompactHeight: Bool) -> CGFloat {
        isCompactHeight ? RemoteiOSSpacing.xs : RemoteiOSSpacing.sm
    }

    static func controlSpacing(isCompactHeight: Bool) -> CGFloat {
        isCompactHeight ? RemoteiOSSpacing.xs : RemoteiOSSpacing.sm
    }
}

// MARK: - Shared building blocks

/// Restrained grouped surface used by every Settings section. Never uses glass.
struct SettingsSectionCard<Content: View>: View {
    @Environment(\.isCompactHeight) private var isCompactHeight
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let colors = RemoteiOSSemanticColors(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast
        )
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let fill = colorScheme == .dark
            ? colors.elevatedFill.opacity(0.45)
            : Color.black.opacity(0.035)
        let border = colorSchemeContrast == .increased
            ? colors.separator
            : colors.separator.opacity(colorScheme == .dark ? 0.55 : 0.45)

        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(SettingsMetrics.cardPadding(isCompactHeight: isCompactHeight))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: shape)
        .overlay {
            shape.stroke(border, lineWidth: colorSchemeContrast == .increased ? 1.5 : 0.5)
        }
    }
}

/// Hairline divider between rows inside a Settings card.
struct SettingsSeparator: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        let colors = RemoteiOSSemanticColors(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast
        )
        Rectangle()
            .fill(colors.separator)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// Label + switch row with an optional visible subtitle and a release haptic.
struct SettingsToggleRow: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    @Binding var isOn: Bool
    let identifier: String
    let accessibilityLabel: LocalizedStringKey
    let accessibilityHint: LocalizedStringKey

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.controlSpacing(isCompactHeight: isCompactHeight)
        ) {
            Toggle(isOn: $isOn) {
                Text(title)
                    .font(RemoteiOSTypography.body)
                    .foregroundStyle(theme.colors.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .tint(theme.accentColor)
            .frame(
                maxWidth: .infinity,
                minHeight: RemoteiOSLayout.minimumHitTarget,
                alignment: .leading
            )
            .accessibilityIdentifier(identifier)
            .accessibilityLabel(Text(accessibilityLabel))
            .accessibilityHint(Text(accessibilityHint))

            if let subtitle {
                Text(subtitle)
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding(isCompactHeight: isCompactHeight))
        .remoteSensoryFeedback(.release, trigger: isOn)
    }
}

/// One option in a `SettingsSegmentedChoice`.
struct SettingsChoice<Value: Hashable>: Identifiable {
    let value: Value
    let title: LocalizedStringKey
    let identifier: String

    var id: Value { value }
}

/// Two- or three-option control. Uses a native segmented `Picker` at standard
/// Dynamic Type sizes and switches to full-width option buttons at
/// accessibility sizes so labels stay readable at AX5.
struct SettingsSegmentedChoice<Value: Hashable>: View {
    let title: LocalizedStringKey
    let options: [SettingsChoice<Value>]
    @Binding var selection: Value
    let pickerIdentifier: String
    let accessibilityLabel: LocalizedStringKey
    let accessibilityHint: LocalizedStringKey

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isCompactHeight) private var isCompactHeight

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                accessibilityOptions
            } else {
                nativePicker
            }
        }
        .remoteAnimation(RemoteMotion.quick, value: selection)
    }

    private var nativePicker: some View {
        Picker(title, selection: $selection) {
            ForEach(options) { option in
                Text(option.title)
                    .tag(option.value)
            }
        }
        .pickerStyle(.segmented)
        .controlSize(.large)
        .frame(maxWidth: .infinity, minHeight: RemoteiOSLayout.minimumHitTarget)
        .accessibilityIdentifier(pickerIdentifier)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(accessibilityHint))
    }

    private var accessibilityOptions: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        return VStack(
            spacing: SettingsMetrics.controlSpacing(isCompactHeight: isCompactHeight)
        ) {
            ForEach(options) { option in
                let isSelected = selection == option.value
                Button {
                    selection = option.value
                } label: {
                    HStack(spacing: RemoteiOSSpacing.sm) {
                        Text(option.title)
                            .font(RemoteiOSTypography.body)
                            .foregroundStyle(
                                isSelected ? theme.accentColor : theme.colors.primaryText
                            )
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: RemoteiOSSpacing.sm)
                        Image(systemName: "checkmark.circle.fill")
                            .font(RemoteiOSTypography.body)
                            .foregroundStyle(theme.accentColor)
                            .opacity(isSelected ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .frame(
                        maxWidth: .infinity,
                        minHeight: RemoteiOSLayout.minimumHitTarget,
                        alignment: .leading
                    )
                    .padding(.horizontal, RemoteiOSSpacing.md)
                    .padding(.vertical, RemoteiOSSpacing.xs)
                    .background(
                        isSelected ? theme.colors.elevatedFill : Color.clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(
                                isSelected ? theme.accentColor : theme.cardBorderColor,
                                lineWidth: isSelected ? 2 : 1
                            )
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(option.identifier)
                .accessibilityLabel(Text(option.title))
                .accessibilityHint(Text(accessibilityHint))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(pickerIdentifier)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(accessibilityHint))
    }
}

// MARK: - Appearance

struct SettingsAppearanceSection: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight

    private var appearanceBinding: Binding<AppAppearance> {
        Binding(
            get: { appSettings.appearance },
            set: { newValue in
                appSettings.appearance = newValue
            }
        )
    }

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.sectionHeaderSpacing(isCompactHeight: isCompactHeight)
        ) {
            ShellSectionHeader(title: "Appearance")
            SettingsSectionCard {
                VStack(
                    alignment: .leading,
                    spacing: SettingsMetrics.controlSpacing(isCompactHeight: isCompactHeight)
                ) {
                    Text("Appearance")
                        .font(RemoteiOSTypography.body)
                        .foregroundStyle(theme.colors.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    SettingsSegmentedChoice(
                        title: "Appearance",
                        options: AppAppearance.allCases.map { appearance in
                            SettingsChoice(
                                value: appearance,
                                title: appearance.title,
                                identifier: "settings.appearance.\(appearance.rawValue)"
                            )
                        },
                        selection: appearanceBinding,
                        pickerIdentifier: "settings.appearancePicker",
                        accessibilityLabel: "Appearance",
                        accessibilityHint: "Choose System, Dark, or Light appearance"
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, SettingsMetrics.rowVerticalPadding(isCompactHeight: isCompactHeight))
                .remoteSensoryFeedback(.selection, trigger: appSettings.appearance)

                SettingsSeparator()

                accentList(theme: theme)
            }
        }
    }

    private func accentList(theme: RemoteiOSTheme) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(AccentChoice.allCases.indices), id: \.self) { index in
                let choice = AccentChoice.allCases[index]
                let isSelected = appSettings.accent == choice
                Button {
                    appSettings.accent = choice
                } label: {
                    HStack(spacing: RemoteiOSSpacing.md) {
                        Circle()
                            .fill(choice.color(for: colorScheme))
                            .frame(width: 24, height: 24)
                            .overlay {
                                Circle()
                                    .stroke(theme.colors.primaryText.opacity(0.28), lineWidth: 1)
                            }
                            .accessibilityHidden(true)
                        Text(choice.title)
                            .font(
                                isSelected
                                    ? RemoteiOSTypography.body.weight(.semibold)
                                    : RemoteiOSTypography.body
                            )
                            .foregroundStyle(theme.colors.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: RemoteiOSSpacing.sm)
                        Image(systemName: "checkmark.circle.fill")
                            .font(RemoteiOSTypography.body)
                            .foregroundStyle(theme.accentColor)
                            .opacity(isSelected ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .frame(
                        maxWidth: .infinity,
                        minHeight: RemoteiOSLayout.minimumHitTarget,
                        alignment: .leading
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings.accent.\(choice.rawValue)")
                .accessibilityLabel(Text(choice.title))
                .accessibilityHint(Text("Sets the app accent color"))
                .accessibilityAddTraits(isSelected ? .isSelected : [])

                if index < AccentChoice.allCases.count - 1 {
                    SettingsSeparator()
                }
            }
        }
        .remoteAnimation(RemoteMotion.quick, value: appSettings.accent)
        .remoteSensoryFeedback(.selection, trigger: appSettings.accent)
    }
}

// MARK: - Haptics

struct SettingsHapticsSection: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.isCompactHeight) private var isCompactHeight

    private var hapticsBinding: Binding<Bool> {
        Binding(
            get: { appSettings.hapticsEnabled },
            set: { newValue in
                appSettings.hapticsEnabled = newValue
            }
        )
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.sectionHeaderSpacing(isCompactHeight: isCompactHeight)
        ) {
            ShellSectionHeader(title: "Haptics")
            SettingsSectionCard {
                SettingsToggleRow(
                    title: "Haptics",
                    subtitle: "Full haptics enabled by default.",
                    isOn: hapticsBinding,
                    identifier: "settings.hapticsToggle",
                    accessibilityLabel: "Haptics",
                    accessibilityHint: "Play tactile feedback for remote controls, touchpad, and connection events"
                )
            }
        }
    }
}

// MARK: - Touchpad

struct SettingsTouchpadSection: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.isCompactHeight) private var isCompactHeight

    private var invertScrollBinding: Binding<Bool> {
        Binding(
            get: { appSettings.invertTouchpadScroll },
            set: { newValue in
                appSettings.invertTouchpadScroll = newValue
            }
        )
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.sectionHeaderSpacing(isCompactHeight: isCompactHeight)
        ) {
            ShellSectionHeader(title: "Touchpad")
            SettingsSectionCard {
                SettingsSensitivityRow()
                SettingsSeparator()
                SettingsToggleRow(
                    title: "Invert Scroll Direction",
                    subtitle: "Reverses two-finger scroll direction on the touchpad.",
                    isOn: invertScrollBinding,
                    identifier: "settings.invertScrollToggle",
                    accessibilityLabel: "Invert Scroll Direction",
                    accessibilityHint: "Reverses two-finger scroll direction on the touchpad"
                )
            }
        }
    }
}

struct SettingsSensitivityRow: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var releaseTrigger = 0

    private var sensitivityBinding: Binding<Double> {
        Binding(
            get: { appSettings.touchpadSensitivity },
            set: { newValue in
                let clamped = min(
                    max(newValue, AppSettings.sensitivityRange.lowerBound),
                    AppSettings.sensitivityRange.upperBound
                )
                let rounded = (clamped * 10).rounded() / 10
                appSettings.touchpadSensitivity = rounded
            }
        )
    }

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        let formatted = appSettings.touchpadSensitivity.formatted(
            .number.precision(.fractionLength(1))
        )
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.controlSpacing(isCompactHeight: isCompactHeight)
        ) {
            sensitivityHeader(formatted: formatted, theme: theme)

            Slider(
                value: sensitivityBinding,
                in: AppSettings.sensitivityRange,
                step: 0.1,
                onEditingChanged: { isEditing in
                    if !isEditing {
                        releaseTrigger += 1
                    }
                }
            )
            .tint(theme.accentColor)
            .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
            .accessibilityIdentifier("settings.sensitivitySlider")
            .accessibilityLabel(Text("Touchpad sensitivity"))
            .accessibilityValue(Text(verbatim: "\(formatted)×"))
            .accessibilityHint(Text("Adjusts how far the pointer moves for a swipe"))
            .accessibilityAdjustableAction { direction in
                adjustSensitivity(direction)
            }

            sensitivityRangeLabels(theme: theme)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding(isCompactHeight: isCompactHeight))
        .remoteSensoryFeedback(.release, trigger: releaseTrigger)
    }

    @ViewBuilder
    private func sensitivityHeader(formatted: String, theme: RemoteiOSTheme) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                sensitivityTitle(theme: theme)
                sensitivityReadout(formatted: formatted, theme: theme)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.md) {
                sensitivityTitle(theme: theme)
                Spacer(minLength: RemoteiOSSpacing.sm)
                sensitivityReadout(formatted: formatted, theme: theme)
            }
        }
    }

    private func sensitivityTitle(theme: RemoteiOSTheme) -> some View {
        Text("Sensitivity")
            .font(RemoteiOSTypography.body)
            .foregroundStyle(theme.colors.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func sensitivityReadout(formatted: String, theme: RemoteiOSTheme) -> some View {
        Text("\(formatted)×")
            .font(RemoteiOSTypography.numericBody)
            .foregroundStyle(theme.colors.primaryText)
    }

    @ViewBuilder
    private func sensitivityRangeLabels(theme: RemoteiOSTheme) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                rangeLabel("Slower", theme: theme)
                rangeLabel("Faster", theme: theme)
            }
        } else {
            HStack(spacing: RemoteiOSSpacing.sm) {
                rangeLabel("Slower", theme: theme)
                Spacer(minLength: RemoteiOSSpacing.sm)
                rangeLabel("Faster", theme: theme)
            }
        }
    }

    private func rangeLabel(_ label: LocalizedStringKey, theme: RemoteiOSTheme) -> some View {
        Text(label)
            .font(RemoteiOSTypography.caption)
            .foregroundStyle(theme.colors.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func adjustSensitivity(_ direction: AccessibilityAdjustmentDirection) {
        let step = 0.1
        let current = appSettings.touchpadSensitivity
        let delta: Double
        switch direction {
        case .increment:
            delta = step
        case .decrement:
            delta = -step
        @unknown default:
            return
        }
        let clamped = min(
            max(current + delta, AppSettings.sensitivityRange.lowerBound),
            AppSettings.sensitivityRange.upperBound
        )
        let rounded = (clamped * 10).rounded() / 10
        guard rounded != current else { return }
        appSettings.touchpadSensitivity = rounded
        releaseTrigger += 1
    }
}

// MARK: - Connection & Wake-on-LAN

struct SettingsConnectionSection: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(WebOSStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight

    private var transportBinding: Binding<Bool> {
        Binding(
            get: { appSettings.prefersTLSByDefault },
            set: { newValue in
                appSettings.prefersTLSByDefault = newValue
            }
        )
    }

    private var wolRetriesBinding: Binding<Int> {
        Binding(
            get: { appSettings.wolRetries },
            set: { newValue in
                let clamped = min(
                    max(newValue, AppSettings.wolRetryRange.lowerBound),
                    AppSettings.wolRetryRange.upperBound
                )
                appSettings.wolRetries = clamped
                store.wakeOnLANRetries = appSettings.wolRetries
            }
        )
    }

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.sectionHeaderSpacing(isCompactHeight: isCompactHeight)
        ) {
            ShellSectionHeader(title: "Connection & Wake-on-LAN")
            SettingsSectionCard {
                transportRow(theme: theme)
                SettingsSeparator()
                wolRetriesRow(theme: theme)
            }
        }
    }

    private func transportRow(theme: RemoteiOSTheme) -> some View {
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.controlSpacing(isCompactHeight: isCompactHeight)
        ) {
            rowTitle("Default Transport", theme: theme)
            SettingsSegmentedChoice(
                title: "Default connection transport",
                options: [
                    SettingsChoice(
                        value: true,
                        title: "wss:// (3001)",
                        identifier: "settings.transport.wss"
                    ),
                    SettingsChoice(
                        value: false,
                        title: "ws:// (3000)",
                        identifier: "settings.transport.ws"
                    )
                ],
                selection: transportBinding,
                pickerIdentifier: "settings.transportPicker",
                accessibilityLabel: "Default connection transport",
                accessibilityHint: "Default used when adding a new TV"
            )
            footnote(
                "wss:// uses port 3001; ws:// uses port 3000 as a fallback for older TVs.",
                theme: theme
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding(isCompactHeight: isCompactHeight))
        .remoteSensoryFeedback(.selection, trigger: appSettings.prefersTLSByDefault)
    }

    private func wolRetriesRow(theme: RemoteiOSTheme) -> some View {
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.controlSpacing(isCompactHeight: isCompactHeight)
        ) {
            rowTitle("Wake-on-LAN Attempts", theme: theme)
            SettingsSegmentedChoice(
                title: "Wake-on-LAN Attempts",
                options: [
                    SettingsChoice(
                        value: 2,
                        title: "2 attempts",
                        identifier: "settings.wolRetries.2"
                    ),
                    SettingsChoice(
                        value: 3,
                        title: "3 attempts",
                        identifier: "settings.wolRetries.3"
                    )
                ],
                selection: wolRetriesBinding,
                pickerIdentifier: "settings.wolRetriesPicker",
                accessibilityLabel: "Wake-on-LAN Attempts",
                accessibilityHint: "Number of Wake-on-LAN attempts used when waking a TV"
            )
            footnote(
                "Unicast UDP port 9, spaced 150–250 ms apart. Static IP and MAC address are required.",
                theme: theme
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding(isCompactHeight: isCompactHeight))
        .remoteSensoryFeedback(.release, trigger: appSettings.wolRetries)
    }

    private func rowTitle(_ title: LocalizedStringKey, theme: RemoteiOSTheme) -> some View {
        Text(title)
            .font(RemoteiOSTypography.body)
            .foregroundStyle(theme.colors.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func footnote(_ text: LocalizedStringKey, theme: RemoteiOSTheme) -> some View {
        Text(text)
            .font(RemoteiOSTypography.footnote)
            .foregroundStyle(theme.colors.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Pinned Apps

struct SettingsPinnedAppsSection: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight

    @State private var isShowingPicker = false

    private var tileCountBinding: Binding<Int> {
        Binding(
            get: { appSettings.pinnedAppTileCount },
            set: { newValue in
                appSettings.pinnedAppTileCount = newValue
            }
        )
    }

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.sectionHeaderSpacing(isCompactHeight: isCompactHeight)
        ) {
            ShellSectionHeader(title: "Pinned Apps")
            SettingsSectionCard {
                VStack(
                    alignment: .leading,
                    spacing: SettingsMetrics.controlSpacing(isCompactHeight: isCompactHeight)
                ) {
                    Text("Tile Count")
                        .font(RemoteiOSTypography.body)
                        .foregroundStyle(theme.colors.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    SettingsSegmentedChoice(
                        title: "Pinned app tile count",
                        options: AppSettings.allowedPinnedAppTileCounts.map { count in
                            SettingsChoice(
                                value: count,
                                title: count == 6 ? "6 tiles" : "4 tiles",
                                identifier: "settings.pinnedApps.tileCount.\(count)"
                            )
                        },
                        selection: tileCountBinding,
                        pickerIdentifier: "settings.pinnedApps.tileCountPicker",
                        accessibilityLabel: "Pinned app tile count",
                        accessibilityHint: "Choose 4 or 6 pinned app tiles for the Remote screen"
                    )
                    Text("Shows a 2×2 or 2×3 quick-launch grid at the top of the Remote screen.")
                        .font(RemoteiOSTypography.footnote)
                        .foregroundStyle(theme.colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, SettingsMetrics.rowVerticalPadding(isCompactHeight: isCompactHeight))
                .remoteSensoryFeedback(.selection, trigger: appSettings.pinnedAppTileCount)

                SettingsSeparator()

                Button {
                    isShowingPicker = true
                } label: {
                    HStack(spacing: RemoteiOSSpacing.sm) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Manage Pinned Apps")
                                .font(RemoteiOSTypography.body)
                                .foregroundStyle(theme.colors.primaryText)
                            Text("\(appSettings.pinnedAppIDs.count) of \(appSettings.pinnedAppTileCount) pinned")
                                .font(RemoteiOSTypography.footnote)
                                .foregroundStyle(theme.colors.secondaryText)
                        }
                        Spacer(minLength: RemoteiOSSpacing.sm)
                        Image(systemName: "chevron.right")
                            .font(RemoteiOSTypography.footnote.weight(.semibold))
                            .foregroundStyle(theme.colors.tertiaryText)
                            .accessibilityHidden(true)
                    }
                    .frame(
                        maxWidth: .infinity,
                        minHeight: RemoteiOSLayout.minimumHitTarget,
                        alignment: .leading
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, SettingsMetrics.rowVerticalPadding(isCompactHeight: isCompactHeight))
                .accessibilityIdentifier("settings.pinnedApps.manageButton")
                .accessibilityLabel(Text("Manage Pinned Apps"))
                .accessibilityValue(
                    Text("\(appSettings.pinnedAppIDs.count) of \(appSettings.pinnedAppTileCount) pinned")
                )
                .accessibilityHint(Text("Opens the Pinned Apps picker"))
            }
        }
        .sheet(isPresented: $isShowingPicker) {
            PinnedAppsPickerSheet()
        }
    }
}

// MARK: - Remote

struct SettingsRemoteSection: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.isCompactHeight) private var isCompactHeight

    private var screenOffBinding: Binding<Bool> {
        Binding(
            get: { appSettings.showScreenOffButton },
            set: { newValue in
                appSettings.showScreenOffButton = newValue
            }
        )
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.sectionHeaderSpacing(isCompactHeight: isCompactHeight)
        ) {
            ShellSectionHeader(title: "Remote")
            SettingsSectionCard {
                SettingsToggleRow(
                    title: "Show Screen Off Button",
                    subtitle: "Shows Screen Off and Screen On between the channel buttons.",
                    isOn: screenOffBinding,
                    identifier: "settings.screenOffToggle",
                    accessibilityLabel: "Show Screen Off Button",
                    accessibilityHint: "Shows Screen Off and Screen On between the channel buttons"
                )
            }
        }
    }
}

// MARK: - About

struct SettingsAboutSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(
            alignment: .leading,
            spacing: SettingsMetrics.sectionHeaderSpacing(isCompactHeight: isCompactHeight)
        ) {
            ShellSectionHeader(title: "About")
            SettingsSectionCard {
                infoRow(
                    label: "Version",
                    value: WebOSClientModule.version,
                    valueIdentifier: nil,
                    theme: theme
                )
                SettingsSeparator()
                infoRow(
                    label: "License",
                    value: String(localized: "GNU AGPL-3.0-or-later"),
                    valueIdentifier: "settings.licenseText",
                    theme: theme
                )
                SettingsSeparator()
                privacyBlock(theme: theme)
            }
        }
    }

    @ViewBuilder
    private func infoRow(
        label: LocalizedStringKey,
        value: String,
        valueIdentifier: String?,
        theme: RemoteiOSTheme
    ) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    infoLabel(label, theme: theme)
                    infoValue(
                        value,
                        identifier: valueIdentifier,
                        multilineAlignment: .leading,
                        theme: theme
                    )
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.md) {
                    infoLabel(label, theme: theme)
                    Spacer(minLength: RemoteiOSSpacing.sm)
                    infoValue(
                        value,
                        identifier: valueIdentifier,
                        multilineAlignment: .trailing,
                        theme: theme
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding(isCompactHeight: isCompactHeight))
    }

    private func infoLabel(_ label: LocalizedStringKey, theme: RemoteiOSTheme) -> some View {
        Text(label)
            .font(RemoteiOSTypography.subheadline)
            .foregroundStyle(theme.colors.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func infoValue(
        _ value: String,
        identifier: String?,
        multilineAlignment: TextAlignment,
        theme: RemoteiOSTheme
    ) -> some View {
        let text = Text(verbatim: value)
            .font(RemoteiOSTypography.numericBody)
            .foregroundStyle(theme.colors.primaryText)
            .multilineTextAlignment(multilineAlignment)
            .fixedSize(horizontal: false, vertical: true)
        if let identifier {
            text.accessibilityIdentifier(identifier)
        } else {
            text
        }
    }

    private func privacyBlock(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            HStack(spacing: RemoteiOSSpacing.xs) {
                Image(systemName: "lock.shield")
                    .font(RemoteiOSTypography.caption)
                    .foregroundStyle(theme.colors.secondaryText)
                    .accessibilityHidden(true)
                Text("Privacy")
                    .font(RemoteiOSTypography.subheadline.weight(.semibold))
                    .foregroundStyle(theme.colors.primaryText)
            }
            Text("RemoteiOS talks directly to your TV on the local network. No accounts, analytics, tracking, or telemetry.")
                .font(RemoteiOSTypography.footnote)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings.privacyText")
            Text("Pairing keys are stored only in this device's Keychain.")
                .font(RemoteiOSTypography.footnote)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding(isCompactHeight: isCompactHeight))
    }
}

// MARK: - Reset

struct SettingsResetSection: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(WebOSStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice

    @State private var isConfirmingReset = false
    @State private var resetFeedbackTrigger = 0

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        SettingsSectionCard {
            Button(role: .destructive) {
                isConfirmingReset = true
            } label: {
                HStack(spacing: RemoteiOSSpacing.sm) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(RemoteiOSTypography.body)
                        .accessibilityHidden(true)
                    Text("Reset Settings")
                        .font(RemoteiOSTypography.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: RemoteiOSSpacing.sm)
                }
                .foregroundStyle(theme.colors.error)
                .frame(
                    maxWidth: .infinity,
                    minHeight: RemoteiOSLayout.minimumHitTarget,
                    alignment: .leading
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.resetButton")
            .accessibilityHint(Text("Restores all settings to their defaults"))
            .remoteSensoryFeedback(.success, trigger: resetFeedbackTrigger)
        }
        .alert("Reset Settings?", isPresented: $isConfirmingReset) {
            Button("Cancel", role: .cancel) {}
            Button("Reset Settings", role: .destructive) {
                appSettings.resetToDefaults()
                store.wakeOnLANRetries = appSettings.wolRetries
                resetFeedbackTrigger += 1
            }
        } message: {
            Text("This restores all settings to their defaults. Your saved TVs and pairing keys are not affected.")
        }
    }
}
