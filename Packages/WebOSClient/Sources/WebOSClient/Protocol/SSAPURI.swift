// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Centralized SSAP URI constants for LG webOS (< 26).
public enum SSAPURI {
    // Audio
    public static let getVolume = "ssap://audio/getVolume"
    public static let volumeUp = "ssap://audio/volumeUp"
    public static let volumeDown = "ssap://audio/volumeDown"
    public static let setVolume = "ssap://audio/setVolume"
    public static let setMute = "ssap://audio/setMute"

    // Channels
    public static let channelUp = "ssap://tv/channelUp"
    public static let channelDown = "ssap://tv/channelDown"
    public static let getCurrentChannel = "ssap://tv/getCurrentChannel"

    // Media controls
    public static let mediaPlay = "ssap://media.controls/play"
    public static let mediaPause = "ssap://media.controls/pause"
    public static let mediaStop = "ssap://media.controls/stop"
    public static let mediaRewind = "ssap://media.controls/rewind"
    public static let mediaFastForward = "ssap://media.controls/fastForward"

    // Apps & external inputs
    public static let listLaunchPoints = "ssap://com.webos.applicationManager/listLaunchPoints"
    public static let launchApp = "ssap://com.webos.applicationManager/launch"
    public static let getForegroundAppInfo = "ssap://com.webos.applicationManager/getForegroundAppInfo"
    public static let getExternalInputList = "ssap://tv/getExternalInputList"
    public static let switchInput = "ssap://tv/switchInput"

    // Power & display
    public static let turnOff = "ssap://system/turnOff"
    public static let getPowerState = "ssap://com.webos.service.tvpower/power/getPowerState"
    public static let turnOffScreen = "ssap://com.webos.service.tvpower/power/turnOffScreen"
    public static let turnOnScreen = "ssap://com.webos.service.tvpower/power/turnOnScreen"
    /// Sets picture settings (such as brightness) best-effort on webOS < 26; availability depends on model/firmware.
    public static let setSystemSettings = "ssap://settings/setSystemSettings"
    /// Alternate settings service URI tried when `setSystemSettings` returns 404 on select firmware.
    public static let setSystemSettingsFallback = "ssap://com.webos.service.settings/setSystemSettings"

    // Notifications & pointer input
    public static let createToast = "ssap://system.notifications/createToast"
    public static let getPointerInputSocket = "ssap://com.webos.service.networkinput/getPointerInputSocket"

    /// Default state URIs subscribed after pairing and re-subscribed after every reconnect.
    public static let defaultSubscriptions: [String] = [
        getVolume,
        getForegroundAppInfo,
        getPowerState,
        getCurrentChannel
    ]
}
