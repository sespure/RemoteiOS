// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WidgetKit

private struct RemoteWidgetEntry: TimelineEntry {
    let date: Date
}

private struct RemoteWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> RemoteWidgetEntry {
        RemoteWidgetEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (RemoteWidgetEntry) -> Void) {
        completion(RemoteWidgetEntry(date: .now))
    }

    func getTimeline(
        in context: Context,
        completion: @escaping @Sendable (Timeline<RemoteWidgetEntry>) -> Void
    ) {
        let entry = RemoteWidgetEntry(date: .now)
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(30 * 60))))
    }
}

struct RemoteDashboardWidget: Widget {
    static let kind = "com.example.remoteios.widgets.remote"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: RemoteWidgetProvider()) { entry in
            RemoteWidgetView(entry: entry)
        }
        .configurationDisplayName("RemoteiOS")
        .description("Open the remote, touchpad, or wake your TV.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .supportedMountingStyles([.elevated, .recessed])
    }
}

private struct RemoteWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.levelOfDetail) private var levelOfDetail

    let entry: RemoteWidgetEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallLayout
            case .systemLarge:
                largeLayout
            default:
                mediumLayout
            }
        }
        .font(.system(.body, design: .rounded))
        .containerBackground(for: .widget) {
            background
        }
        .invalidatableContent()
    }

    private var smallLayout: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("RemoteiOS", systemImage: "appletvremote.gen4")
                .font(.headline)
                .lineLimit(1)
            Button(intent: OpenRemoteIntent()) {
                Label("Remote", systemImage: "arrow.up.left.and.arrow.down.right")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            Button(intent: OpenTouchpadIntent()) {
                Label("Touchpad", systemImage: "hand.draw")
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)
            timestamp
        }
        .padding()
    }

    private var mediumLayout: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Label("RemoteiOS", systemImage: "appletvremote.gen4")
                    .font(.headline)
                Text(levelOfDetail == .simplified ? "TV controls" : "Remote control")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                timestamp
                Spacer(minLength: 0)
            }
            VStack(spacing: 8) {
                Button(intent: OpenRemoteIntent()) {
                    Label("Remote", systemImage: "appletvremote.gen4")
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                Button(intent: OpenTouchpadIntent()) {
                    Label("Touchpad", systemImage: "hand.draw")
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                Button(intent: AuthenticatedSSAPIntent(action: .home)) {
                    Label("Home", systemImage: "house")
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
    }

    private var largeLayout: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("RemoteiOS", systemImage: "appletvremote.gen4")
                    .font(.headline)
                Spacer()
                timestamp
            }
            Text("Control your LG TV")
                .font(.title3.weight(.semibold))
            HStack(spacing: 8) {
                Button(intent: AuthenticatedSSAPIntent(action: .home)) {
                    Label("Home", systemImage: "house")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                Button(intent: AuthenticatedSSAPIntent(action: .back)) {
                    Label("Back", systemImage: "chevron.left")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                Button(intent: AuthenticatedSSAPIntent(action: .info)) {
                    Label("Info", systemImage: "info.circle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
            }
            HStack(spacing: 8) {
                Button(intent: OpenRemoteIntent()) {
                    Label("Remote", systemImage: "appletvremote.gen4")
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
                Button(intent: OpenTouchpadIntent()) {
                    Label("Touchpad", systemImage: "hand.draw")
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
            }
            .buttonStyle(.plain)
        }
        .padding()
    }

    private var timestamp: some View {
        Text(entry.date, style: .time)
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
            .invalidatableContent()
    }

    @ViewBuilder
    private var background: some View {
        switch renderingMode {
        case .fullColor:
            Color(uiColor: .secondarySystemGroupedBackground)
        case .accented:
            Color(uiColor: .secondarySystemGroupedBackground).widgetAccentable()
        case .vibrant:
            Color(uiColor: .systemBackground)
        default:
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}
