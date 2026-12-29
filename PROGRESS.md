# RemoteiOS — Progress Tracker

> Live tracking document synchronized 1:1 with [PLAN.md](PLAN.md).
> Last updated: 2026-12-29 (Queued `M1.11`, `M2.7`, `M4.21`–`M4.22`, and `M5.39`–`M5.44` before `M6`).

---

## Milestones

### M0 — Repo & Project Setup
- [x] `M0.1` Create directory skeleton with `.gitkeep` placeholders.
- [x] `M0.2` Create comprehensive Swift/Xcode/macOS `.gitignore`.
- [x] `M0.3` Write `SPEC.md`, `PLAN.md`, and `PROGRESS.md` aligned to verified iOS 27.0 SDK findings.
- [x] `M0.4` Add exact canonical GNU AGPL-3.0 text to `LICENSE` (661 lines, 34,523 bytes fetched verbatim from GNU).
- [x] `M0.5` Confirm user clarifying answers (`RemoteiOS`, Personal Team, physical-remote-first MVP, iPhone-only, English-only, webOS 25 `10.3.2-34`, Apple TV Remote-style layout, full haptics enabled).
- [x] `M0.6` Create `Packages/WebOSClient/Package.swift` (`swift-tools-version: 6.4`, `.iOS(.v27)`, `.swiftLanguageMode(.v6)`) and base iPhone-only Xcode project (`TARGETED_DEVICE_FAMILY = 1`) with app, extension, and test targets.

### M1 — `WebOSClient` Core Protocol & Mock Tests
- [x] `M1.1` Define core models (`TVProfile`, `WebOSError`, `RemoteCommand`, `AppInfo`, `InputInfo`, `PowerState`, `VolumeState`).
- [x] `M1.2` Implement `SSAPEnvelope`, `SSAPCodec`, `RegistrationPayload` (`PROMPT` + permissions manifest), and request/response correlation types.
- [x] `M1.3` Define protocol seams (`WebSocketTransport`, `KeychainStoring`, `WakeOnLANSender`, `TVDiscovering`, injectable clock/sleeper).
- [x] `M1.4` Implement `IPAddressValidator` (strict RFC1918 + link-local IPv4 validation).
- [x] `M1.5` Implement `ReconnectPolicy` (exponential backoff with full jitter, `0.5s`→`15s`) and `actor WebOSClient` core state machine (keepalive, `6s` command timeout, `60s` pairing timeout, re-subscribable URIs).
- [x] `M1.6` Write comprehensive unit tests in `Packages/WebOSClient/Tests/WebOSClientTests` covering handshake, correlation, timeouts, errors, validation, subscriptions, and jittered backoff.
- [x] `M1.7` Fix live volume state synchronization: ensure initial `ssap://audio/getVolume` fetch and persistent subscription immediately populate `tvState.volume` on launch/connect (instead of showing `0` until changed in-app) and react to changes from another remote.
- [x] `M1.8` Fix & complete picture/power SSAP commands: fix `Screen Off` (`turnOffScreen`/`turnOnScreen`) so it actually turns off the TV screen, wire the brightness slider to live SSAP `setSystemSettings` (not visual-only), and add picture mode preset switching (Cinema Mode, Standard, etc.).
- [x] `M1.9` Fix `Screen Off` `401 insufficient permissions` error: expanded `RegistrationPayload.defaultPermissions` with `CONTROL_TV_SCREEN`, `CONTROL_TV_STANBY`, `READ_SETTINGS`, `WRITE_SETTINGS`, `UPDATE_NOTIFICATION_TOAST`, and `CONTROL_USER_INFO` (re-pairing on the TV is required so the issued `client-key` receives the new permissions).
- [x] `M1.10` Fix Brightness `404 no such service or method` error: switched primary `SSAPURI.setSystemSettings` to `ssap://settings/setSystemSettings`, added `ssap://com.webos.service.settings/setSystemSettings` fallback on 404, and mapped final 404 responses to `WebOSError.unsupportedOnModel(command:)`.
- [x] `M1.11` Fix idle connection freeze/unresponsiveness: added immediate keepalive health-probe on `requestTimedOut`, foreground `.inactive -> .active` keepalive verification, and single transparent pointer-socket retry on stale socket failure in `WebOSStore`.

### M2 — Transport, TLS, Keychain & Wake-on-LAN
- [x] `M2.1` Implement `URLSessionWebSocketTransport` (`wss://` 3001 + `ws://` 3000 fallback, ping/pong keepalive).
- [x] `M2.2` Implement `LocalTLSDelegate` accepting self-signed certs only when host equals selected TV AND is validated private/link-local IPv4, plus optional TOFU leaf cert SHA-256 pinning.
- [x] `M2.3` Implement `KeychainClientKeyStore` using `SecItem*`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, and optional `accessGroup: String? = nil` seam.
- [x] `M2.4` Implement `UnicastWoLClient` (102-byte magic packet, `NWConnection` unicast UDP port `9`, 2–3 retries spaced `150–250ms`).
- [x] `M2.5` Implement optional `BonjourTVBrowser` (`NWBrowser`) behind `TVDiscovering`.
- [x] `M2.6` Implement `TVProfileStore` and unit tests covering magic packet bytes, Keychain wrapper contract, and TLS host/IP guard logic.
- [x] `M2.7` Fix `Scan Local Network` TV discovery: browse `_webos._tcp`, `_lg-smart-device._tcp`, and `_lge-ssap._tcp` in parallel (declared in `Info.plist`), increase endpoint resolution timeout to `3.0s`, and clarify Bonjour limitations in the empty-scan hint.
- **M2 completion notes (2026-12-27):**
  - Verified via `swift test` (host macOS `.v27` test-only platform added to `Package.swift`): **178 tests in 15 suites passed, 0 failures/warnings**. `xcodebuild build -scheme RemoteiOS` succeeds for iOS 27.0 Simulator; both `Info.plist` files pass `plutil -lint`.
  - `M2.1`/`M2.2`: transport validates `ws`/`wss`, ports, private/link-local IPv4 host and exact host match; maps transport errors and honors cancellation. `.ws` fallback is profile/helper-driven (`plaintextFallback()`), not automatic. TOFU pinning applies when a `KeychainStoring` is injected into the transport; pin reset uses `clearPinnedFingerprint(forHost:)`. Real TLS/ping/pin verification remains in `M7.2`.
  - `M2.3`/`M2.6`: `SecItem*` call paths are tested through an internal injectable fake `KeychainSecItemClient`; real Keychain/access-group behavior is deferred to device verification (`M7.3`). `TVProfileStore` validates host/port/MAC and preserves the last persisted blob if encoding fails.
  - `M2.4`: `retries` means **total send attempts**, clamped to `2...3` (default `3`); interval is clamped to `150–250 ms` (default `200 ms`). Strict unicast validation also rejects `.0`/`.255` last octets; UDP sends honor task cancellation; only `EPERM`/`EACCES` map to `localNetworkPermissionDenied`. Hardware WoL verification remains in `M7.5`.
  - `M2.5`: Bonjour discovery deduplicates, replaces/stops cleanly, and performs best-effort `_webos._tcp` endpoint resolution (1.5 s timeout, private/link-local IPv4 filter) to populate `host`/`port`, falling back to name-only results. `NSBonjourServices` (`_webos._tcp`) is declared in the app `Info.plist` only.
  - Client lifecycle hardening: generation tokens ignore stale socket frames/errors across switches; failed reconnects tear down sockets; manual `disconnect()` wins races with `connect()`; continuations honor task cancellation; spontaneous transport `.cancelled` fails cleanly rather than leaving a dead `.connected` state.

### M3 — Pointer Input Socket
- [x] `M3.1` Implement `PointerMessageCodec` for plain-text `key:value\n...\n\n` frames (`move`, `click`, `scroll`, `button`).
- [x] `M3.2` Implement `actor PointerInputClient` with 30–60 Hz `move` delta coalescing.
- [x] `M3.3` Enforce flush-before-`click`/`button` ordering and automatic socket re-fetch on SSAP reconnect.
- [x] `M3.4` Write unit tests verifying message formatting, coalescing rate/accumulation, ordering guarantees, and reconnect teardown.
- [x] `M3.5` Fix `Info` button (`i` in circle — 5th button in the Remote navigation row): verify pointer button name mapping and dispatch over `PointerInputClient` (with SSAP fallback if needed on webOS 25).
- **M3 completion notes (2026-12-27):**
  - Verified via `swift test` in `Packages/WebOSClient`: **215 tests in 17 suites passed, 0 failures/warnings** (10 consecutive full-suite runs clean). Clean `swift build --build-tests` produces zero warnings/errors; `xcodebuild build -project RemoteiOS.xcodeproj -scheme RemoteiOS -destination 'generic/platform=iOS Simulator'` succeeds.
  - `M3.1`: `PointerMessage` + `PointerMessageCodec` encode/decode strict LF-only `key:value\n...\n\n` frames in canonical key order (`type`, `dx`, `dy`, `down` for `move`; `type`, `dx`, `dy` for `scroll`; `type`, `name` for `button`; `type` for `click`). Button names are strictly validated (`[A-Z0-9_]{1,64}`) to prevent frame injection; malformed frames and invalid button names throw `WebOSError.malformedMessage`.
  - `M3.2`: `PointerInputConfiguration` clamps update rate to `30–60 Hz` (default `60 Hz`; non-finite input defaults to `60`) and exposes `moveIntervalSeconds`. `actor PointerInputClient` coalesces high-frequency `move(dx:dy:down:)` deltas via saturating accumulation and the latest `down` state, skips no-op batches (`dx == 0 && dy == 0 && down == lastSentDown`), and schedules at most one flush timer per pending batch through the injected `TaskSleeper`.
  - `M3.3`: Outbound frames drain through a single FIFO writer so actor reentrancy or a suspended `transport.send` cannot reorder frames. `click`, `scroll`, and `button` synchronously flush pending coalesced moves into the queue before enqueuing their own frame; `button(for:)` maps `RemoteCommand.pointerButtonName`. `PointerSocketProviding` seam + `WebOSClient` conformance (`activeTVHost()`); `startObservingConnection()` consumes primary `connectionStates()`, invalidates the pointer socket and pending work on any non-`.connected` state, and automatically re-fetches a fresh `getPointerInputSocket` path and reconnects on `.connected` while active. `disconnect()` keeps observation and disables auto-refresh until the next operation; `stop()` stops observation and ignores later state changes. Generation/token guards prevent stale connect/send races and resume waiting callers on invalidation (no hung continuations).
  - `M3.4`: 14 codec tests + 23 pointer client tests (37 new tests total) cover frame formatting/validation, rate clamping, coalescing accumulation/no-op skipping, flush-before-click/button/scroll ordering, strict FIFO under suspended send, shared concurrent connect attempts, reconnect teardown and fresh-socket re-fetch, lazy connect, error propagation/retry, in-flight invalidation, `disconnect()`/`stop()` semantics, and real `WebOSClient` provider/path conformance. Also hardened two pre-existing M2 lifecycle tests against a receive-waiter/disconnect race that surfaced once on the first full-suite run.
  - Live pointer socket latency/coalescing feel, scroll direction, flush-before-click behavior, and haptics remain device-verification work tracked under `M7.4`.

### M4 — Design System & App Shell
- [x] `M4.1` Create `App/DesignSystem` tokens (backdrop gradients, neutral + 4 optional accents, glass tokens, semantic colors, typography, `4pt` spacing, `ConcentricRectangle`, `44×44pt` hit target helpers).
- [x] `M4.2` Implement accessibility fallbacks (`accessibilityReduceTransparency` opaque + `1pt` border + `.glassEffect(.identity)`, increased contrast, reduce motion).
- [x] `M4.3` Implement `.sensoryFeedback` helpers and UIKit high-frequency touchpad haptic wrapper.
- [x] `M4.4` Implement `@Observable @MainActor WebOSStore` bridging `WebOSClient`, `PointerInputClient`, `TVProfileStore`, and app foreground/background lifecycle.
- [x] `M4.5` Build 3-tab floating Liquid Glass `TabView` (`Remote`, `Touchpad`, `Apps`), `.tabBarMinimizeBehavior` rules, modal sheets, and `NSLocalNetworkUsageDescription` + `NSAllowsLocalNetworking` in `Info.plist`.
- [x] `M4.6` Set up base English String Catalogs (`.xcstrings`) and verify `#Preview` builds across light/dark and key device sizes.
- [x] `M4.7` Fix button press gradient/paint-spill feedback: trigger the gradient cleanly on normal tap (not only on long-press) and fix buggy rendering.
- [x] `M4.8` Fix segmented control (`D-Pad | Media | 123`) drag behavior: prevent tab labels from moving along with the glass lens when pressed and dragged sideways.
- [x] `M4.9` Rework top header controls: make the top-left connected TV button open a quick-switch dropdown menu first (with a bottom action to open detailed TV Manager settings), and fix the Settings button so it responds to a normal tap instead of only long-press.
- [x] `M4.10` Refine Settings sheet layout & surfaces: disable unintended horizontal (left/right) scrolling and replace section block fills with more cohesive, restrained, tasteful surfaces.
- [x] `M4.11` Segmented control (`D-Pad | Media | 123`) Liquid Glass state: keep the neutral gray pill while untouched/at rest, and transition to true Liquid Glass when pressed or dragged.
- [x] `M4.12` Top-left TV switcher morph transition: morph/expand the TV selector button smoothly into the quick-switch menu (and collapse back) instead of popping a separate menu overlay on top of the button.
- [x] `M4.13` Header bar blur treatment: remove solid/tinted backing surfaces under the Power, Settings, and TV selector buttons and replace them with `.ultraThinMaterial` blur.
- [x] `M4.14` Hardcoded color audit: moved `keyRed`, `keyGreen`, `keyYellow`, `keyBlue`, and `touchpadDot` into `RemoteiOSSemanticColors` and replaced hardcoded usages across features.
- [x] `M4.15` Remove button press glow everywhere (temporary): disabled press glow and paint-spill overlays in `RemoteGlassButtonBody`.
- [x] `M4.16` Persistent bottom error pill banner: mounted `ShellErrorPillBanner` above the tab bar in `RootShellView` with swipe-only dismissal and removed inline `ShellErrorCard` from main tabs.
- [x] `M4.17` Restore Liquid Glass on header controls & pop-out menu: restore true Liquid Glass material on the Power button, Settings button, and the header pop-out menu (superseding `M4.13` blur-only backing where Liquid Glass disappeared).
- [x] `M4.18` Native SwiftUI morphing TV switcher pop-up: replace the iOS 18–style expanding menu on the TV name / `Connected` button (which pushes down the interface below it) with a native SwiftUI pop-up/menu overlay using default smooth animation that morphs/flows directly out of the button into the option selection panel without shifting underlying layout (refining `M4.12`).
- [x] `M4.19` Native SwiftUI segmented control (`D-Pad | Media | 123`) Liquid Glass: replace the custom iOS 18–style segmented control with Apple's default native SwiftUI segmented `Picker` using the same default gray fill as Settings at rest, so Liquid Glass appears on press/drag (matching the native tab bar) and returns to that Settings-matching gray state when untouched or released (refining `M4.8`, `M4.11`).
- [x] `M4.20` Swap top-right Power and Settings buttons: swap the positions of the Power/Wake button and the Settings button in the top-right header cluster.
- [x] `M4.21` Fix TV switcher button-to-menu morph transition: switched `tvSwitcherMenu` to native `.buttonStyle(.glass)` + `.buttonBorderShape(.capsule)` so the Liquid Glass button smoothly morphs into the pop-up menu without staying duplicated behind it.
- [x] `M4.22` Unify message, empty-state, and info block fills with Settings: aligned `RemoteiOSSemanticColors.cardFill` to `Color(uiColor: .secondarySystemGroupedBackground)` so empty-state, message, and info cards match Settings surfaces.
- **M4 completion notes (2026-12-28):**
  - Verified via `swift test` in `Packages/WebOSClient`: **238 tests in 18 suites passed** (23 new `WebOSStore` tests). `xcodebuild` Debug and Release simulator builds succeed with **0 compiler warnings/errors**. `xcodebuild test` on iPhone 18 Pro (iOS 27.0 Simulator) passed **10 tests**: `ShellPresentationTests` (7), `appLinksWebOSClient` (1), and `RemoteiOSUITests` (2: tabs/header controls; Settings and TV Manager sheets open/dismiss). `App/Resources/Localizable.xcstrings` (87 English keys) passes JSON validation, compiles with `xcstringstool`, and ships as `en.lproj/Localizable.strings` in the app bundle.
  - `M4.1`/`M4.2`: `App/DesignSystem` provides `RemoteiOSSpacing` (4pt grid), `RemoteiOSLayout` (44pt hit target, screen/card/cluster constants), `RemoteiOSShape` (`ConcentricRectangle` with minimum radii so standalone 44pt controls render as circles/capsules and cards keep a rounded silhouette), `RemoteiOSTypography` (monospaced-digit helpers for numeric text), `AccentChoice` (neutral + blue/violet/amber/green), `RemoteiOSSemanticColors`, `RemoteiOSTheme`, `RemoteiOSBackdrop`, named glass tokens (`glassControl`, `glassPrimary`, `glassTintedDestructive`, `glassTintedStandby`, `glassClearOverlay`), `GlassCluster`, `.remoteGlass`, and `.remoteCardSurface`. Tinted glass tokens use partial-alpha tints so refraction stays visible and labels remain legible on both backdrops (verified on simulator in dark/light). Reduce Transparency swaps in opaque semantic fills, a 1pt (2pt Increased Contrast) border, and `.glassEffect(.identity)`; Increased Contrast strengthens text, card borders, and glass borders; `RemoteMotion`/`.remoteAnimation`/`.remoteTransition` honor Reduce Motion with an opacity cross-fade.
  - `M4.3`: `RemoteHapticFeedback` maps `press`/`selection`/`release`/`success`/`error`/`impact` to SwiftUI `.sensoryFeedback` via `.remoteSensoryFeedback(_:trigger:condition:)` with a default-on `\.hapticsEnabled` environment toggle. `@MainActor TouchpadHapticEngine` reuses prepared `UIImpactFeedbackGenerator`/`UISelectionFeedbackGenerator` instances for 30–60 Hz touchpad streams, with a clock-injectable 45 ms move-tick throttle (`emittedMoveTickCount` seam) and `prepare`/`playMoveTick`/`playClick`/`playRelease`/`end`.
  - `M4.4`: `@Observable @MainActor WebOSStore` owns `WebOSClient`, `PointerInputClient`, `TVProfileStore`, and `WakeOnLANSender`, exposing profile CRUD/active selection, connection and `tvState` observation, `connect`/`disconnect`/`reconnect`/`sendCommand`/`refreshAppsAndInputs`/`wakeTV`, pointer bridge methods, and lifecycle transitions. `RemoteiOSApp` calls `bootstrap()` once and forwards `scenePhase` `.active`/`.inactive`/`.background` to `handleLifecycleChange(_:)`; background disconnects without calling `shutdown()` so foreground state restores the session. 23 deterministic store tests use injected fakes.
  - `M4.5`: `RootShellView` renders a 3-tab iOS 27 floating Liquid Glass `TabView` (Remote default, Touchpad, Apps) with `.tabBarMinimizeBehavior(.never)` on Remote/Touchpad and `.onScrollDown` on Apps. `ShellHeaderBar` groups the TV status pill (opens TV Manager), Power/Wake button (destructive/standby/neutral token by state), and Settings button in one `GlassCluster` with 44pt targets, VoiceOver labels/hints, accessibility identifiers, and `isDynamicIslandLimitedInWidth` subtitle suppression. `TVManagerSheet` and `SettingsSheet` present as modal sheets. Each tab paints `RemoteiOSBackdrop` behind its `ScrollView` because `TabView` pages are hosted on an opaque system background; every scroll view uses `.scrollEdgeEffectStyle(.soft, for: [.top, .bottom])`; static cards use `.remoteCardSurface()` with zero nested glass. `Info.plist` verified: `NSLocalNetworkUsageDescription`, `NSAllowsLocalNetworking`, `_webos._tcp` Bonjour service, portrait-only. Simulator launch on iPhone 18 Pro confirmed clean dark and light rendering with system appearance honored (no forced color scheme).
  - `M4.6`: Base English `App/Resources/Localizable.xcstrings` plus 23 DEBUG-only `#Preview` blocks covering light/dark at 393×852, compact 375×667, large 440×956, Increased Contrast, Reduce Transparency, Reduce Motion, and an alternate amber accent; previews instantiate an inert `WebOSStore()` without `bootstrap()` or network activity.
  - M4 compliance scan: zero banned APIs (`#available`, `PreviewProvider`, `Text + Text`, `openAppWhenRun`, `ForegroundContinuableIntent`, `IntentTimelineProvider`), zero nested glass, SPDX headers present on all new/modified Swift files. Interactive controls for the tabs/sheets remain M5 placeholder states; live haptics/TLS/Keychain/WoL remain tracked under M7.

### M5 — Remote, Touchpad, Apps & TV Manager UI
- [x] `M5.1` Build Apple TV Remote–style `Remote` screen with `D-Pad | Media | 123` segmented mode, color buttons, persistent volume/slider/mute + channel rockers, and Power/WoL + Screen Off/On actions.
- [x] `M5.2` Build `Touchpad` screen with drag/tap/two-finger scroll gestures, 30–60 Hz bridge, `glassClearOverlay` quick bar, and VoiceOver direct-interaction + accessible toolbar fallback.
- [x] `M5.3` Build `Apps` screen (installed apps & HDMI inputs list, foreground badge, soft scroll edges, `.tabBarMinimizeBehavior(.onScrollDown)`).
- [x] `M5.4` Build `TVManager` sheets (profiles CRUD, RFC1918 IP validation, optional Bonjour scan, pairing countdown flow, privacy-safe Diagnostics excluding `client-key`).
- [x] `M5.5` Build `Settings` sheet (appearance, accent, haptics, touchpad tuning, default `wss://`/`ws://`, WoL retries, Screen-Off visibility, AGPL-3.0 & privacy info).
- [x] `M5.6` Implement compact-height (`< 750pt`) iPhone portrait layout safeguards and baseline LTR hardware-cluster ergonomics (additional languages / RTL deferred past v1).
- [x] `M5.7` Remote layout revision: remove in-tab "Remote" title and duplicate TV Manager button; replace TV name/IP/status summary card with 2-column pinned app tiles (4 or 6 selectable, app picker); remove bottom Power Off and Disconnect; move Screen Off/On between Channel Up/Down; remove 1-step Volume Up/Down buttons.
- [x] `M5.8` Physical-remote controls & press feedback: circular D-pad ring with four arrow segments and large inset OK; vertical brightness slider left, vertical volume slider right with Mute beneath; accent-tinted Liquid Glass main controls reveal a same-color gradient on press.
- [x] `M5.9` Solid adaptive backdrop: pure black in dark mode / pure white in light mode across all tabs and sheets; accent restricted to selected accent-bearing controls.
- [x] `M5.10` Touchpad revision: Back/Home/Mute quick strip moved into its own non-overlapping lane; solid black/white touchpad surface with Freeform-style dot-grid texture.
- [x] `M5.11` Apps revision: 2-column tile grid (2 per row) for apps and inputs; Liquid Glass search field.
- [x] `M5.12` Protocol, settings, localization & verification: best-effort brightness command + unit test; pinned tile count (4/6) and pinned app IDs in `AppSettings` with tolerant decoding; updated Localizable.xcstrings and tests; builds/tests verified on iPhone 17e (iOS 27.0 Simulator).
- [x] `M5.13` D-Pad geometry, press isolation & color-button paint spill: remove corner rounding on `DPadArcSegmentShape` arrow edges; fix glass press highlight so only the pressed button glows (not sibling buttons in the cluster); add ~`1.5×` conditional same-color paint-spill blot underneath pressed/held colored buttons.
- [x] `M5.14` Remote deck sizing, Screen Off accent toggle & full-width rows: enlarge D-pad and vertical Brightness/Volume sliders slightly; expand 5 nav buttons (`Back`, `Home`, `Inputs`, `Menu`, `Info`) and 4 color buttons (`R/G/Y/B`) across the full width of their rows; make `Screen Off` neutral clear glass when active and app-accent tinted (`.glassPrimary`, not yellow) only when screen is off.
- [x] `M5.15` `Media` & `123` layout rework: resize `123` keypad digits and Brightness/Volume sliders proportionally to match the updated D-pad; redesign `Media` cluster to match updated D-pad size with large central **Play/Pause toggle** (remove separate `Pause`), `Rewind`/`Fast-Forward` on left/right, and square controls above/below (**`Menu`** top slot confirmed by user, `Stop` bottom slot); track play/pause toggle state over SSAP `.play`/`.pause`.
- [x] `M5.16` Mute icon & toggle fix (`Remote` + `Touchpad`): use `speaker.slash.fill` on both the Remote Mute button (below Volume slider) and Touchpad quick-action strip (`Back`, `Home`, `Mute`); fix mute toggle behavior on both tabs so pressing toggles mute on/off reliably even when live `tvState.volume?.isMuted` is stale or missing.
- [x] `M5.17` Touchpad expansion & Accessible Controls removal: remove `"Accessible Controls"` header text and all 7 buttons (`TouchpadAccessibilityToolbar`) from the Touchpad tab; expand `TouchpadGestureSurface` to occupy nearly the entire tab area with the `Back / Home / Mute` quick-action strip in its own non-overlapping lane.
- [x] `M5.18` Apps tab icons & polish verification: real TV app icon loading from `AppInfo.iconURL` (`TVAppIconLoader`, LAN/self-signed TLS aware with `app.fill` fallback), `WebOSStoreTests` (256/256), `M5FlowUITests` updates, and full `xcodebuild test` on iOS 27.0 Simulator passed (`** TEST SUCCEEDED **`).
- [x] `M5.19` Touchpad hint cleanup: remove the `Drag to move • Tap to click • Two-finger drag to scroll` text from the Touchpad tab.
- [x] `M5.20` Apps tab glass cards & centering: make app cards in the Apps tab Liquid Glass (non-nested) and center icons and text inside each card.
- [x] `M5.21` Remote pinned & active app icons: fix pinned app tiles displaying a square placeholder instead of the app icon, and ensure the active app displays its own logo instead of the default icon.
- [x] `M5.22` Remote pinned-apps cleanup: remove the `Pinned Apps` label and `Edit` button from the Remote tab and move pinned-app configuration to the Settings sheet.
- [x] `M5.23` Remote `D-Pad` & `123` geometry fixes: give the `D-Pad` more vertical height to remove empty space below it, stop treating `D-Pad` as one unified element (pressing should light up only the individual segment, not the whole `D-Pad`), and fix slightly overlapping digit buttons in `123` mode.
- [x] `M5.24` Remote navigation row & Picture Mode menu: slightly enlarge icons in the 5-button row (`Back`, `Home`, `Inputs`, `Menu`, `Info`), and add a popup/dropdown menu button below the brightness slider to switch TV picture presets (Cinema Mode, Standard, etc.).
- [x] `M5.25` Apps card long-press artifact fix: added `.clipShape(shape)` and `.compositingGroup()` on `AppsInputTile`/`AppsAppTile` alongside disabled press glow.
- [x] `M5.26` Remote non-scrollable fixed screen: replaced `ScrollView` with a fixed `VStack` filling the tab height.
- [x] `M5.27` Settings grouped section surfaces: styled `SettingsSheet` and `SettingsSectionCard` with `systemGroupedBackground` / `secondarySystemGroupedBackground` (gray in dark, white in light).
- [x] `M5.28` Light-theme slider rendering fix: added adaptive opaque track backing and hairline border to `RemoteVerticalSlider`.
- [x] `M5.29` Screen-edge button inset spacing: increased `RemoteiOSLayout.screenHorizontalPadding` from `16` to `20`.
- [x] `M5.30` `123` tab vertical stretch: stretched `keypadCluster` vertically across the available deck height.
- [x] `M5.31` Live Settings sheet theme update: applied `.preferredColorScheme` and `.accentChoice` directly on `SettingsSheet`.
- [x] `M5.32` Pinned apps fixed to 4: removed the 6-tile option from `AppSettings`, `SettingsSectionViews`, `PinnedAppsPickerSheet`, previews, and updated `AppSettingsTests`.
- [x] `M5.33` `D-Pad` vertical stretch: wrapped the main deck in a flexible `GeometryReader` so `CircularDPadView` and flanking sliders expand vertically.
- [x] `M5.34` Slider drag/readout overlap fix: isolated numeric readout above the clipped slider capsule with `zIndex`.
- [x] `M5.35` Slider icon placement: moved Brightness and Volume icons to the top of each slider track.
- [x] `M5.36` Media tab Green & Blue button fills: applied semantic `keyRed`/`keyGreen`/`keyYellow`/`keyBlue` swatches with matching translucent tinted backgrounds on all 4 color buttons.
- [x] `M5.37` Restore missing Volume slider: fix the regression causing the vertical Volume slider to disappear completely from the Remote screen.
- [x] `M5.38` Apps tab header cleanup: remove the `Apps` title and the `Installed apps and HDMI inputs reported by the active TV.` subtitle text from the Apps tab.
- [x] `M5.39` Restore Liquid Glass press effect on D-Pad arrow segments: added a crisp, strictly clipped per-button glass press highlight in `RemoteGlassButtonBody` (zero bleed) so all four D-Pad arrows match `OK` press/hold feedback.
- [x] `M5.40` Restore Liquid Glass press/hold effect on Apps cards: removed outer `.clipShape(shape)` and `.compositingGroup()` from `AppsInputTile`/`AppsAppTile` so native Liquid Glass press/hold feedback renders cleanly without clipping artifacts.
- [x] `M5.41` Smooth Liquid Glass animation on Touchpad `Mute` button: aligned `quickStripButton` shape to `Capsule()` and smoothed the `isMuted` tint transition (`.smooth(duration: 0.25)`).
- [x] `M5.42` Unify `TV Manager` option fills with `Settings`: switched `TVManagerSheet` background and `presentationBackground` to `Color(uiColor: .systemGroupedBackground)` and cards to `secondarySystemGroupedBackground` via `cardFill`.
- [x] `M5.43` Clean up Add TV screen header and fills: hid the redundant Back button on Add TV (keeping `Cancel`) and aligned `ProfileEditorView` background and card fills to `Settings`.
- [x] `M5.44` Unify `Diagnostics` colors with `Settings`: aligned `DiagnosticsView` / `DiagnosticsContentView` backgrounds and card fills to `Settings`.
- **M5.13–M5.18 implementation notes (2026-12-29, uncommitted as requested):**
  - `M5.13`: `DPadArcSegmentShape` defaults to `cornerRadius = 0` with straight radial arrow edges. `CircularDPadView` uses `GlassCluster(spacing: 0)` and disables paint-spill bleed on overlapping arc segments while keeping strictly clipped per-button press gradients; standalone/color-key buttons (`RemoteColorKeyButton`, `OK`, `Play/Pause`) render a `~1.5×` blurred same-color paint-spill blot underneath while pressed (honoring Reduce Transparency / Reduce Motion).
  - `M5.14`: `dpadDiameter` enlarged to `204/236pt` and `sliderWidth` to `48/54pt`; the 5 navigation buttons and 4 color buttons expand full-width across their rows; `Screen Off` uses `.glassControl` when active and `.glassPrimary` only when screen is off.
  - `M5.15`: `Media` redesigned as a cross layout (`Menu` top, `Stop` bottom, `Rewind` left, `Fast-Forward` right, central `Play/Pause` toggle removing separate `Pause`); `123` keypad cells scale proportionally to `dpadDiameter`; playback state tracked via `WebOSStore.isPlaying` / `togglePlayPause()`.
  - `M5.16`: `RemoteTabView` (`remote.volume.mute`) and `TouchpadTabView` (`touchpad.quick.mute`) both render `speaker.slash.fill` and invoke `WebOSStore.toggleMute()`, which tracks `effectiveIsMuted` with optimistic override when live `tvState.volume?.isMuted` is stale/missing.
  - `M5.17`: Removed `TouchpadAccessibilityToolbar` and the redundant Touchpad header so `TouchpadGestureSurface` expands to fill the tab above the non-overlapping `Back / Home / Mute` quick-action strip; updated `touchpad.surface` accessibility hint.
  - `M5.18`: Added `App/Features/Apps/TVAppIconLoader.swift` (registered in `RemoteiOS.xcodeproj/project.pbxproj`) reusing `LocalTLSDelegate` for private/link-local IPv4 HTTPS icons with `NSCache` and `app.fill` fallback in `AppsAppTile` (fixed `String?` → `URL(string:)` conversion). Verified via `swift test --disable-sandbox --package-path Packages/WebOSClient` (**256 tests in 20 suites passed**, including 2 new toggle tests), `swiftc -parse` (`PARSE_OK`), banned-API scan (`NO_BANNED_APIS`), and `xcodebuild test` on iOS 27.0 Simulator (`** TEST SUCCEEDED **`). No git commits created.
- **M5 revision completion notes (2026-12-29):**
  - Verified via `swift test --package-path Packages/WebOSClient`: **254 tests in 20 suites passed** (including `setBrightnessSendsClampedPictureSettings`).
  - `xcodebuild build` (Debug & Release) for **iPhone 17e** (`45EE4E96-9EA9-4E9D-A156-C3CC4AF3CC46`, iOS 27.0 Simulator) succeeded (`BUILD SUCCEEDED`).
  - `xcodebuild test` on **iPhone 17e** passed **28/28 tests**: `ShellPresentationTests`, `AppSettingsTests` + `AppSettingsStoreTests` (including pinned tile count/IDs clamping, deduping, tolerant decoding, and cap enforcement), `appLinksWebOSClient`, `RemoteiOSUITests` (2), and `M5FlowUITests` (6, asserting removed legacy controls, brightness left / volume right / Mute below volume, Screen Off between CH-/CH+, non-overlapping Touchpad quick strip, and 2-column Inputs/Apps grids).
  - Updated `App/Resources/Localizable.xcstrings` to **388 English keys** (validated with `xcstringstool print`).
  - Real-TV brightness command behavior (`ssap://com.webos.service.settings/setSystemSettings`), live haptics, and Liquid Glass press visuals on physical hardware remain tracked under `M7`.
- **M5 completion notes (2026-12-29, initial pass M5.1–M5.6):**
  - Verified via `swift test` in `Packages/WebOSClient`: **253 tests in 20 suites passed** (15 new tests covering `DiagnosticsSnapshot`, diagnostic codes, pairing countdown/cancel, discovery start/stop/dedupe/shutdown, certificate-pin reset, and preview state). `xcodebuild` Debug and Release simulator builds succeed with **0 compiler warnings/errors**. `xcodebuild test` on iPhone 18 Pro (iOS 27.0 Simulator) passed **27 tests**: `ShellPresentationTests` (6), `appLinksWebOSClient` (1), `AppSettingsTests` + `AppSettingsStoreTests` (12), existing `RemoteiOSUITests` (2), and `M5FlowUITests` (6). `App/Resources/Localizable.xcstrings` updated to **359 English keys** (removed obsolete placeholder keys), passes `xcstringstool print`, and `plutil -lint` passes for all `Info.plist` files.
  - `M5.1`: `RemoteTabView` implements `D-Pad | Media | 123` (selection haptic, `.isSelected` traits), D-pad + Back/Home/Inputs/Menu/Info, media transport + R/G/Y/B color keys, numeric keypad with Enter/Channel List, persistent volume slider/mute + channel rockers, and Power Off/Wake TV/Screen Off-On actions. Full connection matrix covers empty onboarding, disconnected, connecting, 60s pairing countdown (`TimelineView`), connected, amber-dot reconnecting with attempt/delay, WoL standby, and failed/error `ShellErrorCard` with Retry/Diagnostics/Edit TV. Inputs maps to the existing `.list` command; Screen Saver keeps the `Screen Off` action mapping.
  - `M5.2`: `TouchpadTabView` + `TouchpadGestureSurface` + `TouchpadAccessibilityToolbar` use a `UIViewRepresentable` UIKit bridge with one-finger pan (pointer move), tap (click), and two-finger pan (scroll) recognizers feeding `WebOSStore` pointer methods at the package's 30–60 Hz coalescing rate. Sensitivity scales deltas and inversion flips scroll `dy`; `TouchpadHapticEngine` drives move/click/release feedback. Floating quick strip (Back/Home/Mute) uses one `GlassCluster` with `glassClearOverlay`; the gesture surface exposes `.accessibilityDirectTouch(true, options: .requiresActivation)` plus an always-visible accessible toolbar (`Move` controls, Click, Back, Home) with LTR hardware axes.
  - `M5.3`: `AppsTabView` + `AppsListComponents` provide a card-surface search field (apps title/input label/id, diacritic-insensitive), connected-first inputs section, alphabetically grouped apps with letter headers while idle and a single results section while searching, foreground badges + accessibility value `Active`, launch/switch commands, refresh only on tap, soft scroll edges, `.tabBarMinimizeBehavior(.onScrollDown)`, and disconnected/empty/error/no-results states.
  - `M5.4`: `TVManagerSheet` + `TVManagerComponents` + `PairingStatusCard` + `ProfileEditorView` + `DiagnosticsView` implement profile CRUD with delete confirmation, active/connected badges, RFC1918/link-local IPv4 + port `1...65535` + optional MAC validation via `IPAddressValidator`, TLS default-port auto-switching, user-initiated Bonjour scan with stop/prefill, live 60s pairing countdown card (connecting/pairing/reconnecting/failed/connected), certificate pin reset with confirmation, and privacy-safe Diagnostics built only from `DiagnosticsSnapshot` with copy/export of `exportedText`. Pairing keys are never read, logged, displayed, or exported.
  - `M5.5`: `SettingsSheet` + `SettingsSectionViews` persist `AppSettings` through `AppSettingsStore`: System/Dark/Light appearance, five accent swatches, haptics toggle, touchpad sensitivity `0.5...2.0` + scroll inversion, default `wss://`/`ws://` transport, WoL retries `2...3` synced to `WebOSStore.wakeOnLANRetries`, Screen Off button visibility, AGPL-3.0 + privacy/Keychain notes, version from `WebOSClientModule.version`, and confirmed Reset Settings. Live appearance/accent/haptics apply through `RootShellView`.
  - `M5.6`: `HardwareLayout.swift` measures viewport height via `onGeometryChange` and sets `\.isCompactHeight` below `750pt`; all M5 screens compress spacing/glyph sizes while keeping `44pt` targets and scroll reachability. Spatial hardware clusters (D-pad, keypad, media/color keys, touchpad axes) apply `.hardwareClusterLayout()` (LTR + capped glyph Dynamic Type while retaining full VoiceOver labels), while outer chrome/lists/sheets mirror naturally in RTL. `DebugMockState` (`-mockScenario` with `-resetAppState`) plus `applyPreviewState` enable deterministic DEBUG previews/UI tests across all connection states, dark/light, compact 375×667, Increased Contrast, Reduce Transparency, Reduce Motion, AX5, and RTL.
  - M5 compliance scan: zero banned APIs (`#available`, `PreviewProvider`, `Text + Text`, `openAppWhenRun`, `ForegroundContinuableIntent`, `IntentTimelineProvider`), zero nested glass, no `client-key` secrets in feature/UI code or diagnostics output, SPDX headers present on all new/modified Swift files. Live LAN/TLS/pairing/gesture feel remains device-verification work tracked under `M7`.

### M6 — Widgets & Control Center Extensions
- [ ] `M6.1` Create shared `Controls/Intents` module (`TVAppEntity`, `OpenRemoteIntent`, `OpenTouchpadIntent`, `WakeTVIntent`, authenticated SSAP intents using `supportedModes`).
- [ ] `M6.2` Implement Personal Team execution split: Open & authenticated SSAP default to Foreground Handoff (`.foreground(.immediate)` / `.dynamic`); WoL executes in `.background` using intent-configured static IP + MAC.
- [ ] `M6.3` Build `Controls/Widgets` (`systemSmall`, `systemMedium`, `systemLarge`), `Button(intent:)`, `.fullColor`/`.accented`/`.vibrant`, `.containerBackground(for: .widget)`, `.supportedMountingStyles([.elevated, .recessed])`, `levelOfDetail`, timestamps, `.invalidatableContent()`.
- [ ] `M6.4` Build `Controls/ControlCenter` (`ControlWidget`, `ControlWidgetButton`, `AppIntentControlConfiguration`, `.promptsForUserConfiguration()`, `actionLabel`, `.disabled`, `.controlWidgetStatus`, `2–3s` timeout).
- [ ] `M6.5` Declare `NSLocalNetworkUsageDescription` in extension `Info.plist` files.
- [ ] `M6.6` Add unit tests for intent execution modes, URL/handoff routing, and WoL background payload validation.

### M7 — Real-Device Verification, Accessibility & Hardening
- [ ] `M7.1` Verify Developer Mode, device trust, and 7-day Personal Team signing workflow.
- [ ] `M7.2` Verify Local Network permission prompt (app + extension), `wss://` (3001) self-signed TLS handshake, `ws://` (3000) fallback, and TOFU cert pinning/reset.
- [ ] `M7.3` Verify on-TV pairing prompt, Keychain persistence across restarts, reconnect backoff, subscription recovery, and live volume sync from external remotes (`M1.7`).
- [ ] `M7.4` Verify touchpad pointer socket latency, coalescing feel, scroll direction, flush-before-click, `Info` button dispatch (`M3.5`), and UIKit/SwiftUI haptics.
- [ ] `M7.5` Verify unicast UDP port 9 WoL retries (including sleep/ARP-aging behavior), TV-model quirks for `turnOffScreen`/`turnOnScreen` (including `M1.9` 401 permission fix), live brightness control (including `M1.10` 404 method fix), and picture mode preset switching (`M1.8`, `M5.24`).
- [ ] `M7.6` Run full simulator & device UI/accessibility pass (VoiceOver walkthrough, Reduce Transparency, Increased Contrast, Reduce Motion, Dynamic Type AX5, RTL, compact height, Dynamic Island).

### M8 — Open-Source Release & Documentation
- [ ] `M8.1` Write user-facing `README.md` (features, LG TV prerequisites, WoL/static-IP setup, Personal Team 7-day signing notes, build instructions, AGPL-3.0 notice).
- [ ] `M8.2` Add `CONTRIBUTING.md` (English Conventional Commits, banned API rules, testing expectations) and `PRIVACY.md` (local-only, zero telemetry).
- [ ] `M8.3` Verify copyright & `SPDX-License-Identifier: AGPL-3.0-or-later` headers across all source files and confirm verbatim `LICENSE`.
- [ ] `M8.4` Run final clean-room audit (no secrets, no `client-key` samples, no unused files, zero banned APIs, zero `#available` guards).
- [ ] `M8.5` Tag initial release (`v0.1.0` / `v1.0.0`, TBD).

---

## Architecture Decision Records (ADR Log)

| ID | Decision | Rationale | Status |
| --- | --- | --- | --- |
| **ADR-001** | Target **iOS 27.0** minimum with zero `#available` checks or legacy fallbacks | Matches local `Xcode 27.0` (`27A266a`) / `Swift 6.4` / `iOS 27.0 (24A434)` toolchain and simplifies Liquid Glass & AppIntents code paths | Accepted |
| **ADR-002** | Pure Swift, SwiftUI, `@Observable`, Swift Concurrency, **zero third-party dependencies** | Eliminates supply-chain risk, keeps builds fast, aligns with native iOS 27.0 capabilities | Accepted |
| **ADR-003** | Use `URLSessionWebSocketTask` behind `WebSocketTransport` protocol | Simplifies TLS delegate handling and WebSocket ping/pong for MVP while preserving a clean seam to swap in `NWProtocolWebSocket` later | Accepted |
| **ADR-004** | **Static IP + unicast UDP port 9 Wake-on-LAN** (2–3 retries, 150–250ms); no multicast entitlement | Free Personal Teams lack `com.apple.developer.networking.multicast`; avoids unreliable broadcast/SSDP assumptions | Accepted |
| **ADR-005** | **3-tab floating Liquid Glass `TabView` (`Remote`, `Touchpad`, `Apps`)** + in-Remote `D-Pad \| Media \| 123` | Reduces tab-bar crowding and keeps thumb travel shorter compared to a 4-tab layout | Accepted |
| **ADR-006** | **Personal Team zero-App-Group split** for intents (Open & SSAP = Foreground Handoff; WoL = background) | Free Personal Teams have no App Groups or shared Keychain access group; keeps `client-key` private with paid-team `accessGroup` seam ready | Accepted |
| **ADR-007** | Enforce `AppIntent.supportedModes` (ban deprecated `openAppWhenRun` and `ForegroundContinuableIntent`) | Clean iOS 27.0 alignment and explicit background vs. foreground execution modeling | Accepted |
| **ADR-008** | License under **GNU AGPL-3.0** | Strong copyleft including network interaction disclosure; matches project open-source intent | Accepted |

---

## Risks, Blockers & Open Questions

### Active Blockers
- None (`LICENSE` resolved with canonical GNU AGPL-3.0 text from `https://www.gnu.org/licenses/agpl-3.0.txt`).

### Confirmed Decisions (from User Answers)
1. **App Name:** `RemoteiOS` (Bundle ID prefix `com.example.remoteios` and copyright holder name still editable before signing/release).
2. **Apple Account Type:** Free **Personal Team** (no App Groups, no shared Keychain, no multicast entitlement, 7-day signing expiry).
3. **MVP Priorities:** Core physical-remote functionality first (D-pad, OK, Back, Home, Input, Settings/Info, Volume/Mute, Channels, Media, Colors, Numpad, Power/WoL, Apps/Inputs); extras (Bonjour auto-discovery, optional manual `clientKey` intent override, etc.) come later.
4. **Device Family & Orientation:** **iPhone-only** (`TARGETED_DEVICE_FAMILY = 1`), portrait-first.
5. **UI Language:** **English-only** for v1.
6. **Target TV Firmware:** LG **webOS 25 (`10.3.2-34`)** (confirm static IP/DHCP reservation and Ethernet vs. Wi-Fi WoL setup during `M7`).
7. **Design & Haptics:** **Apple TV Remote–inspired** Liquid Glass layout (dark-room minimalist, clean centered clickpad/D-pad, uncluttered circular controls) with **full haptics enabled by default**.

### Remaining Open Details (Non-Blocking for `M0.6`)
- **Bundle ID prefix & AGPL-3.0 copyright holder name** (defaulting to `com.example.remoteios` until user supplies personal domain/name).
- **Physical iPhone LAN access & TV network mode** (confirm Ethernet vs. Wi-Fi and static IP/DHCP reservation before `M7`).

### Technical Risks & Testing Gaps
- **webOS < 26 real-TV testing gap:** Protocol, TLS self-signed behavior, pairing prompt, pointer socket feel, and `turnOffScreen`/`turnOnScreen` firmware quirks cannot be fully proven on simulator alone.
- **ARP cache aging for unicast WoL:** Deep TV sleep may expire router ARP entries; requires static IP + DHCP reservation / static ARP note in UI and README.
- **Control Center / Widget local network prompts:** `NSLocalNetworkUsageDescription` must be verified on real hardware for both main app and extensions.
- **M2 real-hardware verification gap:** real `SecItem*` Keychain persistence, `URLSessionWebSocketTransport` TLS/TOFU pin reset, `NWConnection` unicast WoL and `NWBrowser`/endpoint resolution are unit-tested through seams only and require device checks in `M7.2`, `M7.3`, `M7.5`, and `M7` Bonjour verification.
- **M3 pointer-socket verification gap:** `PointerMessageCodec` and `PointerInputClient` (coalescing, FIFO ordering, reconnect teardown/re-fetch) are verified through deterministic fakes and `WebOSClient` conformance; live pointer socket latency/feel, scroll direction behavior, and haptics require physical-device checks in `M7.4`.
- **M5 simulator-only verification gap:** M5 resolves the M4 preview gap with `applyPreviewState` / `DebugMockState` scenarios, so every connection state and accessibility variant is previewable and UI-testable deterministically. However live touchpad gesture feel, haptics, Bonjour discovery, pairing against a real TV, and a full VoiceOver/RTL/Dynamic Type device walkthrough still require `M7.6`. `WebOSError.shellSummary` remains privacy-safe (never includes `client-key`) but may read technically; wording can be tuned during `M7`.
- **Sandbox `simctl` access:** Simulator execution requires CoreSimulator IPC outside strict sandbox environments.

---

## Next Step

**Next step:** Complete the newly queued polish/bugfix items (`M1.11`, `M2.7`, `M4.21`–`M4.22`, `M5.39`–`M5.44`), then proceed to **Milestone `M6`** (`M6.1`–`M6.6`: Widgets & Control Center Extensions), run a full `xcodebuild` Simulator build/UI test pass in Xcode (`DEVELOPER_DIR` in CLI only has Command Line Tools), and verify hardware-dependent fixes (`M1.9` re-pairing, `M1.10` brightness fallback, `M1.11` idle keepalive, `M2.7` local network discovery) in **M7** (`M7.3`–`M7.5`).
