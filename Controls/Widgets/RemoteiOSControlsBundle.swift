// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import AppIntents
import SwiftUI
import WidgetKit

@main
struct RemoteiOSControlsBundle: WidgetBundle {
    var body: some Widget {
        PlaceholderControlWidget()
    }
}

/// Minimal Control Center scaffold widget. Feature controls are implemented in M6.
struct PlaceholderControlWidget: ControlWidget {
    static let kind = "com.example.remoteios.controls.placeholder"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenRemotePlaceholderIntent()) {
                Label("Remote", systemImage: "appletvremote.gen4")
            }
        }
        .displayName("RemoteiOS")
        .description("Opens RemoteiOS.")
    }
}

struct OpenRemotePlaceholderIntent: AppIntent {
    static let title: LocalizedStringResource = "Open RemoteiOS"
    static let supportedModes: IntentModes = .foreground(.immediate)

    func perform() async throws -> some IntentResult {
        .result()
    }
}
