// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import WebOSClient

/// Apps tab: searchable list of HDMI inputs and installed webOS apps.
///
/// Inputs are grouped first (connected first, then label) and apps are grouped
/// alphabetically by first letter when not searching, or shown as a single
/// alphabetical results section while searching. Rows launch apps or switch
/// inputs; refresh is the only action that performs network requests.
struct AppsTabView: View {
    @Environment(WebOSStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight
    @State private var searchText = ""
    @State private var isRefreshing = false

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        let query = AppsListFilter.normalizedQuery(searchText)
        let isSearching = !query.isEmpty
        let filteredInputs = AppsListFilter.filteredInputs(store.tvState.inputs, query: query)
        let filteredApps = AppsListFilter.filteredApps(store.tvState.apps, query: query)

        ScrollView {
            VStack(
                alignment: .leading,
                spacing: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSSpacing.lg
            ) {
                header(theme: theme)

                if !isConnected {
                    connectionNote(theme: theme)
                }

                if let error = store.lastError {
                    ShellErrorCard(error: error)
                        .remoteTransition()
                }

                AppsSearchField(
                    text: $searchText,
                    theme: theme,
                    isCompactHeight: isCompactHeight
                )

                refreshRow(theme: theme)

                content(
                    theme: theme,
                    isSearching: isSearching,
                    filteredInputs: filteredInputs,
                    filteredApps: filteredApps
                )
                .remoteAnimation(RemoteMotion.quick, value: query)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, RemoteiOSLayout.screenHorizontalPadding)
            .padding(.top, isCompactHeight ? RemoteiOSSpacing.xs : RemoteiOSSpacing.sm)
            .padding(.bottom, isCompactHeight ? RemoteiOSSpacing.xxxl : RemoteiOSSpacing.huge)
            .remoteAnimation(RemoteMotion.standard, value: store.lastError != nil)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .background {
            RemoteiOSBackdrop()
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("appsTabContent")
        .tabBarMinimizeBehavior(.onScrollDown)
        .remoteSensoryFeedback(.error, trigger: store.lastError != nil)
    }

    private var isConnected: Bool {
        store.connectionState == .connected
    }

    private var emptySectionMessage: LocalizedStringKey {
        isConnected
            ? "Tap Refresh to load installed apps and inputs from the TV."
            : "Connect to your TV to see installed apps and inputs."
    }

    private var appsEmptyIdentifier: String {
        store.tvState.apps.isEmpty && store.tvState.inputs.isEmpty
            ? "apps.appsEmptyState"
            : "apps.emptyState"
    }

    // MARK: - Header and status

    private func header(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
            Text("Apps")
                .font(RemoteiOSTypography.title)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityAddTraits(.isHeader)
            if !isCompactHeight {
                Text("Installed apps and HDMI inputs reported by the active TV.")
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func connectionNote(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus(connectionState: store.connectionState)
        return HStack(alignment: .center, spacing: RemoteiOSSpacing.sm) {
            ShellStatusIndicator(status: status, tint: status.tint(in: theme))
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text("TV is not connected")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                Text(status.label)
                    .font(RemoteiOSTypography.footnote)
                    .foregroundStyle(theme.colors.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(
            padding: isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("apps.connectionNote")
    }

    // MARK: - Refresh action

    private func refreshRow(theme: RemoteiOSTheme) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            Button {
                Task {
                    guard !isRefreshing else { return }
                    isRefreshing = true
                    _ = await store.refreshAppsAndInputs()
                    isRefreshing = false
                }
            } label: {
                ShellGlassActionLabel(
                    title: String(localized: "Refresh"),
                    systemImage: "arrow.clockwise",
                    theme: theme,
                    isLoading: isRefreshing
                )
            }
            .buttonStyle(.plain)
            .remoteHitTarget()
            .remoteGlass(.glassControl)
            .disabled(!isConnected || isRefreshing)
            .opacity(isConnected ? 1 : 0.6)
            .accessibilityLabel(Text("Refresh Apps and Inputs"))
            .accessibilityHint(Text("Reloads installed apps and HDMI inputs from the TV"))
            .accessibilityIdentifier("apps.refreshButton")
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func content(
        theme: RemoteiOSTheme,
        isSearching: Bool,
        filteredInputs: [InputInfo],
        filteredApps: [AppInfo]
    ) -> some View {
        let isInputsEmpty = filteredInputs.isEmpty
        let isAppsEmpty = filteredApps.isEmpty
        let hasCachedData = !store.tvState.apps.isEmpty || !store.tvState.inputs.isEmpty

        if isSearching {
            if isInputsEmpty && isAppsEmpty {
                noResultsCard(theme: theme)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("apps.noResults")
            } else {
                if !isInputsEmpty {
                    inputsSection(filteredInputs: filteredInputs, theme: theme)
                }
                if !isAppsEmpty {
                    appsSection(apps: filteredApps, isSearching: true, theme: theme)
                }
            }
        } else if !isConnected && !hasCachedData {
            messageCard(
                title: "No TV connection",
                message: "Connect to your TV to see installed apps and inputs.",
                systemImage: "tv",
                theme: theme
            )
            .accessibilityIdentifier("apps.emptyState")
        } else {
            inputsSection(filteredInputs: filteredInputs, theme: theme)
            appsSection(apps: filteredApps, isSearching: false, theme: theme)
        }
    }

    private func inputsSection(
        filteredInputs: [InputInfo],
        theme: RemoteiOSTheme
    ) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            ShellSectionHeader(title: "Inputs")
            if filteredInputs.isEmpty {
                messageCard(
                    title: "No inputs loaded",
                    message: emptySectionMessage,
                    systemImage: "cable.connector",
                    theme: theme
                )
                .accessibilityIdentifier("apps.emptyState")
            } else {
                VStack(spacing: RemoteiOSSpacing.sm) {
                    ForEach(filteredInputs) { input in
                        AppsInputRow(
                            input: input,
                            isForeground: AppsListFilter.isInputForeground(
                                input,
                                foregroundAppID: store.tvState.foregroundAppID
                            ),
                            isTVConnected: isConnected,
                            theme: theme,
                            isCompactHeight: isCompactHeight
                        )
                    }
                }
            }
        }
    }

    private func appsSection(
        apps: [AppInfo],
        isSearching: Bool,
        theme: RemoteiOSTheme
    ) -> some View {
        let groups = AppsListFilter.appGroups(apps, isSearching: isSearching)
        return VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
            if !isSearching {
                ShellSectionHeader(title: "Apps")
            }
            if apps.isEmpty {
                messageCard(
                    title: "No apps loaded",
                    message: emptySectionMessage,
                    systemImage: "app.fill",
                    theme: theme
                )
                .accessibilityIdentifier(appsEmptyIdentifier)
            } else {
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.md) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
                            AppsGroupHeader(title: group.header)
                            VStack(spacing: RemoteiOSSpacing.sm) {
                                ForEach(group.apps) { app in
                                    AppsAppRow(
                                        app: app,
                                        isForeground: store.tvState.foregroundAppID == app.id,
                                        isTVConnected: isConnected,
                                        theme: theme,
                                        isCompactHeight: isCompactHeight
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Cards

    private func noResultsCard(theme: RemoteiOSTheme) -> some View {
        VStack(alignment: .leading, spacing: RemoteiOSSpacing.sm) {
            HStack(alignment: .top, spacing: RemoteiOSSpacing.md) {
                Image(systemName: "magnifyingglass")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.tertiaryText)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                    Text("No matches")
                        .font(RemoteiOSTypography.headline)
                        .foregroundStyle(theme.colors.primaryText)
                    Text("Try a different name or clear the search")
                        .font(RemoteiOSTypography.subheadline)
                        .foregroundStyle(theme.colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Button {
                searchText = ""
            } label: {
                Label {
                    Text("Clear search")
                } icon: {
                    Image(systemName: "xmark.circle")
                }
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.accentColor)
                .frame(minHeight: RemoteiOSLayout.minimumHitTarget)
            }
            .buttonStyle(.plain)
            .remoteHitTarget()
            .accessibilityLabel(Text("Clear search"))
            .accessibilityHint(Text("Clears the search and shows all apps and inputs"))
            .accessibilityIdentifier("apps.noResultsClearButton")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(
            padding: isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md
        )
    }

    private func messageCard(
        title: LocalizedStringKey,
        message: LocalizedStringKey,
        systemImage: String,
        theme: RemoteiOSTheme
    ) -> some View {
        HStack(alignment: .top, spacing: RemoteiOSSpacing.md) {
            Image(systemName: systemImage)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.tertiaryText)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: RemoteiOSSpacing.xs) {
                Text(title)
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(message)
                    .font(RemoteiOSTypography.subheadline)
                    .foregroundStyle(theme.colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .remoteCardSurface(
            padding: isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md
        )
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG

@MainActor
private func appsPreviewStore(
    connectionState: ConnectionState = .connected,
    tvState: TVState = DebugMockScenario.sampleTVState,
    lastError: WebOSError? = nil
) -> WebOSStore {
    let store = WebOSStore()
    store.applyPreviewState(
        profiles: [DebugMockScenario.livingRoomProfile],
        activeProfileID: DebugMockScenario.livingRoomProfile.id,
        connectionState: connectionState,
        tvState: tvState,
        lastError: lastError
    )
    return store
}

private extension View {
    @MainActor
    func appsPreview(
        store: WebOSStore,
        scheme: ColorScheme,
        accent: AccentChoice = .neutral,
        increasedContrast: Bool = false,
        reduceTransparency: Bool = false,
        reduceMotion: Bool = false
    ) -> some View {
        self
            .environment(store)
            .environment(AppSettingsStore.preview(AppSettings(accent: accent)))
            .environment(\.colorScheme, scheme)
            .environment(\.accentChoice, accent)
            .preferredColorScheme(scheme)
            .environment(\._colorSchemeContrast, increasedContrast ? .increased : .standard)
            .environment(\._accessibilityReduceTransparency, reduceTransparency)
            .environment(\._accessibilityReduceMotion, reduceMotion)
            .compactHeightLayout()
    }
}

#Preview(
    "Apps - Dark - Connected",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = appsPreviewStore()
    return AppsTabView()
        .appsPreview(store: store, scheme: .dark)
}

#Preview(
    "Apps - Light - Connected",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = appsPreviewStore()
    return AppsTabView()
        .appsPreview(store: store, scheme: .light)
}

#Preview(
    "Apps - Dark - Compact 375x667",
    traits: .fixedLayout(width: 375, height: 667)
) {
    let store = appsPreviewStore()
    return AppsTabView()
        .appsPreview(store: store, scheme: .dark)
}

#Preview(
    "Apps - Disconnected - Empty",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = appsPreviewStore(
        connectionState: .disconnected,
        tvState: TVState()
    )
    return AppsTabView()
        .appsPreview(store: store, scheme: .dark)
}

#Preview(
    "Apps - Error",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = appsPreviewStore(
        lastError: .requestTimedOut(uri: "ssap://com.webos.applicationManager/launch")
    )
    return AppsTabView()
        .appsPreview(store: store, scheme: .dark)
}

#Preview(
    "Apps - Accessibility - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = appsPreviewStore()
    return AppsTabView()
        .appsPreview(
            store: store,
            scheme: .dark,
            increasedContrast: true,
            reduceTransparency: true,
            reduceMotion: true
        )
}

#Preview(
    "Apps - RTL - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = appsPreviewStore()
    return AppsTabView()
        .appsPreview(store: store, scheme: .dark)
        .environment(\.layoutDirection, .rightToLeft)
}

#Preview(
    "Apps - AX5 - Dark",
    traits: .fixedLayout(width: 393, height: 852)
) {
    let store = appsPreviewStore()
    return AppsTabView()
        .appsPreview(store: store, scheme: .dark)
        .dynamicTypeSize(.accessibility5)
}

#endif
