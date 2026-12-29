// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

// MARK: - Mode model

/// Top-level control modes for the Remote tab.
enum RemoteMode: String, CaseIterable, Identifiable, Sendable {
    case dpad
    case media
    case numeric

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .dpad: "D-Pad"
        case .media: "Media"
        case .numeric: "123"
        }
    }

    var accessibilityLabel: LocalizedStringKey {
        switch self {
        case .dpad: "D-Pad"
        case .media: "Media"
        case .numeric: "Numeric Keypad"
        }
    }

    var accessibilityHint: LocalizedStringKey {
        switch self {
        case .dpad: "Shows directional navigation and TV controls"
        case .media: "Shows media playback and color keys"
        case .numeric: "Shows the numeric keypad"
        }
    }

    var identifier: String {
        "remote.mode.\(rawValue)"
    }
}

// MARK: - Hardware command button

/// Circular or rounded glass hardware key that sends a single `RemoteCommand`.
struct RemoteCommandButton: View {
    @Environment(WebOSStore.self) private var store

    let command: RemoteCommand
    let identifier: String
    let accessibilityLabel: LocalizedStringKey
    let accessibilityHint: LocalizedStringKey
    let theme: RemoteiOSTheme
    let glass: GlassToken
    var systemImage: String?
    var text: LocalizedStringKey?
    var width: CGFloat = 56
    var height: CGFloat = 56
    var isEnabled: Bool = true

    @State private var pressTick = 0

    var body: some View {
        Button {
            guard isEnabled else { return }
            pressTick &+= 1
            Task {
                _ = await store.sendCommand(command)
            }
        } label: {
            labelContent
                .frame(width: width, height: height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .remoteGlass(glass)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(accessibilityHint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }

    @ViewBuilder
    private var labelContent: some View {
        if let systemImage {
            Image(systemName: systemImage)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityHidden(true)
        } else if let text {
            Text(text)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Color key button

/// Color key with a semantic colored swatch inside its glass surface.
struct RemoteColorKeyButton: View {
    @Environment(WebOSStore.self) private var store

    let command: RemoteCommand
    let identifier: String
    let label: LocalizedStringKey
    let hint: LocalizedStringKey
    let swatchColor: Color
    let theme: RemoteiOSTheme
    let glass: GlassToken
    let size: CGFloat
    let isEnabled: Bool

    @State private var pressTick = 0

    var body: some View {
        Button {
            guard isEnabled else { return }
            pressTick &+= 1
            Task {
                _ = await store.sendCommand(command)
            }
        } label: {
            Circle()
                .fill(swatchColor)
                .frame(width: size * 0.42, height: size * 0.42)
                .overlay {
                    Circle()
                        .stroke(
                            theme.colors.primaryText.opacity(0.28),
                            lineWidth: 1
                        )
                }
                .frame(width: size, height: size)
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .remoteGlass(glass)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text(label))
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }
}

// MARK: - Glass action button

/// Full-width pill-shaped glass button used for connection and power actions.
struct RemoteActionButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let identifier: String
    let hint: LocalizedStringKey
    let glass: GlassToken
    let theme: RemoteiOSTheme
    var isLoading: Bool = false
    var isEnabled: Bool = true
    let action: () -> Void

    @State private var pressTick = 0

    var body: some View {
        Button {
            guard isEnabled else { return }
            pressTick &+= 1
            action()
        } label: {
            Label {
                Text(title)
            } icon: {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: systemImage)
                }
            }
            .labelStyle(.titleAndIcon)
            .font(RemoteiOSTypography.headline)
            .foregroundStyle(theme.colors.primaryText)
            .multilineTextAlignment(.center)
            .padding(.horizontal, RemoteiOSSpacing.lg)
            .padding(.vertical, RemoteiOSSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: RemoteiOSLayout.minimumHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .remoteGlass(glass)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }
}

// MARK: - Icon-only glass button

/// Compact icon-only glass action for persistent chrome such as TV Manager.
struct RemoteIconActionButton: View {
    let systemImage: String
    let accessibilityLabel: LocalizedStringKey
    let hint: LocalizedStringKey
    let identifier: String
    let glass: GlassToken
    let theme: RemoteiOSTheme
    let action: () -> Void

    @State private var pressTick = 0

    var body: some View {
        Button {
            pressTick &+= 1
            action()
        } label: {
            Image(systemName: systemImage)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .frame(
                    minWidth: RemoteiOSLayout.minimumHitTarget,
                    minHeight: RemoteiOSLayout.minimumHitTarget
                )
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .remoteGlass(glass)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }
}

// MARK: - Mode selector

/// Segmented `D-Pad | Media | 123` selector rendered as one glass cluster.
struct RemoteModeSelector: View {
    @Binding var selection: RemoteMode
    let theme: RemoteiOSTheme
    let isEnabled: Bool

    var body: some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                ForEach(RemoteMode.allCases) { mode in
                    modeButton(mode)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Remote Mode"))
    }

    private func modeButton(_ mode: RemoteMode) -> some View {
        let isSelected = selection == mode
        return Button {
            selection = mode
        } label: {
            Text(mode.title)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, RemoteiOSSpacing.xs)
                .padding(.vertical, RemoteiOSSpacing.sm)
                .frame(maxWidth: .infinity, minHeight: RemoteiOSLayout.minimumHitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .remoteGlass(isSelected ? .glassPrimary : .glassControl)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text(mode.accessibilityLabel))
        .accessibilityHint(Text(mode.accessibilityHint))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(mode.identifier)
    }
}

// MARK: - Adaptive action row

/// Lays out glass action buttons side by side, or vertically at accessibility
/// text sizes so labels remain readable without truncation.
struct RemoteAdaptiveActionRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: RemoteiOSLayout.glassClusterSpacing))
            : AnyLayout(HStackLayout(spacing: RemoteiOSLayout.glassClusterSpacing))
        layout {
            content
        }
    }
}
