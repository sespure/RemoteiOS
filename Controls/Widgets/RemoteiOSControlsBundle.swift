// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import AppIntents
import SwiftUI
import WidgetKit

@main
struct RemoteiOSControlsBundle: WidgetBundle {
    var body: some Widget {
        RemoteDashboardWidget()
        RemoteControlWidget()
    }
}
