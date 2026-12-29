// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// Root TV Manager status card reflecting the active profile's connection and
/// pairing state. Shown near the top of the sheet so the 60s pairing countdown
/// is visible without scrolling.
struct PairingStatusCard: View {
    @Environment(WebOSStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight

    @State private var releaseHapticTrigger = 0
    @State private var errorHapticTrigger = 0

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        Group {
            switch store.connectionState {
            case .disconnected:
                if let error = store.lastError {
                    disconnectedErrorContent(error: error, theme: theme)
                }
            case .connecting:
                connectingContent(theme: theme)
            case .pairingPromptWaiting:
                pairingContent(theme: theme)
            case .connected:
                connectedContent(theme: theme)
            case .reconnecting(let attempt, let nextDelaySeconds):
                reconnectingContent(
                    attempt: attempt,
                    nextDelaySeconds: nextDelaySeconds,
                    theme: theme
                )
            case .failed(let error):
                failedContent(error: error, theme: theme)
            }
        }
        .onChange(of: stateSignature) { _, _ in
            switch store.connectionState {
            case .pairingPromptWaiting:
                releaseHapticTrigger += 1
            case .failed:
                errorHapticTrigger += 1
            default:
                break
            }
        }
        .remoteSensoryFeedback(
            .release,
            trigger: releaseHapticTrigger,
            condition: { $0 != $1 }
        )
        .remoteSensoryFeedback(
            .error,
            trigger: errorHapticTrigger,
            condition: { $0 != $1 }
        )
    }

    private var stateSignature: String {
        switch store.connectionState {
        case .disconnected: "disconnected"
        case .connecting: "connecting"
        case .pairingPromptWaiting: "pairing"
        case .connected: "connected"
        case .reconnecting(let attempt, _): "reconnecting-\(attempt)"
        case .failed(let error): "failed-\(error.diagnosticCode)"
        }
    }

    private var activeName: String {
        store.activeProfile?.name ?? String(localized: "TV")
    }

    // MARK: - State content

    private func disconnectedErrorContent(error: WebOSError, theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            ShellErrorCard(error: error)
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                Button {
                    store.clearLastError()
                } label: {
                    TVManagerActionLabel(
                        title: String(localized: "Dismiss"),
                        systemImage: "xmark",
                        theme: theme
                    )
                }
                .buttonStyle(.plain)
                .remoteHitTarget()
                .remoteGlass(.glassControl)
                .accessibilityHint(Text("Clears the current error message"))
                .accessibilityIdentifier("tvManager.pairingDismiss")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tvManager.pairingCard")
    }

    private func connectingContent(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus.connecting
        let tint = status.tint(in: theme)
        return VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                ShellStatusIndicator(status: status, tint: tint)
                Text("Connecting to \(activeName)…")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Opening a secure session with your TV.")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            actionRow {
                cancelButton(theme: theme)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tvManager.pairingCard")
    }

    private func pairingContent(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus.pairing
        let tint = status.tint(in: theme)
        return VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                ShellStatusIndicator(status: status, tint: tint)
                Text("Accept the pairing request on your TV")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: activeName)
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .lineLimit(2)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                pairingCountdown(at: context.date, theme: theme)
            }

            actionRow {
                cancelButton(theme: theme)
                retryButton(theme: theme, title: String(localized: "Retry"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tvManager.pairingCard")
    }

    private func pairingCountdown(at date: Date, theme: RemoteiOSTheme) -> some View {
        let remaining = store.pairingSecondsRemaining(at: date) ?? 0
        let total = max(store.pairingTimeoutSeconds, 1)
        let wholeSeconds = max(0, Int(remaining.rounded(.up)))
        let minutes = wholeSeconds / 60
        let seconds = wholeSeconds % 60
        let formatted = String(format: "%d:%02d", minutes, seconds)
        let progress = min(max((total - remaining) / total, 0), 1)
        return VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            ProgressView(value: progress, total: 1)
                .tint(theme.accentColor)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.sm) {
                Text("Time remaining")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                Spacer(minLength: RemoteiOSSpacing.sm)
                Text(verbatim: formatted)
                    .font(RemoteiOSTypography.numericTitle)
                    .foregroundStyle(theme.colors.primaryText)
                    .monospacedDigit()
                    .accessibilityLabel(
                        Text(verbatim: "\(formatted), \(wholeSeconds) seconds remaining")
                    )
                    .accessibilityIdentifier("tvManager.pairingCountdown")
            }
        }
    }

    private func connectedContent(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus.connected
        let tint = status.tint(in: theme)
        return VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                ShellStatusIndicator(status: status, tint: tint)
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    Text("Connected")
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                    Text(verbatim: activeName)
                        .font(RemoteiOSTypography.subheadline)
                        .foregroundStyle(theme.colors.secondaryText)
                        .lineLimit(2)
                }
                Spacer(minLength: RemoteiOSSpacing.sm)
            }
            actionRow {
                Button {
                    Task {
                        await store.disconnect()
                    }
                } label: {
                    TVManagerActionLabel(
                        title: String(localized: "Disconnect"),
                        systemImage: "wifi.slash",
                        theme: theme
                    )
                }
                .buttonStyle(.plain)
                .remoteHitTarget()
                .remoteGlass(.glassControl)
                .accessibilityHint(Text("Disconnects from the active TV"))
                .accessibilityIdentifier("tvManager.pairingDisconnect")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tvManager.pairingCard")
    }

    private func reconnectingContent(
        attempt: Int,
        nextDelaySeconds: Double,
        theme: RemoteiOSTheme
    ) -> some View {
        let status = ShellConnectionStatus.reconnecting
        let tint = status.tint(in: theme)
        let delayText: String
        if nextDelaySeconds == nextDelaySeconds.rounded() {
            delayText = String(Int(nextDelaySeconds))
        } else {
            delayText = String(format: "%.1f", nextDelaySeconds)
        }
        return VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.sm) {
                ShellStatusIndicator(status: status, tint: tint)
                Text("Reconnecting… Attempt \(attempt), retrying in \(delayText)s")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: activeName)
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
                .lineLimit(2)
            actionRow {
                cancelButton(theme: theme)
                retryButton(theme: theme, title: String(localized: "Retry Now"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tvManager.pairingCard")
    }

    private func failedContent(error: WebOSError, theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            ShellErrorCard(error: error)
            GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
                Button {
                    Task {
                        await store.cancelConnection()
                    }
                } label: {
                    TVManagerActionLabel(
                        title: String(localized: "Cancel"),
                        systemImage: "xmark",
                        theme: theme
                    )
                }
                .buttonStyle(.plain)
                .remoteHitTarget()
                .remoteGlass(.glassControl)
                .accessibilityHint(Text("Clears the error and cancels the connection"))
                .accessibilityIdentifier("tvManager.pairingCancel")

                Button {
                    Task {
                        _ = await store.reconnect()
                    }
                } label: {
                    TVManagerActionLabel(
                        title: String(localized: "Retry"),
                        systemImage: "arrow.clockwise",
                        theme: theme
                    )
                }
                .buttonStyle(.plain)
                .remoteHitTarget()
                .remoteGlass(.glassPrimary)
                .accessibilityHint(Text("Tries connecting to the active TV again"))
                .accessibilityIdentifier("tvManager.pairingRetry")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tvManager.pairingCard")
    }

    // MARK: - Shared actions

    @ViewBuilder
    private func actionRow<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                content()
            }
        }
    }

    private func cancelButton(theme: RemoteiOSTheme) -> some View {
        Button {
            Task {
                await store.cancelConnection()
            }
        } label: {
            TVManagerActionLabel(
                title: String(localized: "Cancel"),
                systemImage: "xmark",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassControl)
        .accessibilityHint(Text("Cancels the connection attempt"))
        .accessibilityIdentifier("tvManager.pairingCancel")
    }

    private func retryButton(theme: RemoteiOSTheme, title: String) -> some View {
        Button {
            Task {
                _ = await store.reconnect()
            }
        } label: {
            TVManagerActionLabel(
                title: title,
                systemImage: "arrow.clockwise",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassPrimary)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityHint(Text("Retries connecting to the active TV"))
        .accessibilityIdentifier("tvManager.pairingRetry")
    }
}
