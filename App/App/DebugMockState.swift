// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

#if DEBUG

import Foundation
import SwiftUI
import UIKit
import WebOSClient

/// Deterministic accessibility overrides for simulator UI tests and previews.
/// Parsed only from process arguments in DEBUG builds, so Release behavior is
/// unchanged and simulator-wide accessibility settings are never mutated.
///
/// Supported launch arguments:
/// - `-a11yLayoutDirection rtl|ltr`
/// - `-a11yDynamicType <name>` (for example `large`, `xxLarge`, `accessibility5`, `ax5`)
/// - `-a11yCompactHeight`
/// - `-a11yReduceTransparency`
/// - `-a11yIncreasedContrast`
/// - `-a11yReduceMotion`
/// - `-a11yAppearance system|dark|light`
/// - `-a11yAccent neutral|blue|violet|amber|green`
/// - `-a11yProbe` exposes `debug.a11yState` even without other overrides
struct DebugAccessibilityConfiguration: Equatable, Sendable {
    static let layoutDirectionArgument = "-a11yLayoutDirection"
    static let dynamicTypeArgument = "-a11yDynamicType"
    static let compactHeightArgument = "-a11yCompactHeight"
    static let reduceTransparencyArgument = "-a11yReduceTransparency"
    static let increasedContrastArgument = "-a11yIncreasedContrast"
    static let reduceMotionArgument = "-a11yReduceMotion"
    static let appearanceArgument = "-a11yAppearance"
    static let accentArgument = "-a11yAccent"
    static let probeArgument = "-a11yProbe"

    var layoutDirection: LayoutDirection?
    var dynamicTypeSize: DynamicTypeSize?
    var forcesCompactHeight: Bool
    var reduceTransparency: Bool
    var increasedContrast: Bool
    var reduceMotion: Bool
    var appearance: AppAppearance?
    var accent: AccentChoice?
    var requestsStateProbe: Bool

    static let current = DebugAccessibilityConfiguration.fromProcessArguments()

    var hasAnyOverride: Bool {
        layoutDirection != nil
            || dynamicTypeSize != nil
            || forcesCompactHeight
            || reduceTransparency
            || increasedContrast
            || reduceMotion
            || appearance != nil
            || accent != nil
    }

    var exposesStateProbe: Bool {
        hasAnyOverride || requestsStateProbe
    }

    init(
        layoutDirection: LayoutDirection? = nil,
        dynamicTypeSize: DynamicTypeSize? = nil,
        forcesCompactHeight: Bool = false,
        reduceTransparency: Bool = false,
        increasedContrast: Bool = false,
        reduceMotion: Bool = false,
        appearance: AppAppearance? = nil,
        accent: AccentChoice? = nil,
        requestsStateProbe: Bool = false
    ) {
        self.layoutDirection = layoutDirection
        self.dynamicTypeSize = dynamicTypeSize
        self.forcesCompactHeight = forcesCompactHeight
        self.reduceTransparency = reduceTransparency
        self.increasedContrast = increasedContrast
        self.reduceMotion = reduceMotion
        self.appearance = appearance
        self.accent = accent
        self.requestsStateProbe = requestsStateProbe
    }

    static func fromProcessArguments(
        _ arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> Self {
        let directionValue = value(for: layoutDirectionArgument, in: arguments)?.lowercased()
        let layoutDirection: LayoutDirection?
        switch directionValue {
        case "rtl", "righttoleft", "right-to-left":
            layoutDirection = .rightToLeft
        case "ltr", "lefttoright", "left-to-right":
            layoutDirection = .leftToRight
        default:
            layoutDirection = nil
        }

        let appearanceValue = value(for: appearanceArgument, in: arguments)?.lowercased()
        let accentValue = value(for: accentArgument, in: arguments)?.lowercased()

        return Self(
            layoutDirection: layoutDirection,
            dynamicTypeSize: value(for: dynamicTypeArgument, in: arguments)
                .flatMap(dynamicTypeSize(from:)),
            forcesCompactHeight: arguments.contains(compactHeightArgument),
            reduceTransparency: arguments.contains(reduceTransparencyArgument),
            increasedContrast: arguments.contains(increasedContrastArgument),
            reduceMotion: arguments.contains(reduceMotionArgument),
            appearance: appearanceValue.flatMap(AppAppearance.init(rawValue:)),
            accent: accentValue.flatMap(AccentChoice.init(rawValue:)),
            requestsStateProbe: arguments.contains(probeArgument)
        )
    }

    private static func value(for flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }

    static func dynamicTypeSize(from raw: String) -> DynamicTypeSize? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "xsmall", "xs":
            .xSmall
        case "small", "s":
            .small
        case "medium", "m":
            .medium
        case "large", "l":
            .large
        case "xlarge", "xl":
            .xLarge
        case "xxlarge", "xxl":
            .xxLarge
        case "xxxlarge", "xxxl":
            .xxxLarge
        case "accessibility1", "ax1":
            .accessibility1
        case "accessibility2", "ax2":
            .accessibility2
        case "accessibility3", "ax3":
            .accessibility3
        case "accessibility4", "ax4":
            .accessibility4
        case "accessibility5", "ax5":
            .accessibility5
        default:
            nil
        }
    }

    static func debugName(for dynamicTypeSize: DynamicTypeSize) -> String {
        switch dynamicTypeSize {
        case .xSmall: "xSmall"
        case .small: "small"
        case .medium: "medium"
        case .large: "large"
        case .xLarge: "xLarge"
        case .xxLarge: "xxLarge"
        case .xxxLarge: "xxxLarge"
        case .accessibility1: "accessibility1"
        case .accessibility2: "accessibility2"
        case .accessibility3: "accessibility3"
        case .accessibility4: "accessibility4"
        case .accessibility5: "accessibility5"
        default: "unknown"
        }
    }
}

/// DEBUG-only environment overrides for the accessibility launch arguments.
private struct DebugAccessibilityOverridesModifier: ViewModifier {
    let configuration: DebugAccessibilityConfiguration

    func body(content: Content) -> some View {
        content
            .transformEnvironment(\.layoutDirection) { value in
                if let layoutDirection = configuration.layoutDirection {
                    value = layoutDirection
                }
            }
            .transformEnvironment(\.dynamicTypeSize) { value in
                if let dynamicTypeSize = configuration.dynamicTypeSize {
                    value = dynamicTypeSize
                }
            }
            .transformEnvironment(\._colorSchemeContrast) { value in
                if configuration.increasedContrast {
                    value = .increased
                }
            }
            .transformEnvironment(\._accessibilityReduceTransparency) { value in
                if configuration.reduceTransparency {
                    value = true
                }
            }
            .transformEnvironment(\._accessibilityReduceMotion) { value in
                if configuration.reduceMotion {
                    value = true
                }
            }
    }
}

/// DEBUG-only accessibility state probe exposed as `debug.a11yState`.
/// Its label reports the resolved environment plus viewport/safe-area geometry
/// so UI tests can verify overrides and Dynamic Island bounds deterministically.
struct DebugAccessibilityStateProbe: View {
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCompactHeight) private var isCompactHeight
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isDynamicIslandLimitedInWidth) private var isDynamicIslandLimitedInWidth

    var body: some View {
        GeometryReader { proxy in
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("debug.a11yState")
                .accessibilityLabel(Text(verbatim: stateDescription(proxy: proxy)))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func stateDescription(proxy: GeometryProxy) -> String {
        let direction = layoutDirection == .rightToLeft ? "rtl" : "ltr"
        let contrast = colorSchemeContrast == .increased ? "increased" : "standard"
        let scheme = colorScheme == .dark ? "dark" : "light"
        let width = Int(proxy.size.width.rounded())
        let height = Int(proxy.size.height.rounded())
        let windowInsets = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .safeAreaInsets ?? .zero
        let safeTop = Int(windowInsets.top.rounded())
        let safeBottom = Int(windowInsets.bottom.rounded())
        return [
            "layoutDirection=\(direction)",
            "dynamicType=\(DebugAccessibilityConfiguration.debugName(for: dynamicTypeSize))",
            "compactHeight=\(isCompactHeight ? 1 : 0)",
            "reduceTransparency=\(reduceTransparency ? 1 : 0)",
            "contrast=\(contrast)",
            "reduceMotion=\(reduceMotion ? 1 : 0)",
            "colorScheme=\(scheme)",
            "accent=\(accentChoice.rawValue)",
            "screen=\(width)x\(height)",
            "safeTop=\(safeTop)",
            "safeBottom=\(safeBottom)",
            "containerTop=\(Int(proxy.frame(in: .global).minY.rounded()))",
            "dynamicIslandLimited=\(isDynamicIslandLimitedInWidth ? 1 : 0)"
        ].joined(separator: ";")
    }
}

extension View {
    /// Applies DEBUG launch-argument accessibility overrides to the environment.
    func debugAccessibilityOverrides(
        _ configuration: DebugAccessibilityConfiguration = .current
    ) -> some View {
        modifier(DebugAccessibilityOverridesModifier(configuration: configuration))
    }
}

/// Deterministic mock scenarios for previews and simulator UI tests.
/// Activated with the `-mockScenario <name>` launch argument (DEBUG only).
enum DebugMockScenario: String, CaseIterable {
    case empty
    case disconnected
    case connecting
    case pairing
    case connected
    case reconnecting
    case failed
    case waking

    static let launchArgument = "-mockScenario"

    static var isRequestedInProcessArguments: Bool {
        fromProcessArguments() != nil
    }

    static func fromProcessArguments(
        _ arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> DebugMockScenario? {
        guard let index = arguments.firstIndex(of: launchArgument),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return DebugMockScenario(rawValue: arguments[index + 1])
    }

    @MainActor
    func apply(to store: WebOSStore) {
        let profile = Self.livingRoomProfile
        let bedroom = Self.bedroomProfile
        switch self {
        case .empty:
            store.applyPreviewState(
                profiles: [],
                connectionState: .disconnected,
                tvState: TVState()
            )
        case .disconnected:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .disconnected,
                tvState: TVState()
            )
        case .connecting:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .connecting
            )
        case .pairing:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .pairingPromptWaiting
            )
        case .connected:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .connected,
                tvState: Self.sampleTVState
            )
        case .reconnecting:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .reconnecting(attempt: 2, nextDelaySeconds: 4.0),
                tvState: Self.sampleTVState
            )
        case .failed:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .failed(.pairingTimedOut),
                lastError: .pairingTimedOut
            )
        case .waking:
            store.applyPreviewState(
                profiles: [profile, bedroom],
                activeProfileID: profile.id,
                connectionState: .disconnected,
                isWakingTV: true
            )
        }
    }

    // MARK: - Sample data

    static let livingRoomProfile = TVProfile(
        name: "Living Room OLED",
        host: "192.168.1.42",
        port: 3001,
        useTLS: true,
        macAddress: "AA:BB:CC:DD:EE:01"
    )

    static let bedroomProfile = TVProfile(
        name: "Bedroom TV",
        host: "192.168.1.55",
        port: 3000,
        useTLS: false,
        macAddress: nil
    )

    static let sampleTVState = TVState(
        volume: VolumeState(level: 22, isMuted: false),
        foregroundAppID: "netflix",
        powerState: .active,
        currentChannelNumber: "7",
        currentChannelName: "News",
        apps: [
            AppInfo(id: "netflix", title: "Netflix"),
            AppInfo(id: "youtube.leanback.v4", title: "YouTube"),
            AppInfo(id: "com.disney.disneyplus-prod", title: "Disney+"),
            AppInfo(id: "com.webos.app.primevideo", title: "Prime Video"),
            AppInfo(id: "com.apple.appletv", title: "Apple TV"),
            AppInfo(id: "com.webos.app.music", title: "Music")
        ],
        inputs: [
            InputInfo(id: "HDMI_1", label: "HDMI 1", appID: "com.webos.app.hdmi1", isConnected: true),
            InputInfo(id: "HDMI_2", label: "HDMI 2", appID: "com.webos.app.hdmi2", isConnected: false),
            InputInfo(id: "COMP_1", label: "Component", appID: "com.webos.app.component", isConnected: false)
        ]
    )
}

#endif
