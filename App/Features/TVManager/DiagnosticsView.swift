// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import UIKit
import WebOSClient

/// Stateful Diagnostics screen that fetches a privacy-safe `DiagnosticsSnapshot`
/// from `WebOSStore` on appear and on Refresh.
struct DiagnosticsView: View {
    @Environment(WebOSStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice

    @State private var snapshot: DiagnosticsSnapshot?
    @State private var isRefreshing = false
    @State private var didCopy = false
    @State private var copyHapticTrigger = 0

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()

            if let snapshot {
                DiagnosticsContentView(
                    snapshot: snapshot,
                    isRefreshing: isRefreshing,
                    didCopy: didCopy,
                    onRefresh: {
                        Task { @MainActor in
                            await refresh()
                        }
                    },
                    onCopy: {
                        copy(snapshot)
                    }
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
                        HStack(spacing: RemoteiOSSpacing.sm) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(theme.accentColor)
                            Text("Loading diagnostics…")
                                .font(RemoteiOSTypography.subheadline)
                                .foregroundStyle(theme.colors.secondaryText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .remoteCardSurface()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                    .padding(.top, RemoteiOSSpacing.md)
                    .padding(.bottom, RemoteiOSSpacing.xxxl)
                }
                .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
                .accessibilityIdentifier("diagnosticsContent")
            }
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await refresh()
        }
        .remoteSensoryFeedback(
            .success,
            trigger: copyHapticTrigger,
            condition: { $0 != $1 }
        )
    }

    private func refresh() async {
        if snapshot != nil {
            isRefreshing = true
        }
        let updated = await store.makeDiagnosticsSnapshot()
        snapshot = updated
        isRefreshing = false
        didCopy = false
    }

    private func copy(_ snapshot: DiagnosticsSnapshot) {
        UIPasteboard.general.string = snapshot.exportedText
        didCopy = true
        copyHapticTrigger += 1
    }
}

/// Pure presentation of a `DiagnosticsSnapshot`. Renders only privacy-safe
/// snapshot fields and safe exported text for copying.
struct DiagnosticsContentView: View {
    let snapshot: DiagnosticsSnapshot
    var isRefreshing: Bool = false
    var didCopy: Bool = false
    var onRefresh: (() -> Void)?
    var onCopy: (() -> Void)?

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
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSSpacing.lg) {
                    actionRow(theme: theme)
                    if didCopy {
                        Text("Copied")
                            .font(RemoteiOSTypography.footnote)
                            .foregroundStyle(theme.colors.success)
                            .accessibilityIdentifier("diagnostics.copiedConfirmation")
                    }
                    privacyCard(theme: theme)
                    connectionCard(theme: theme)
                    certificateCard(theme: theme)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                .padding(.top, isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md)
                .padding(.bottom, RemoteiOSSpacing.huge)
            }
            .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
            .accessibilityIdentifier("diagnosticsContent")
        }
    }

    // MARK: - Values

    private var endpointText: String {
        if let host = snapshot.endpointHost, let port = snapshot.endpointPort {
            return "\(host):\(port)"
        }
        return snapshot.endpointHost ?? "None"
    }

    private var schemeText: String {
        snapshot.scheme ?? "None"
    }

    private var lastErrorText: String {
        snapshot.lastErrorCode ?? "None"
    }

    private var latencyText: String {
        guard let latency = snapshot.latencyMilliseconds else {
            return String(localized: "Not available")
        }
        return "\(latency) ms"
    }

    private var reconnectText: String {
        guard let attempt = snapshot.reconnectAttempt else {
            return "None"
        }
        return String(attempt)
    }

    private var fingerprintText: String {
        snapshot.certificateFingerprint ?? "None"
    }

    // MARK: - Actions

    private func actionRow(theme: RemoteiOSTheme) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    refreshButton(theme: theme)
                    copyButton(theme: theme)
                }
            } else {
                HStack(spacing: RemoteiOSLayout.glassClusterSpacing) {
                    refreshButton(theme: theme)
                    copyButton(theme: theme)
                }
            }
        }
    }

    private func refreshButton(theme: RemoteiOSTheme) -> some View {
        Button {
            onRefresh?()
        } label: {
            TVManagerActionLabel(
                title: String(localized: "Refresh"),
                systemImage: "arrow.clockwise",
                theme: theme,
                isLoading: isRefreshing
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassControl)
        .disabled(isRefreshing)
        .accessibilityHint(Text("Reloads the diagnostics snapshot"))
        .accessibilityIdentifier("diagnostics.refreshButton")
    }

    private func copyButton(theme: RemoteiOSTheme) -> some View {
        Button {
            onCopy?()
        } label: {
            TVManagerActionLabel(
                title: didCopy ? String(localized: "Copied") : String(localized: "Copy"),
                systemImage: didCopy ? "checkmark" : "doc.on.doc",
                theme: theme
            )
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(.glassPrimary)
        .accessibilityLabel(Text("Copy Diagnostics"))
        .accessibilityHint(Text("Copies the privacy-safe diagnostics summary"))
        .accessibilityIdentifier("diagnostics.copyButton")
    }

    // MARK: - Cards

    private func privacyCard(theme: RemoteiOSTheme) -> some View {
        HStack(alignment: .top, spacing: RemoteiOSSpacing.sm) {
            Image(systemName: "lock.shield")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text("Privacy")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                Text("Diagnostics never include pairing keys.")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Pairing keys are never shown or exported.")
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
        .accessibilityElement(children: .combine)
    }

    private func connectionCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            Text("Connection")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityAddTraits(.isHeader)
            valueRow(label: "Endpoint", value: endpointText, theme: theme)
            TVManagerSeparator(theme: theme)
            valueRow(label: "Scheme", value: schemeText, theme: theme)
            TVManagerSeparator(theme: theme)
            connectionStateRow(theme: theme)
            TVManagerSeparator(theme: theme)
            valueRow(label: "Last Error Code", value: lastErrorText, theme: theme)
            TVManagerSeparator(theme: theme)
            valueRow(label: "Latency", value: latencyText, theme: theme)
            TVManagerSeparator(theme: theme)
            valueRow(label: "Reconnect Attempt", value: reconnectText, theme: theme)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
    }

    private func certificateCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            Text("Certificate SHA-256 Fingerprint")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityAddTraits(.isHeader)
            if let fingerprint = snapshot.certificateFingerprint, !fingerprint.isEmpty {
                Text(verbatim: fingerprint)
                    .font(.system(.footnote, design: .monospaced).weight(.medium))
                    .foregroundStyle(theme.colors.primaryText)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(RemoteiOSSpacing.sm)
                    .background(
                        theme.colors.elevatedFill,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
            } else {
                Text("None")
                    .font(RemoteiOSTypography.numericBody)
                    .foregroundStyle(theme.colors.secondaryText)
            }
            Text("Compare this fingerprint with the certificate presented by your TV.")
                .font(RemoteiOSTypography.footnote)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
    }

    private func valueRow(
        label: LocalizedStringKey,
        value: String,
        theme: RemoteiOSTheme
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.md) {
            Text(label)
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.secondaryText)
            Spacer(minLength: RemoteiOSSpacing.sm)
            Text(verbatim: value)
                .font(RemoteiOSTypography.numericBody)
                .foregroundStyle(theme.colors.primaryText)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }

    private func connectionStateRow(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus(connectionState: snapshot.connectionState)
        return VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: RemoteiOSSpacing.md) {
                Text("Connection State")
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                Spacer(minLength: RemoteiOSSpacing.sm)
                HStack(spacing: RemoteiOSSpacing.sm) {
                    ShellStatusIndicator(status: status, tint: status.tint(in: theme))
                    Text(status.label)
                        .font(RemoteiOSTypography.subheadline.weight(.semibold))
                        .foregroundStyle(theme.colors.primaryText)
                }
            }
            Text(verbatim: DiagnosticsSnapshot.stateCode(snapshot.connectionState))
                .font(RemoteiOSTypography.numericCaption)
                .foregroundStyle(theme.colors.secondaryText)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}
