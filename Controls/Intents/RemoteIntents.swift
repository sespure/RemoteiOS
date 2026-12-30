// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import AppIntents
import Foundation

/// Authenticated commands are handed to the app so its device-only Keychain credentials stay private.
enum AuthenticatedRemoteAction: String, AppEnum, CaseIterable, Sendable {
    case up
    case down
    case left
    case right
    case ok
    case back
    case home
    case menu
    case info
    case volumeUp
    case volumeDown
    case channelUp
    case channelDown
    case play
    case pause
    case stop
    case screenOff
    case screenOn

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "TV command")
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .up: "Up",
        .down: "Down",
        .left: "Left",
        .right: "Right",
        .ok: "OK",
        .back: "Back",
        .home: "Home",
        .menu: "Menu",
        .info: "Info",
        .volumeUp: "Volume Up",
        .volumeDown: "Volume Down",
        .channelUp: "Channel Up",
        .channelDown: "Channel Down",
        .play: "Play",
        .pause: "Pause",
        .stop: "Stop",
        .screenOff: "Screen Off",
        .screenOn: "Screen On",
    ]
}

struct OpenRemoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Remote"
    static let description = IntentDescription("Open the RemoteiOS remote controls.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    func perform() async throws -> some IntentResult {
        guard let url = AppHandoffRoute.openRemote.url else { throw AppHandoffRouteError.urlUnavailable }
        return .result(opensIntent: OpenURLIntent(url))
    }
}

struct OpenTouchpadIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Touchpad"
    static let description = IntentDescription("Open the RemoteiOS touchpad.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    func perform() async throws -> some IntentResult {
        guard let url = AppHandoffRoute.openTouchpad.url else { throw AppHandoffRouteError.urlUnavailable }
        return .result(opensIntent: OpenURLIntent(url))
    }
}

/// The app receives the command route and performs SSAP work only after it has loaded its own Keychain key.
struct AuthenticatedSSAPIntent: AppIntent {
    static let title: LocalizedStringResource = "Send TV Command"
    static let description = IntentDescription("Send an authenticated command through RemoteiOS.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "Command")
    var action: AuthenticatedRemoteAction

    init() {}

    init(action: AuthenticatedRemoteAction) {
        self.action = action
    }

    func perform() async throws -> some IntentResult {
        guard let url = AppHandoffRoute.command(action).url else { throw AppHandoffRouteError.urlUnavailable }
        return .result(opensIntent: OpenURLIntent(url))
    }
}
