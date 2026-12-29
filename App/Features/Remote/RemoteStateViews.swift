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

/// Static semantic status card summarizing the active TV and connection state.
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
