// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import AppIntents
import Foundation
import WebOSClient

/// Validated input for a background, unicast Wake-on-LAN operation.
struct WakeTVPayload: Equatable, Sendable {
    let staticIP: String
    let macAddress: String

    init(staticIP: String, macAddress: String) throws {
        self.staticIP = try IPAddressValidator.validateUnicastLocalIPv4(staticIP)
        let bytes = try IPAddressValidator.parseMACAddress(macAddress)
        self.macAddress = bytes.map { String(format: "%02X", $0) }.joined(separator: ":")
    }
}

struct WakeTVIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Wake TV"
    static let description = IntentDescription("Send a unicast Wake-on-LAN packet to a configured TV.")
    static let supportedModes: IntentModes = .background
    static let timeoutSeconds = 2.5

    @Parameter(title: "Static IP Address", description: "The TV's private static IPv4 address.")
    var staticIP: String?

    @Parameter(title: "MAC Address", description: "The TV's six-byte MAC address.")
    var macAddress: String?

    init() {
        self.staticIP = nil
        self.macAddress = nil
    }

    init(staticIP: String?, macAddress: String?) {
        self.staticIP = staticIP
        self.macAddress = macAddress
    }

    var hasValidPayload: Bool {
        guard let staticIP, let macAddress else { return false }
        return (try? WakeTVPayload(staticIP: staticIP, macAddress: macAddress)) != nil
    }

    func perform() async throws -> some IntentResult {
        guard let staticIP, let macAddress else { throw WakeTVIntentError.missingConfiguration }
        let payload = try WakeTVPayload(staticIP: staticIP, macAddress: macAddress)
        let sender = UnicastWoLClient()

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try await sender.sendMagicPacket(
                    macAddress: payload.macAddress,
                    toStaticIP: payload.staticIP,
                    port: UnicastWoLClient.defaultPort,
                    retries: UnicastWoLClient.defaultRetries,
                    retryIntervalSeconds: UnicastWoLClient.defaultRetryIntervalSeconds
                )
            }
            group.addTask {
                try await Task.sleep(for: .seconds(Self.timeoutSeconds))
                throw WakeTVIntentError.timedOut
            }

            try await group.next()
            group.cancelAll()
        }

        return .result()
    }
}

enum WakeTVIntentError: Error, LocalizedError, Sendable {
    case missingConfiguration
    case timedOut

    var errorDescription: String? {
        switch self {
        case .missingConfiguration:
            "Set a static IP address and MAC address for the TV first."
        case .timedOut:
            "Wake-on-LAN timed out. Check the TV's static IP and local network permission."
        }
    }
}
