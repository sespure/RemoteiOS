// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Validated destinations accepted from intents and external URL handoffs.
enum AppHandoffRoute: Equatable, Sendable {
    static let urlScheme = "remoteios"

    case openRemote
    case openTouchpad
    case command(AuthenticatedRemoteAction)

    var url: URL? {
        var components = URLComponents()
        components.scheme = Self.urlScheme

        switch self {
        case .openRemote:
            components.host = "open"
            components.path = "/remote"
        case .openTouchpad:
            components.host = "open"
            components.path = "/touchpad"
        case .command(let action):
            components.host = "command"
            components.path = "/run"
            components.queryItems = [URLQueryItem(name: "action", value: action.rawValue)]
        }
        return components.url
    }

    /// Parses only the app's documented URL scheme and a single, allow-listed route.
    static func parse(_ url: URL) -> AppHandoffRoute? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == urlScheme,
              components.user == nil,
              components.password == nil,
              components.port == nil,
              components.fragment == nil,
              let host = components.host?.lowercased() else {
            return nil
        }

        switch (host, components.path) {
        case ("open", "/remote") where components.queryItems == nil:
            return .openRemote
        case ("open", "/touchpad") where components.queryItems == nil:
            return .openTouchpad
        case ("command", "/run"):
            guard let queryItems = components.queryItems, queryItems.count == 1,
                  queryItems[0].name == "action",
                  let value = queryItems[0].value,
                  let action = AuthenticatedRemoteAction(rawValue: value) else {
                return nil
            }
            return .command(action)
        default:
            return nil
        }
    }
}

enum AppHandoffRouteError: Error, LocalizedError, Sendable {
    case urlUnavailable

    var errorDescription: String? {
        "The requested RemoteiOS handoff URL could not be created."
    }
}
