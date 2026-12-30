// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import AppIntents
import SwiftUI
import WidgetKit

struct RemoteControlWidget: ControlWidget {
    static let kind = "com.example.remoteios.controls.wake-tv"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, intent: WakeTVIntent.self) { intent in
            ControlWidgetButton(action: intent) {
                Label("Wake TV", systemImage: "power")
                    .controlWidgetStatus(
                        intent.hasValidPayload ? "Ready to wake" : "Set the TV's static IP and MAC address"
                    )
            } actionLabel: { isRunning in
                if isRunning {
                    Label("Sending Wake-on-LAN", systemImage: "ellipsis")
                } else {
                    Label("Wake TV", systemImage: "power")
                }
            }
            .disabled(!intent.hasValidPayload)
        }
        .promptsForUserConfiguration()
        .displayName("Wake TV")
        .description("Send a unicast Wake-on-LAN packet to your configured TV.")
    }
}
