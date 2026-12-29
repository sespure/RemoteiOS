// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Builds the SSAP `register` handshake envelope for LG webOS (< 26) pairing.
public enum RegistrationPayload {
    public static let defaultPermissions: [String] = [
        "LAUNCH",
        "LAUNCH_WEBAPP",
        "APP_TO_APP",
        "CLOSE",
        "CONTROL_AUDIO",
        "CONTROL_DISPLAY",
        "CONTROL_INPUT_JOYSTICK",
        "CONTROL_INPUT_MEDIA_RECORDING",
        "CONTROL_INPUT_MEDIA_PLAYBACK",
        "CONTROL_INPUT_TV",
        "CONTROL_POWER",
        "CONTROL_MOUSE_AND_KEYBOARD",
        "CONTROL_TV_CHANNEL",
        "CONTROL_TV_SCREEN",
        "CONTROL_TV_STANBY",
        "READ_APP_STATUS",
        "READ_CURRENT_CHANNEL",
        "READ_INPUT_DEVICE_LIST",
        "READ_NETWORK_STATE",
        "READ_RUNNING_APPS",
        "READ_INSTALLED_APPS",
        "READ_TV_CHANNEL_LIST",
        "READ_POWER_STATE",
        "READ_SETTINGS",
        "WRITE_SETTINGS",
        "WRITE_NOTIFICATION_TOAST",
        "UPDATE_NOTIFICATION_TOAST",
        "CONTROL_USER_INFO"
    ]

    public static func makeRegisterEnvelope(
        id: String,
        clientKey: String?,
        appVersion: String = "0.1.0"
    ) -> SSAPEnvelope {
        var payload: [String: JSONValue] = [
            "forcePairing": .bool(false),
            "pairingType": .string("PROMPT"),
            "manifest": .object([
                "manifestVersion": .int(1),
                "appVersion": .string(appVersion),
                "permissions": .array(defaultPermissions.map { .string($0) }),
                "signatures": .array([])
            ])
        ]
        if let clientKey, !clientKey.isEmpty {
            payload["client-key"] = .string(clientKey)
        }
        return SSAPEnvelope(id: id, type: .register, payload: payload)
    }
}
