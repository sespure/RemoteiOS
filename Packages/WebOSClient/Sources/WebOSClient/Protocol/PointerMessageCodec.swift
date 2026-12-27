// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Typed messages sent over the LG webOS secondary plain-text pointer input socket.
public enum PointerMessage: Sendable, Equatable, Hashable {
    /// Relative pointer movement. `down` is `true` while the primary button stays pressed.
    case move(dx: Int, dy: Int, down: Bool)
    /// Primary click (tap).
    case click
    /// Relative scroll wheel movement.
    case scroll(dx: Int, dy: Int)
    /// Hardware-style remote button identified by its webOS button name, such as `ENTER` or `BACK`.
    case button(name: String)
}

/// Encoder/decoder for LG webOS pointer-socket plain-text frames (`key:value\n...\n\n`).
public enum PointerMessageCodec {
    private static let maxButtonNameLength = 64

    private static let moveKeys: Set<String> = ["type", "dx", "dy", "down"]
    private static let clickKeys: Set<String> = ["type"]
    private static let scrollKeys: Set<String> = ["type", "dx", "dy"]
    private static let buttonKeys: Set<String> = ["type", "name"]

    /// Encodes a pointer message into a strict LF-only frame terminated by a blank line (`\n\n`).
    ///
    /// - Parameter message: The pointer message to encode.
    /// - Returns: The encoded wire frame with canonical key order.
    /// - Throws: ``WebOSError/malformedMessage(_:)`` when a `.button` name is not a valid
    ///   upper-case ASCII identifier of 1...64 characters (`A-Z`, `0-9`, `_`).
    public static func encode(_ message: PointerMessage) throws -> String {
        switch message {
        case let .move(dx, dy, down):
            let downValue = down ? 1 : 0
            return "type:move\ndx:\(dx)\ndy:\(dy)\ndown:\(downValue)\n\n"
        case .click:
            return "type:click\n\n"
        case let .scroll(dx, dy):
            return "type:scroll\ndx:\(dx)\ndy:\(dy)\n\n"
        case let .button(name):
            guard isValidButtonName(name) else {
                throw WebOSError.malformedMessage("Invalid pointer button name")
            }
            return "type:button\nname:\(name)\n\n"
        }
    }

    /// Decodes a strict LF-only pointer frame into a typed message.
    ///
    /// - Parameter text: The complete frame, including the terminating blank line (`\n\n`).
    /// - Returns: The decoded pointer message.
    /// - Throws: ``WebOSError/malformedMessage(_:)`` when the frame is empty, uses CRLF or stray
    ///   carriage returns, lacks the blank-line terminator, contains unknown/duplicate/unexpected
    ///   keys, has missing or invalid values, or carries an invalid button name.
    public static func decode(_ text: String) throws -> PointerMessage {
        guard !text.isEmpty else {
            throw WebOSError.malformedMessage("Empty pointer frame")
        }
        guard !text.contains("\r") else {
            throw WebOSError.malformedMessage("Pointer frame must use LF line endings")
        }
        guard text.hasSuffix("\n\n") else {
            throw WebOSError.malformedMessage("Pointer frame is not terminated by a blank line")
        }

        let body = text.dropLast(2)
        guard !body.isEmpty else {
            throw WebOSError.malformedMessage("Pointer frame is missing a type field")
        }

        var fields: [String: String] = [:]
        for line in body.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let separator = line.firstIndex(of: ":") else {
                throw WebOSError.malformedMessage("Pointer frame line is missing a colon")
            }
            let key = line[..<separator]
            let value = line[line.index(after: separator)...]
            guard !key.isEmpty else {
                throw WebOSError.malformedMessage("Pointer frame contains an empty key")
            }
            guard !value.isEmpty else {
                throw WebOSError.malformedMessage("Pointer frame contains an empty value")
            }
            guard !value.contains(":") else {
                throw WebOSError.malformedMessage("Pointer frame line contains an unexpected colon")
            }
            let keyString = String(key)
            guard fields[keyString] == nil else {
                throw WebOSError.malformedMessage("Pointer frame contains a duplicate key")
            }
            fields[keyString] = String(value)
        }

        guard let type = fields["type"] else {
            throw WebOSError.malformedMessage("Pointer frame is missing a type field")
        }

        switch type {
        case "move":
            try validateKeys(in: fields, allowed: moveKeys)
            let dx = try integerValue(for: "dx", in: fields)
            let dy = try integerValue(for: "dy", in: fields)
            guard let downRaw = fields["down"] else {
                throw WebOSError.malformedMessage("Pointer frame is missing a required field")
            }
            guard downRaw == "0" || downRaw == "1" else {
                throw WebOSError.malformedMessage("Pointer frame down value must be 0 or 1")
            }
            return .move(dx: dx, dy: dy, down: downRaw == "1")
        case "click":
            try validateKeys(in: fields, allowed: clickKeys)
            return .click
        case "scroll":
            try validateKeys(in: fields, allowed: scrollKeys)
            let dx = try integerValue(for: "dx", in: fields)
            let dy = try integerValue(for: "dy", in: fields)
            return .scroll(dx: dx, dy: dy)
        case "button":
            try validateKeys(in: fields, allowed: buttonKeys)
            guard let name = fields["name"] else {
                throw WebOSError.malformedMessage("Pointer frame is missing a required field")
            }
            guard isValidButtonName(name) else {
                throw WebOSError.malformedMessage("Invalid pointer button name")
            }
            return .button(name: name)
        default:
            throw WebOSError.malformedMessage("Unsupported pointer message type")
        }
    }

    private static func validateKeys(in fields: [String: String], allowed: Set<String>) throws {
        guard fields.keys.allSatisfy(allowed.contains) else {
            throw WebOSError.malformedMessage("Pointer frame contains an unexpected key")
        }
    }

    private static func integerValue(for key: String, in fields: [String: String]) throws -> Int {
        guard let raw = fields[key] else {
            throw WebOSError.malformedMessage("Pointer frame is missing a required field")
        }
        guard let value = Int(raw) else {
            throw WebOSError.malformedMessage("Pointer frame field must be an integer")
        }
        return value
    }

    /// Validates webOS button names: 1...64 ASCII upper-case letters, digits, or underscores only.
    private static func isValidButtonName(_ name: String) -> Bool {
        let scalars = name.unicodeScalars
        guard (1...maxButtonNameLength).contains(scalars.count) else {
            return false
        }
        return scalars.allSatisfy { scalar in
            switch scalar.value {
            case 0x41...0x5A, 0x30...0x39, 0x5F:
                return true
            default:
                return false
            }
        }
    }
}
