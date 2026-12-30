// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import AppIntents
import Foundation
import Testing
import WebOSClient
@testable import RemoteiOS

@Suite("Control intents and handoff routing")
struct ControlsIntentsTests {
    @Test func intentsUsePersonalTeamExecutionModes() {
        #expect(OpenRemoteIntent.supportedModes == .foreground(.immediate))
        #expect(OpenTouchpadIntent.supportedModes == .foreground(.immediate))
        #expect(AuthenticatedSSAPIntent.supportedModes == .foreground(.immediate))
        #expect(WakeTVIntent.supportedModes == .background)
    }

    @Test func openRoutesRoundTrip() {
        #expect(AppHandoffRoute.openRemote.url?.absoluteString == "remoteios://open/remote")
        #expect(AppHandoffRoute.openTouchpad.url?.absoluteString == "remoteios://open/touchpad")
        #expect(AppHandoffRoute.parse(url("remoteios://open/remote")) == .openRemote)
        #expect(AppHandoffRoute.parse(url("remoteios://open/touchpad")) == .openTouchpad)
    }

    @Test func authenticatedCommandRouteIsAllowListed() {
        let route = AppHandoffRoute.command(.screenOff)
        #expect(route.url?.absoluteString == "remoteios://command/run?action=screenOff")
        #expect(AppHandoffRoute.parse(url("remoteios://command/run?action=screenOff")) == route)

        #expect(AppHandoffRoute.parse(url("remoteios://command/run?action=unknown")) == nil)
        #expect(AppHandoffRoute.parse(url("remoteios://command/run?action=home&action=back")) == nil)
        #expect(AppHandoffRoute.parse(url("remoteios://open/remote?extra=1")) == nil)
        #expect(AppHandoffRoute.parse(url("https://open/remote")) == nil)
        #expect(AppHandoffRoute.parse(url("remoteios://open/remote#fragment")) == nil)
    }

    @Test func wakePayloadValidatesUnicastIPAndMAC() throws {
        let payload = try WakeTVPayload(staticIP: "192.168.1.42", macAddress: "aa-bb-cc-dd-ee-ff")
        #expect(payload.staticIP == "192.168.1.42")
        #expect(payload.macAddress == "AA:BB:CC:DD:EE:FF")
        #expect(WakeTVIntent(staticIP: "192.168.1.42", macAddress: "AA:BB:CC:DD:EE:FF").hasValidPayload)

        #expect(throws: WebOSError.nonPrivateAddress("8.8.8.8")) {
            try WakeTVPayload(staticIP: "8.8.8.8", macAddress: "AA:BB:CC:DD:EE:FF")
        }
        #expect(throws: WebOSError.nonPrivateAddress("192.168.1.255")) {
            try WakeTVPayload(staticIP: "192.168.1.255", macAddress: "AA:BB:CC:DD:EE:FF")
        }
        #expect(throws: WebOSError.invalidMACAddress("not-a-mac")) {
            try WakeTVPayload(staticIP: "192.168.1.42", macAddress: "not-a-mac")
        }
        #expect(!WakeTVIntent(staticIP: "192.168.1.42", macAddress: "invalid").hasValidPayload)
    }

    @Test func everyAuthenticatedActionMapsToItsRemoteCommand() {
        #expect(AuthenticatedRemoteAction.up.remoteCommand == .up)
        #expect(AuthenticatedRemoteAction.down.remoteCommand == .down)
        #expect(AuthenticatedRemoteAction.left.remoteCommand == .left)
        #expect(AuthenticatedRemoteAction.right.remoteCommand == .right)
        #expect(AuthenticatedRemoteAction.ok.remoteCommand == .ok)
        #expect(AuthenticatedRemoteAction.back.remoteCommand == .back)
        #expect(AuthenticatedRemoteAction.home.remoteCommand == .home)
        #expect(AuthenticatedRemoteAction.menu.remoteCommand == .menu)
        #expect(AuthenticatedRemoteAction.info.remoteCommand == .info)
        #expect(AuthenticatedRemoteAction.volumeUp.remoteCommand == .volumeUp)
        #expect(AuthenticatedRemoteAction.volumeDown.remoteCommand == .volumeDown)
        #expect(AuthenticatedRemoteAction.channelUp.remoteCommand == .channelUp)
        #expect(AuthenticatedRemoteAction.channelDown.remoteCommand == .channelDown)
        #expect(AuthenticatedRemoteAction.play.remoteCommand == .play)
        #expect(AuthenticatedRemoteAction.pause.remoteCommand == .pause)
        #expect(AuthenticatedRemoteAction.stop.remoteCommand == .stop)
        #expect(AuthenticatedRemoteAction.screenOff.remoteCommand == .screenOff)
        #expect(AuthenticatedRemoteAction.screenOn.remoteCommand == .screenOn)
    }

    private func url(_ value: String) -> URL {
        URL(string: value)!
    }
}
