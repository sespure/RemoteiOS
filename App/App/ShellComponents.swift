// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

// MARK: - Connection status presentation

/// Concise, localized presentation mapping for every `ConnectionState` case.
/// Shared by the shell header pill and the placeholder status cards.
enum ShellConnectionStatus: String, CaseIterable, Equatable, Sendable {
    case disconnected
    case connecting
    case pairing
    case connected
    case reconnecting
    case failed

    init(connectionState: ConnectionState) {
        switch connectionState {
        case .disconnected:
            self = .disconnected
        case .connecting:
            self = .connecting
        case .pairingPromptWaiting:
            self = .pairing
        case .connected:
            self = .connected
        case .reconnecting:
            self = .reconnecting
        case .failed:
            self = .failed
        }
    }

    /// Localized status label for inline `Text` rendering.
    var label: LocalizedStringKey {
        switch self {
        case .disconnected: "Disconnected"
        case .connecting: "Connecting…"
        case .pairing: "Pairing…"
        case .connected: "Connected"
        case .reconnecting: "Reconnecting…"
        case .failed: "Error"
        }
    }

    /// Localized status label as a `String` for composed accessibility and
    /// error text. Uses the same catalog keys as `label`.
    var plainLabel: String {
        switch self {
        case .disconnected: String(localized: "Disconnected")
        case .connecting: String(localized: "Connecting…")
        case .pairing: String(localized: "Pairing…")
        case .connected: String(localized: "Connected")
        case .reconnecting: String(localized: "Reconnecting…")
        case .failed: String(localized: "Error")
        }
    }

    /// Semantic status tint derived from the active design-system theme.
    func tint(in theme: RemoteiOSTheme) -> Color {
        switch self {
        case .disconnected:
            theme.colors.tertiaryText
        case .connecting, .reconnecting:
            theme.colors.warning
        case .pairing:
            theme.accentColor
        case .connected:
            theme.colors.success
        case .failed:
            theme.colors.error
        }
    }

    /// Whether the status indicator should show an activity spinner.
    var showsProgressIndicator: Bool {
        switch self {
        case .connecting, .pairing, .reconnecting:
            true
        case .disconnected, .connected, .failed:
            false
        }
    }
}

/// Status dot or activity spinner paired with a `ShellConnectionStatus`.
/// Purely decorative; callers expose the status text separately.
struct ShellStatusIndicator: View {
    let status: ShellConnectionStatus
    let tint: Color

    var body: some View {
        Group {
            if status.showsProgressIndicator {
                ProgressView()
                    .controlSize(.mini)
                    .tint(tint)
            } else {
                Circle()
                    .fill(tint)
                    .frame(width: 10, height: 10)
            }
        }
        .frame(width: 12, height: 12)
        .accessibilityHidden(true)
    }
}

// MARK: - Error summaries

extension WebOSError {
    /// Concise, privacy-safe user-facing summary. Never includes `client-key`
    /// or any other key material.
    var shellSummary: String {
        switch self {
        case .invalidAddress:
            return String(localized: "Invalid address")
        case .nonPrivateAddress:
            return String(localized: "Address must be a private or link-local IPv4 address")
        case .invalidPort:
            return String(localized: "Invalid port")
        case .invalidMACAddress:
            return String(localized: "Invalid MAC address")
        case .localNetworkPermissionDenied:
            return String(localized: "Local Network permission is required. Enable it in Settings.")
        case .connectionFailed(let underlying):
            let summary = String(localized: "Connection failed")
            return underlying.isEmpty ? summary : "\(summary): \(underlying)"
        case .tlsValidationFailed(let reason):
            let summary = String(localized: "TLS validation failed")
            return reason.isEmpty ? summary : "\(summary): \(reason)"
        case .pairingRejected:
            return String(localized: "Pairing was rejected on the TV")
        case .pairingTimedOut:
            return String(localized: "Pairing timed out. Try again.")
        case .clientKeyExpired:
            return String(localized: "Saved pairing expired. Pair again.")
        case .requestTimedOut:
            return String(localized: "The TV did not respond")
        case .tvError(let code, let message):
            let summary = String(localized: "TV error")
            let codeSuffix = code.map { " \($0)" } ?? ""
            return message.isEmpty ? "\(summary)\(codeSuffix)" : "\(summary)\(codeSuffix): \(message)"
        case .authorizationRequired(let code, _):
            let summary = String(localized: "TV denied this settings request")
            let pairingGuidance = String(localized: "Confirm the selected TV. If this persists, remove RemoteiOS from the TV’s paired-device list and pair again by approving the prompt on the TV.")
            return "\(summary) (\(code ?? 401)). \(pairingGuidance)"
        case .malformedMessage:
            return String(localized: "Unexpected response from the TV")
        case .pointerSocketUnavailable:
            return String(localized: "Pointer socket unavailable")
        case .unsupportedOnModel:
            return String(localized: "Not supported on this TV")
        case .wakeOnLANFailed(let underlying):
            let summary = String(localized: "Wake-on-LAN failed")
            return underlying.isEmpty ? summary : "\(summary): \(underlying)"
        case .keychainError(let status):
            return "\(String(localized: "Keychain error")) (\(status))"
        case .notConnected:
            return String(localized: "Not connected to a TV")
        case .disconnected:
            return String(localized: "Disconnected from the TV")
        case .cancelled:
            return String(localized: "Cancelled")
        }
    }
}

// MARK: - Shared shell cards

/// Static semantic card that surfaces `WebOSStore.lastError` inside tab
/// content. Never rendered in the shell header and never uses glass.
struct ShellErrorCard: View {
    let error: WebOSError

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.error)
                    .accessibilityHidden(true)
                Text("Last Error")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
            }
            Text(verbatim: error.shellSummary)
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface()
        .accessibilityElement(children: .combine)
    }
}

/// Floating persistent error pill anchored above the tab bar (M4.16).
/// Never auto-dismisses; dismiss only when the user swipes it away.
struct ShellErrorPillBanner: View {
    let error: WebOSError
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var dragOffset: CGSize = .zero

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        let shape = Capsule()
        let borderOpacity: Double = colorSchemeContrast == .increased ? 0.9 : 0.45

        HStack(spacing: RemoteiOSSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(RemoteiOSTypography.subheadline.weight(.semibold))
                .foregroundStyle(theme.colors.error)
                .accessibilityHidden(true)

            Text(verbatim: error.shellSummary)
                .font(RemoteiOSTypography.footnote.weight(.medium))
                .foregroundStyle(theme.colors.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, RemoteiOSSpacing.lg)
        .padding(.vertical, RemoteiOSSpacing.sm + 2)
        .frame(maxWidth: .infinity, minHeight: RemoteiOSLayout.minimumHitTarget, alignment: .leading)
        .background {
            if reduceTransparency {
                shape.fill(theme.colors.cardFill)
            } else {
                shape.fill(.ultraThinMaterial)
            }
        }
        .overlay {
            shape.stroke(
                theme.colors.error.opacity(borderOpacity),
                lineWidth: colorSchemeContrast == .increased ? 2 : 1
            )
        }
        .shadow(color: theme.colors.error.opacity(colorScheme == .dark ? 0.25 : 0.12), radius: 12, x: 0, y: 6)
        .offset(x: dragOffset.width, y: max(0, dragOffset.height))
        .opacity(dismissOpacity)
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    dragOffset = value.translation
                }
                .onEnded { value in
                    let shouldDismiss = abs(value.translation.width) > 90
                        || value.translation.height > 44
                        || abs(value.predictedEndTranslation.width) > 150
                        || value.predictedEndTranslation.height > 90
                    if shouldDismiss {
                        withAnimation(reduceMotion ? nil : RemoteMotion.quick) {
                            dragOffset = CGSize(
                                width: abs(value.translation.width) > 40 ? (value.translation.width > 0 ? 400 : -400) : 0,
                                height: value.translation.height > 20 ? 120 : 0
                            )
                        }
                        onDismiss()
                    } else {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.8)) {
                            dragOffset = .zero
                        }
                    }
                }
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: error.shellSummary))
        .accessibilityHint(Text("Swipe to dismiss"))
        .accessibilityAction(named: Text("Dismiss")) {
            onDismiss()
        }
        .accessibilityIdentifier("shell.errorPillBanner")
    }

    private var dismissOpacity: Double {
        let distance = max(abs(dragOffset.width) / 180, max(0, dragOffset.height) / 100)
        return max(0.25, 1.0 - distance * 0.65)
    }
}

/// Shared label for glass action buttons: localized title, SF Symbol icon or
/// inline progress indicator, 44pt minimum height, and 4pt-grid padding.
struct ShellGlassActionLabel: View {
    let title: String
    let systemImage: String
    let theme: RemoteiOSTheme
    var isLoading: Bool = false

    var body: some View {
        Label {
            Text(verbatim: title)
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
        .padding(.horizontal, RemoteiOSSpacing.lg)
        .padding(.vertical, RemoteiOSSpacing.sm)
        .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
        .contentShape(Rectangle())
    }
}

/// Section heading used across placeholder tab content and sheets.
struct ShellSectionHeader: View {
    let title: LocalizedStringKey

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        let theme = RemoteiOSTheme(colorScheme: colorScheme, contrast: colorSchemeContrast)
        Text(title)
            .font(RemoteiOSTypography.headline)
            .foregroundStyle(theme.colors.primaryText)
            .accessibilityAddTraits(.isHeader)
    }
}
