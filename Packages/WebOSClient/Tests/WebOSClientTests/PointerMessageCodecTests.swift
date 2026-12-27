// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Testing
@testable import WebOSClient

@Suite("PointerMessageCodec")
struct PointerMessageCodecTests {
    // MARK: - Encoding

    @Test func encodesMoveWithDownTrue() throws {
        #expect(
            try PointerMessageCodec.encode(.move(dx: 12, dy: -7, down: true))
                == "type:move\ndx:12\ndy:-7\ndown:1\n\n"
        )
    }

    @Test func encodesMoveWithDownFalse() throws {
        #expect(
            try PointerMessageCodec.encode(.move(dx: 0, dy: 0, down: false))
                == "type:move\ndx:0\ndy:0\ndown:0\n\n"
        )
    }

    @Test func encodesMoveWithNegativeAndZeroDeltas() throws {
        #expect(
            try PointerMessageCodec.encode(.move(dx: -25, dy: 0, down: false))
                == "type:move\ndx:-25\ndy:0\ndown:0\n\n"
        )
        #expect(
            try PointerMessageCodec.encode(.move(dx: 0, dy: -1, down: true))
                == "type:move\ndx:0\ndy:-1\ndown:1\n\n"
        )
    }

    @Test func encodesClick() throws {
        #expect(try PointerMessageCodec.encode(.click) == "type:click\n\n")
    }

    @Test func encodesScroll() throws {
        #expect(
            try PointerMessageCodec.encode(.scroll(dx: -3, dy: 40))
                == "type:scroll\ndx:-3\ndy:40\n\n"
        )
        #expect(
            try PointerMessageCodec.encode(.scroll(dx: 0, dy: 0))
                == "type:scroll\ndx:0\ndy:0\n\n"
        )
    }

    @Test func encodesButton() throws {
        #expect(
            try PointerMessageCodec.encode(.button(name: "ENTER"))
                == "type:button\nname:ENTER\n\n"
        )
        #expect(
            try PointerMessageCodec.encode(.button(name: "HDMI_1"))
                == "type:button\nname:HDMI_1\n\n"
        )
    }

    @Test func encodesCanonicalKeyOrder() throws {
        let move = try PointerMessageCodec.encode(.move(dx: 1, dy: 2, down: true))
        #expect(keys(in: move) == ["type", "dx", "dy", "down"])

        let scroll = try PointerMessageCodec.encode(.scroll(dx: 1, dy: 2))
        #expect(keys(in: scroll) == ["type", "dx", "dy"])

        let button = try PointerMessageCodec.encode(.button(name: "BACK"))
        #expect(keys(in: button) == ["type", "name"])

        let click = try PointerMessageCodec.encode(.click)
        #expect(keys(in: click) == ["type"])
    }

    @Test func acceptsButtonNamesAtRulesBoundaries() throws {
        let validNames = [
            "A",
            "0",
            "_",
            "CC",
            "HDMI_1",
            "0123456789",
            String(repeating: "A", count: 64)
        ]
        for name in validNames {
            let encoded = try PointerMessageCodec.encode(.button(name: name))
            #expect(try PointerMessageCodec.decode(encoded) == .button(name: name))
        }
    }

    // MARK: - Round Trip

    @Test(arguments: [
        PointerMessage.move(dx: 12, dy: -7, down: true),
        .move(dx: 0, dy: 0, down: false),
        .move(dx: -1, dy: 1, down: true),
        .move(dx: Int.max, dy: Int.min, down: false),
        .click,
        .scroll(dx: -4, dy: 9),
        .scroll(dx: 0, dy: 0),
        .scroll(dx: Int.min, dy: Int.max),
        .button(name: "ENTER"),
        .button(name: "BACK"),
        .button(name: "HOME"),
        .button(name: "RED"),
        .button(name: "CC"),
        .button(name: "0"),
        .button(name: "HDMI_1"),
        .button(name: "_")
    ])
    func roundTripsEncodedMessages(message: PointerMessage) throws {
        let encoded = try PointerMessageCodec.encode(message)
        #expect(try PointerMessageCodec.decode(encoded) == message)
    }

    @Test func decodesFieldsInAnyOrder() throws {
        let frame = "down:0\ndy:-9\ndx:4\ntype:move\n\n"
        #expect(try PointerMessageCodec.decode(frame) == .move(dx: 4, dy: -9, down: false))
    }

    // MARK: - Invalid Button Names

    @Test(arguments: [
        "",
        "enter",
        "Enter",
        "BACKspace",
        " ENTER",
        "ENTER ",
        "EN TER",
        "ENTER\t",
        "ENTER\n",
        "ENTER\r",
        "ENTER\r\nHOME",
        "ENTER\nname:HOME",
        "ENTER:1",
        "ENTER\u{0}",
        "ENTÉR",
        "ENTER\u{FFFD}",
        "ENTER-1",
        "ENTER.HOME",
        "ENTER!",
        String(repeating: "A", count: 65),
        String(repeating: "A", count: 64) + "B"
    ])
    func rejectsInvalidButtonNamesOnEncode(name: String) {
        #expect(throws: WebOSError.self) {
            _ = try PointerMessageCodec.encode(.button(name: name))
        }
    }

    // MARK: - Malformed Frames

    @Test(arguments: [
        // Empty and framing violations
        "",
        "\n\n",
        "type:click",
        "type:click\n",
        "type:click\n\n\n",
        "type:click\n\nextra",
        "type:click\r\n\r\n",
        "type:move\r\ndx:1\r\ndy:2\r\ndown:1\r\n\r\n",
        "\ntype:click\n\n",
        // Non-UTF-8 bytes decoded with replacement characters
        "type:\u{FFFD}\n\n",
        "type:button\nname:ENT\u{FFFD}ER\n\n",
        // Type validation
        "type:\n\n",
        "type:unknown\n\n",
        "type:MOVE\n\n",
        "Type:move\ndx:1\ndy:2\ndown:1\n\n",
        "move\n\n",
        // Line and key structure
        ":click\n\n",
        "type:click\n:value\n\n",
        "type:click\n:\n\n",
        "type:click\nfoo\n\n",
        "type:click\nfoo:bar\n\n",
        "type:click\ndx:1\n\n",
        "type:click\nname:BACK\n\n",
        "type:click\ntype:click\n\n",
        // Missing required fields
        "type:move\ndy:2\ndown:1\n\n",
        "type:move\ndx:1\ndown:1\n\n",
        "type:move\ndx:1\ndy:2\n\n",
        "type:scroll\ndx:1\n\n",
        "type:scroll\ndy:2\n\n",
        "type:button\n\n",
        // Duplicate keys
        "type:move\ndx:1\ndx:2\ndy:2\ndown:1\n\n",
        "type:move\ndx:1\ndy:2\ndown:1\ndown:0\n\n",
        "type:button\nname:BACK\nname:HOME\n\n",
        // Invalid move and scroll values
        "type:move\ndx:abc\ndy:2\ndown:1\n\n",
        "type:move\ndx:1\ndy:1.5\ndown:1\n\n",
        "type:move\ndx:1\ndy:2\ndown:2\n\n",
        "type:move\ndx:1\ndy:2\ndown:-1\n\n",
        "type:move\ndx:1\ndy:2\ndown:true\n\n",
        "type:move\ndx:1\ndy:2\ndown:01\n\n",
        "type:move\ndx:1\ndy:2\ndown:\n\n",
        "type:move\ndx:\ndy:2\ndown:1\n\n",
        "type:move\ndx:1:2\ndy:2\ndown:1\n\n",
        "type:move\ndx: 1\ndy:2\ndown:1\n\n",
        "type:move\ndx:99999999999999999999999999\ndy:2\ndown:1\n\n",
        "type:scroll\ndx:one\ndy:2\n\n",
        "type:scroll\ndx:1\ndy:two\n\n",
        // Invalid button names
        "type:button\nname:\n\n",
        "type:button\nname:enter\n\n",
        "type:button\nname:ENTER:1\n\n",
        "type:button\nname:ENTER HOME\n\n",
        "type:button\nname:ENTER\u{0}\n\n",
        "type:button\nname:" + String(repeating: "A", count: 65) + "\n\n",
        // Unknown and unexpected keys alongside complete fields
        "type:move\ndx:1\ndy:2\ndown:1\nextra:1\n\n",
        "type:scroll\ndx:1\ndy:2\nname:BACK\n\n",
        "type:button\nname:BACK\ndx:1\n\n"
    ])
    func rejectsMalformedFrames(frame: String) {
        #expect(throws: WebOSError.self) {
            _ = try PointerMessageCodec.decode(frame)
        }
    }

    @Test func rejectsReplacementDecodedNonUTF8Bytes() {
        let bytes: [UInt8] = [
            0x74, 0x79, 0x70, 0x65, 0x3A, 0x63, 0x6C, 0x69, 0x63, 0x6B,
            0xFF, 0x0A, 0x0A
        ]
        let text = String(decoding: bytes, as: UTF8.self)
        #expect(throws: WebOSError.self) {
            _ = try PointerMessageCodec.decode(text)
        }
    }

    @Test func rejectsMalformedMessageErrorsUseExpectedCase() {
        do {
            _ = try PointerMessageCodec.encode(.button(name: "invalid"))
            Issue.record("Expected encode to throw for invalid button name")
        } catch let error as WebOSError {
            guard case .malformedMessage = error else {
                Issue.record("Expected malformedMessage, got \(error)")
                return
            }
        } catch {
            Issue.record("Expected WebOSError, got \(error)")
        }

        do {
            _ = try PointerMessageCodec.decode("type:click")
            Issue.record("Expected decode to throw for unterminated frame")
        } catch let error as WebOSError {
            guard case .malformedMessage = error else {
                Issue.record("Expected malformedMessage, got \(error)")
                return
            }
        } catch {
            Issue.record("Expected WebOSError, got \(error)")
        }
    }

    // MARK: - Helpers

    private func keys(in frame: String) -> [String] {
        frame.split(separator: "\n", omittingEmptySubsequences: true).compactMap { line in
            guard let separator = line.firstIndex(of: ":") else { return nil }
            return String(line[..<separator])
        }
    }
}
