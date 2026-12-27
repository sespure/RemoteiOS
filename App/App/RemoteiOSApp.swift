// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

@main
struct RemoteiOSApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "appletvremote.gen4")
                .font(.largeTitle)
            Text("RemoteiOS")
                .font(.title2.weight(.semibold))
            Text("Scaffold v\(WebOSClientModule.version)")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .glassEffect(.regular, in: .rect(corners: .concentric))
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
}
