// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Testing
@testable import WebOSClient

@Suite("SSAPCodec & RegistrationPayload")
struct SSAPCodecTests {
    @Test func roundTripsEnvelope() throws {
        let original = SSAPEnvelope(
            id: "msg_42",
            type: .request,
            uri: SSAPURI.setVolume,
            payload: ["volume": .int(25), "muted": .bool(false)]
        )
        let json = try SSAPCodec.encode(original)
        let decoded = try SSAPCodec.decode(json)
        #expect(decoded == original)
    }

    @Test func registrationIncludesPromptManifestAndOptionalClientKey() {
        let withoutKey = RegistrationPayload.makeRegisterEnvelope(id: "reg_1", clientKey: nil)
        #expect(withoutKey.type == .register)
        #expect(withoutKey.payload?["pairingType"]?.stringValue == "PROMPT")
        #expect(withoutKey.payload?["client-key"] == nil)
        let permissions = withoutKey.payload?["manifest"]?.objectValue?["permissions"]?.arrayValue ?? []
        #expect(!permissions.isEmpty)
        #expect(permissions.contains(.string("READ_SETTINGS")))
        #expect(permissions.contains(.string("WRITE_SETTINGS")))
        #expect(SSAPURI.setSystemSettings == "ssap://settings/setSystemSettings")
        #expect(SSAPURI.setSystemSettingsFallback == "ssap://com.webos.service.settings/setSystemSettings")

        let withKey = RegistrationPayload.makeRegisterEnvelope(id: "reg_2", clientKey: "secret-key")
        #expect(withKey.payload?["client-key"]?.stringValue == "secret-key")
    }

    @Test func parsesLeadingNumericErrorCode() {
        let envelope = SSAPEnvelope(id: "1", type: .error, error: "403 Error: pairing rejected")
        #expect(envelope.parsedErrorCode == 403)

        let noCode = SSAPEnvelope(id: "2", type: .error, error: "Unknown error")
        #expect(noCode.parsedErrorCode == nil)
    }

    @Test func rejectsMalformedJSON() {
        #expect(throws: WebOSError.self) {
            _ = try SSAPCodec.decode("{not-json")
        }
    }
}
