// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Physical-remote-equivalent commands supported across LG webOS (< 26).
public enum RemoteCommand: Sendable, Equatable, Hashable {
    // Navigation / Pointer buttons
    case up
    case down
    case left
    case right
    case ok
    case back
    case home
    case menu
    case info
    case exit
    case list
    case guide
    case captions
    case colorRed
    case colorGreen
    case colorYellow
    case colorBlue
    case digit(Int)

    // Audio
    case volumeUp
    case volumeDown
    case setVolume(Int)
    case setMute(Bool)

    // Channels
    case channelUp
    case channelDown

    // Media playback
    case play
    case pause
    case stop
    case rewind
    case fastForward

    // Apps & inputs
    case listLaunchPoints
    case launchApp(id: String)
    case listExternalInputs
    case switchInput(id: String)

    // Power & display
    case powerOff
    case screenOff
    case screenOn
    /// Sets picture brightness (0...100). Best-effort; support depends on TV model and firmware.
    case setBrightness(Int)

    // Notifications
    case showToast(message: String)

    /// Pointer-socket button name when the command uses LG's `type:button` input socket.
    public var pointerButtonName: String? {
        switch self {
        case .up: return "UP"
        case .down: return "DOWN"
        case .left: return "LEFT"
        case .right: return "RIGHT"
        case .ok: return "ENTER"
        case .back: return "BACK"
        case .home: return "HOME"
        case .menu: return "MENU"
        case .info: return "INFO"
        case .exit: return "EXIT"
        case .list: return "LIST"
        case .guide: return "GUIDE"
        case .captions: return "CC"
        case .colorRed: return "RED"
        case .colorGreen: return "GREEN"
        case .colorYellow: return "YELLOW"
        case .colorBlue: return "BLUE"
        case .digit(let n) where (0...9).contains(n): return String(n)
        default: return nil
        }
    }
}
