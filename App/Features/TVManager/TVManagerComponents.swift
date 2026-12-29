// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import UIKit
import WebOSClient

/// Navigation routes pushed inside the TV Manager `NavigationStack`.
enum TVManagerRoute: Hashable {
    case add(prefill: DiscoveredTV?)
    case edit(TVProfile)
    case diagnostics
}

/// Compact glass action label used by TV Manager controls. Controls apply
/// `.remoteGlass` directly and never nest glass inside another glass surface.
struct TVManagerActionLabel: View {
    let title: String
    let systemImage: String
    let theme: RemoteiOSTheme
    var isLoading: Bool = false

    var body: some View {
        HStack(spacing: RemoteiOSSpacing.sm) {
            if isLoading {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
            }
            Text(verbatim: title)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(RemoteiOSTypography.subheadline.weight(.semibold))
        .foregroundStyle(theme.colors.primaryText)
        .padding(.horizontal, RemoteiOSSpacing.md)
        .padding(.vertical, RemoteiOSSpacing.sm)
        .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Static capsule badge for profile metadata such as `Active` or `wss`.
struct TVManagerBadge: View {
    let text: String
    let theme: RemoteiOSTheme
    var tint: Color?

    var body: some View {
        let resolvedTint = tint ?? theme.colors.secondaryText
        Text(verbatim: text)
            .font(RemoteiOSTypography.caption.weight(.semibold))
            .foregroundStyle(resolvedTint)
            .padding(.horizontal, RemoteiOSSpacing.sm)
            .padding(.vertical, RemoteiOSSpacing.xs)
            .background(theme.colors.elevatedFill, in: Capsule())
            .overlay {
                Capsule()
                    .stroke(resolvedTint.opacity(0.6), lineWidth: 1)
            }
    }
}

/// Labeled text input used by the TV profile editor. Applies the adaptive
/// semantic fill, 44pt minimum height, inline validation message, and
/// accessibility identifier on the text field itself.
struct TVManagerInputField: View {
    let label: LocalizedStringKey
    let prompt: LocalizedStringKey
    let identifier: String
    @Binding var text: String
    let errorMessage: String?
    let hint: LocalizedStringKey?
    let theme: RemoteiOSTheme
    let keyboardType: UIKeyboardType
    var capitalization: TextInputAutocapitalization = .never
    var autocorrectionDisabled: Bool = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let hasError = errorMessage != nil
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            Text(label)
                .font(RemoteiOSTypography.subheadline.weight(.semibold))
                .foregroundStyle(theme.colors.primaryText)
            TextField(
                label,
                text: $text,
                prompt: Text(prompt)
            )
            .font(RemoteiOSTypography.body)
            .foregroundStyle(theme.colors.primaryText)
            .tint(theme.accentColor)
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled(autocorrectionDisabled)
            .keyboardType(keyboardType)
            .padding(.horizontal, RemoteiOSSpacing.md)
            .padding(.vertical, RemoteiOSSpacing.sm)
            .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
            .background(theme.colors.elevatedFill, in: shape)
            .overlay {
                shape.stroke(
                    hasError ? theme.colors.error : theme.colors.separator,
                    lineWidth: hasError ? 2 : 1
                )
            }
            .accessibilityIdentifier(identifier)
            .accessibilityLabel(Text(label))

            if let errorMessage {
                Text(verbatim: errorMessage)
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(identifier).error")
            } else if let hint {
                Text(hint)
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Static hairline separator used inside cards.
struct TVManagerSeparator: View {
    let theme: RemoteiOSTheme

    var body: some View {
        Rectangle()
            .fill(theme.colors.separator)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
