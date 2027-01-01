// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import SwiftUI
import WebOSClient

/// Add/Edit form for a saved TV profile. Validates RFC1918/link-local IPv4
/// hosts, ports, and optional MAC addresses before persisting via `WebOSStore`.
struct ProfileEditorView: View {
    let existingProfile: TVProfile?
    let prefill: DiscoveredTV?
    let defaultPrefersTLS: Bool
    let onSaved: @MainActor (TVProfile, Bool) -> Void

    @Environment(WebOSStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight

    @State private var name: String
    @State private var host: String
    @State private var portText: String
    @State private var useTLS: Bool
    @State private var macAddress: String
    @State private var alwaysReady: Bool
    @State private var formError: String?
    @State private var didAttemptSave = false
    @State private var isSaving = false
    @State private var successHapticTrigger = 0
    @State private var errorHapticTrigger = 0
    @State private var resetPinMessage: String?
    @State private var resetPinSucceeded = false
    @State private var isResettingPin = false
    @State private var showResetPinAlert = false

    init(
        existingProfile: TVProfile? = nil,
        prefill: DiscoveredTV? = nil,
        defaultPrefersTLS: Bool = true,
        onSaved: @escaping @MainActor (TVProfile, Bool) -> Void = { _, _ in }
    ) {
        self.existingProfile = existingProfile
        self.prefill = prefill
        self.defaultPrefersTLS = defaultPrefersTLS
        self.onSaved = onSaved

        let initialName: String
        let initialHost: String
        let initialTLS: Bool
        let initialPort: Int
        let initialMAC: String
        let initialAlwaysReady: Bool

        if let existingProfile {
            initialName = existingProfile.name
            initialHost = existingProfile.host
            initialTLS = existingProfile.useTLS
            initialPort = existingProfile.port
            initialMAC = existingProfile.macAddress ?? ""
            initialAlwaysReady = existingProfile.alwaysReady
        } else if let prefill {
            initialName = prefill.name
            initialHost = prefill.host ?? ""
            if let port = prefill.port {
                initialTLS = port == TVProfile.defaultTLSPort
                initialPort = port
            } else {
                initialTLS = defaultPrefersTLS
                initialPort = defaultPrefersTLS
                    ? TVProfile.defaultTLSPort
                    : TVProfile.defaultPlaintextPort
            }
            initialMAC = ""
            initialAlwaysReady = false
        } else {
            initialName = ""
            initialHost = ""
            initialTLS = defaultPrefersTLS
            initialPort = defaultPrefersTLS
                ? TVProfile.defaultTLSPort
                : TVProfile.defaultPlaintextPort
            initialMAC = ""
            initialAlwaysReady = false
        }

        _name = State(initialValue: initialName)
        _host = State(initialValue: initialHost)
        _portText = State(initialValue: String(initialPort))
        _useTLS = State(initialValue: initialTLS)
        _macAddress = State(initialValue: initialMAC)
        _alwaysReady = State(initialValue: initialAlwaysReady)
    }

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
                    if let formError {
                        errorBanner(formError, theme: theme)
                    }
                    detailsCard(theme: theme)
                    tlsCard(theme: theme)
                    macCard(theme: theme)
                    if existingProfile != nil && useTLS {
                        resetPinCard(theme: theme)
                    }
                    saveAndConnectSection(theme: theme)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
                .padding(.top, isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md)
                .padding(.bottom, RemoteiOSSpacing.huge)
            }
            .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
            .accessibilityIdentifier("tvManager.editorContent")
        }
        .navigationTitle(existingProfile == nil ? "Add TV" : "Edit TV")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(existingProfile == nil)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
                .accessibilityIdentifier("tvManager.editor.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    save(connectAfterSave: false)
                }
                .disabled(isSaving)
                .accessibilityIdentifier("tvManager.editor.save")
            }
        }
        .alert("Reset Certificate Pin?", isPresented: $showResetPinAlert) {
            Button("Reset", role: .destructive) {
                resetCertificatePin()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The next connection will trust this TV's certificate again.")
        }
        .onChange(of: fieldSnapshot) { _, _ in
            if !isSaving {
                formError = nil
            }
        }
        .remoteSensoryFeedback(
            .success,
            trigger: successHapticTrigger,
            condition: { $0 != $1 }
        )
        .remoteSensoryFeedback(
            .error,
            trigger: errorHapticTrigger,
            condition: { $0 != $1 }
        )
        .remoteSensoryFeedback(
            .selection,
            trigger: useTLS,
            condition: { $0 != $1 }
        )
    }

    // MARK: - Validation

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedHost: String {
        host.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedMAC: String {
        macAddress.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var parsedPort: Int? {
        Int(portText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var fieldSnapshot: String {
        "\(name)|\(host)|\(portText)|\(useTLS)|\(macAddress)|\(alwaysReady)"
    }

    private var nameError: String? {
        guard trimmedName.isEmpty else { return nil }
        return didAttemptSave ? String(localized: "Enter a name for this TV") : nil
    }

    private var hostError: String? {
        guard !trimmedHost.isEmpty else {
            return didAttemptSave ? String(localized: "Enter the TV's IPv4 address") : nil
        }
        do {
            _ = try IPAddressValidator.validateLocalIPv4(trimmedHost)
            return nil
        } catch {
            return error.shellSummary
        }
    }

    private var portError: String? {
        let raw = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            return didAttemptSave
                ? String(localized: "Enter a port between 1 and 65535")
                : nil
        }
        guard let port = Int(raw) else {
            return String(localized: "Enter a port between 1 and 65535")
        }
        do {
            _ = try IPAddressValidator.validatePort(port)
            return nil
        } catch {
            return error.shellSummary
        }
    }

    private var macError: String? {
        guard !trimmedMAC.isEmpty else { return nil }
        do {
            _ = try IPAddressValidator.parseMACAddress(trimmedMAC)
            return nil
        } catch {
            return error.shellSummary
        }
    }

    private func validatedProfile() -> (profile: TVProfile?, error: String?) {
        guard !trimmedName.isEmpty else {
            return (nil, String(localized: "Enter a name for this TV"))
        }
        guard !trimmedHost.isEmpty else {
            return (nil, String(localized: "Enter the TV's IPv4 address"))
        }
        do {
            _ = try IPAddressValidator.validateLocalIPv4(trimmedHost)
        } catch {
            return (nil, error.shellSummary)
        }
        let rawPort = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let port = Int(rawPort) else {
            return (nil, String(localized: "Enter a port between 1 and 65535"))
        }
        do {
            _ = try IPAddressValidator.validatePort(port)
        } catch {
            return (nil, error.shellSummary)
        }
        var normalizedMAC: String?
        if !trimmedMAC.isEmpty {
            do {
                let bytes = try IPAddressValidator.parseMACAddress(trimmedMAC)
                normalizedMAC = bytes
                    .map { String(format: "%02X", $0) }
                    .joined(separator: ":")
            } catch {
                return (nil, error.shellSummary)
            }
        }
        let profile = TVProfile(
            id: existingProfile?.id ?? UUID(),
            name: trimmedName,
            host: trimmedHost,
            port: port,
            useTLS: useTLS,
            macAddress: normalizedMAC,
            lastConnectedAt: existingProfile?.lastConnectedAt,
            alwaysReady: alwaysReady
        )
        return (profile, nil)
    }

    // MARK: - Actions

    private func setTLS(_ newValue: Bool) {
        let oldDefault = useTLS ? TVProfile.defaultTLSPort : TVProfile.defaultPlaintextPort
        let newDefault = newValue ? TVProfile.defaultTLSPort : TVProfile.defaultPlaintextPort
        let current = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        useTLS = newValue
        if current.isEmpty || current == String(oldDefault) {
            portText = String(newDefault)
        }
    }

    private var tlsBinding: Binding<Bool> {
        Binding(
            get: { useTLS },
            set: { newValue in
                guard newValue != useTLS else { return }
                setTLS(newValue)
            }
        )
    }

    private func save(connectAfterSave: Bool) {
        guard !isSaving else { return }
        didAttemptSave = true
        let result = validatedProfile()
        guard let profile = result.profile else {
            errorHapticTrigger += 1
            formError = result.error ?? String(localized: "Check the highlighted fields")
            return
        }
        isSaving = true
        formError = nil
        Task { @MainActor in
            let saved = await store.saveProfile(profile)
            isSaving = false
            if saved {
                successHapticTrigger += 1
                dismiss()
                onSaved(profile, connectAfterSave)
            } else {
                errorHapticTrigger += 1
                formError = store.lastError?.shellSummary
                    ?? String(localized: "Could not save this TV")
            }
        }
    }

    private func resetCertificatePin() {
        guard let existingProfile, !isResettingPin else { return }
        isResettingPin = true
        resetPinMessage = nil
        Task { @MainActor in
            let didReset = await store.resetCertificatePin(for: existingProfile)
            isResettingPin = false
            resetPinSucceeded = didReset
            if didReset {
                resetPinMessage = String(localized: "Certificate pin reset")
                successHapticTrigger += 1
            } else {
                resetPinMessage = store.lastError?.shellSummary
                    ?? String(localized: "Could not reset the certificate pin")
                errorHapticTrigger += 1
            }
        }
    }

    // MARK: - Cards

    private func errorBanner(_ message: String, theme: RemoteiOSTheme) -> some View {
        HStack(alignment: .top, spacing: RemoteiOSSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(RemoteiOSTypography.subheadline)
                .foregroundStyle(theme.colors.error)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text("Unable to save TV")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                Text(verbatim: message)
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("tvManager.editor.error")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
    }

    private func detailsCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            Text("TV Details")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityAddTraits(.isHeader)
            TVManagerInputField(
                label: "Name",
                prompt: "Living Room TV",
                identifier: "tvManager.editor.name",
                text: $name,
                errorMessage: nameError,
                hint: nil,
                theme: theme,
                keyboardType: .default,
                capitalization: .words,
                autocorrectionDisabled: true
            )
            TVManagerInputField(
                label: "IPv4 Address",
                prompt: "192.168.1.42",
                identifier: "tvManager.editor.host",
                text: $host,
                errorMessage: hostError,
                hint: "Private or link-local IPv4 address only",
                theme: theme,
                keyboardType: .numbersAndPunctuation
            )
            TVManagerInputField(
                label: "Port",
                prompt: "3001",
                identifier: "tvManager.editor.port",
                text: $portText,
                errorMessage: portError,
                hint: "1–65535",
                theme: theme,
                keyboardType: .numberPad
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
    }

    private func tlsCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            Toggle(isOn: tlsBinding) {
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    Text("Use TLS")
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                    Text(verbatim: useTLS ? "wss://" : "ws://")
                        .font(RemoteiOSTypography.numericBody)
                        .foregroundStyle(theme.colors.secondaryText)
                }
            }
            .tint(theme.accentColor)
            .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
            .accessibilityLabel(Text("Use TLS"))
            .accessibilityValue(Text(verbatim: useTLS ? "wss://" : "ws://"))
            .accessibilityHint(Text("Uses port 3001 for wss:// and port 3000 for ws:// by default"))
            .accessibilityIdentifier("tvManager.editor.tls")

            Text("Encrypted connections use wss:// on port 3001 by default. Plaintext uses ws:// on port 3000.")
                .font(RemoteiOSTypography.footnote)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
    }

    private func macCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            Text("Wake-on-LAN")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityAddTraits(.isHeader)
            TVManagerInputField(
                label: "MAC Address",
                prompt: "AA:BB:CC:DD:EE:FF",
                identifier: "tvManager.editor.mac",
                text: $macAddress,
                errorMessage: macError,
                hint: "Optional, required for Wake-on-LAN",
                theme: theme,
                keyboardType: .numbersAndPunctuation
            )
            Toggle(isOn: $alwaysReady) {
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    Text("Always Ready")
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                    Text("Keep standby/deep-sleep network access enabled on the TV")
                        .font(RemoteiOSTypography.footnote)
                        .foregroundStyle(theme.colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(theme.accentColor)
            .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
            .accessibilityIdentifier("tvManager.editor.alwaysReady")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
    }

    private func resetPinCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            Text("Certificate Pin")
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityAddTraits(.isHeader)
            Text("Resetting forgets the trusted certificate fingerprint for this TV. The next connection will trust the TV's certificate again.")
                .font(RemoteiOSTypography.footnote)
                .foregroundStyle(theme.colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showResetPinAlert = true
            } label: {
                TVManagerActionLabel(
                    title: String(localized: "Reset Certificate Pin"),
                    systemImage: "lock.rotation",
                    theme: theme,
                    isLoading: isResettingPin
                )
            }
            .buttonStyle(.plain)
            .remoteHitTarget()
            .remoteGlass(.glassTintedDestructive)
            .disabled(isResettingPin)
            .accessibilityHint(Text("Clears the saved certificate fingerprint for this TV"))
            .accessibilityIdentifier("tvManager.editor.resetPin")
            if let resetPinMessage {
                Text(verbatim: resetPinMessage)
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(resetPinSucceeded ? theme.colors.success : theme.colors.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("tvManager.editor.resetPinResult")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSLayout.cardPadding)
    }

    private func saveAndConnectSection(theme: RemoteiOSTheme) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            Button {
                save(connectAfterSave: true)
            } label: {
                TVManagerActionLabel(
                    title: String(localized: "Save & Connect"),
                    systemImage: "wifi",
                    theme: theme,
                    isLoading: isSaving
                )
            }
            .buttonStyle(.plain)
            .remoteHitTarget()
            .remoteGlass(.glassPrimary)
            .disabled(isSaving)
            .accessibilityHint(Text("Saves this TV and starts pairing"))
            .accessibilityIdentifier("tvManager.editor.saveAndConnect")
        }
    }
}
