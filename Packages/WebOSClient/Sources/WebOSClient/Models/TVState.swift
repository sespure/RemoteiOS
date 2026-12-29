// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Installed or launchable TV application metadata reported by webOS.
public struct AppInfo: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let iconURL: String?

    public init(id: String, title: String, iconURL: String? = nil) {
        self.id = id
        self.title = title
        self.iconURL = iconURL
    }
}

/// External HDMI / AV input reported by webOS.
public struct InputInfo: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String
    public let appID: String?
    public let isConnected: Bool

    public init(id: String, label: String, appID: String? = nil, isConnected: Bool = false) {
        self.id = id
        self.label = label
        self.appID = appID
        self.isConnected = isConnected
    }
}

/// TV power / panel state reported by `com.webos.service.tvpower/power/getPowerState`.
public enum PowerState: String, Codable, Sendable, Equatable, Hashable {
    case active = "Active"
    case screenOff = "Screen Off"
    case screenSaver = "Screen Saver"
    case activeStandby = "Active Standby"
    case suspend = "Suspend"
    case unknown

    public init(rawValueOrUnknown raw: String?) {
        guard let raw, let parsed = PowerState(rawValue: raw) else {
            self = .unknown
            return
        }
        self = parsed
    }
}

/// TV audio volume and mute state reported by `audio/getVolume`.
public struct VolumeState: Codable, Sendable, Equatable, Hashable {
    public let level: Int
    public let isMuted: Bool

    public init(level: Int, isMuted: Bool) {
        self.level = max(0, min(100, level))
        self.isMuted = isMuted
    }
}

/// Connection lifecycle state exposed to UI and tests.
public enum ConnectionState: Sendable, Equatable {
    case disconnected
    case connecting
    case pairingPromptWaiting
    case connected
    case reconnecting(attempt: Int, nextDelaySeconds: Double)
    case failed(WebOSError)
}

/// Snapshot of live TV state published by `WebOSClient`.
public struct TVState: Sendable, Equatable {
    public var volume: VolumeState?
    public var foregroundAppID: String?
    public var powerState: PowerState
    public var currentChannelNumber: String?
    public var currentChannelName: String?
    public var pictureMode: PictureMode?
    public var apps: [AppInfo]
    public var inputs: [InputInfo]

    public init(
        volume: VolumeState? = nil,
        foregroundAppID: String? = nil,
        powerState: PowerState = .unknown,
        currentChannelNumber: String? = nil,
        currentChannelName: String? = nil,
        pictureMode: PictureMode? = nil,
        apps: [AppInfo] = [],
        inputs: [InputInfo] = []
    ) {
        self.volume = volume
        self.foregroundAppID = foregroundAppID
        self.powerState = powerState
        self.currentChannelNumber = currentChannelNumber
        self.currentChannelName = currentChannelName
        self.pictureMode = pictureMode
        self.apps = apps
        self.inputs = inputs
    }
}
