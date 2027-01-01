// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Testing
import WebOSClient
@testable import RemoteiOS

@Suite("Shell presentation")
struct ShellPresentationTests {
    @Test func tabOrderDefaultsToRemoteFirst() {
        #expect(AppTab.allCases == [.remote, .touchpad, .apps])
        #expect(AppTab.remote.id == "remote")
        #expect(AppTab.touchpad.id == "touchpad")
        #expect(AppTab.apps.id == "apps")
    }

    @Test func sheetIdentifiersAreStable() {
        #expect(ShellSheet.tvManager.id == "tvManager")
        #expect(ShellSheet.settings.id == "settings")
    }

    @Test func connectionStateMapsToShellStatus() {
        #expect(ShellConnectionStatus(connectionState: .disconnected) == .disconnected)
        #expect(ShellConnectionStatus(connectionState: .connecting) == .connecting)
        #expect(ShellConnectionStatus(connectionState: .pairingPromptWaiting) == .pairing)
        #expect(ShellConnectionStatus(connectionState: .connected) == .connected)
        #expect(
            ShellConnectionStatus(
                connectionState: .reconnecting(attempt: 2, nextDelaySeconds: 1.5)
            ) == .reconnecting
        )
        #expect(ShellConnectionStatus(connectionState: .failed(.notConnected)) == .failed)
    }

    @Test func connectionStatusLabelsCoverEveryCase() {
        #expect(ShellConnectionStatus.disconnected.plainLabel == "Disconnected")
        #expect(ShellConnectionStatus.connecting.plainLabel == "Connecting…")
        #expect(ShellConnectionStatus.pairing.plainLabel == "Pairing…")
        #expect(ShellConnectionStatus.connected.plainLabel == "Connected")
        #expect(ShellConnectionStatus.reconnecting.plainLabel == "Reconnecting…")
        #expect(ShellConnectionStatus.failed.plainLabel == "Error")
    }

    @Test func progressIndicatorsMatchTransientStates() {
        #expect(ShellConnectionStatus.connecting.showsProgressIndicator)
        #expect(ShellConnectionStatus.pairing.showsProgressIndicator)
        #expect(ShellConnectionStatus.reconnecting.showsProgressIndicator)
        #expect(!ShellConnectionStatus.disconnected.showsProgressIndicator)
        #expect(!ShellConnectionStatus.connected.showsProgressIndicator)
        #expect(!ShellConnectionStatus.failed.showsProgressIndicator)
    }

    @Test func errorSummariesAreNonEmptyAndNeverMentionClientKey() {
        let errors: [WebOSError] = [
            .invalidAddress("not-an-ip"),
            .nonPrivateAddress("8.8.8.8"),
            .invalidPort(70_000),
            .invalidMACAddress("not-a-mac"),
            .localNetworkPermissionDenied,
            .connectionFailed(underlying: "offline"),
            .connectionFailed(underlying: ""),
            .tlsValidationFailed(reason: "host mismatch"),
            .tlsValidationFailed(reason: ""),
            .pairingRejected,
            .pairingTimedOut,
            .clientKeyExpired,
            .requestTimedOut(uri: "ssap://audio/getVolume"),
            .tvError(code: 404, message: "no such app"),
            .tvError(code: nil, message: ""),
            .authorizationRequired(code: 401, message: "401 insufficient permission"),
            .authorizationRequired(code: nil, message: ""),
            .malformedMessage("bad frame"),
            .pointerSocketUnavailable,
            .unsupportedOnModel(command: "screenOff"),
            .wakeOnLANFailed(underlying: "udp error"),
            .wakeOnLANFailed(underlying: ""),
            .keychainError(status: -25_300),
            .notConnected,
            .disconnected,
            .cancelled,
        ]

        for error in errors {
            let summary = error.shellSummary
            #expect(!summary.isEmpty, "Expected a user-facing summary for \(error)")
            #expect(!summary.localizedCaseInsensitiveContains("client-key"))
        }
    }

    @Test func authorizationRequiredSummaryIncludesRepairGuidance() {
        let summary = WebOSError.authorizationRequired(
            code: 401,
            message: "401 insufficient permissions"
        ).shellSummary

        #expect(summary.localizedCaseInsensitiveContains("denied"))
        #expect(summary.contains("401"))
        #expect(summary.localizedCaseInsensitiveContains("pair again"))
        #expect(!summary.localizedCaseInsensitiveContains("client-key"))
        #expect(!summary.localizedCaseInsensitiveContains("insufficient permissions"))
    }
}
