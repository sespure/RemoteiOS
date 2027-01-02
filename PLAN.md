# RemoteiOS — Implementation Plan

> Phased roadmap from repository initialization (M0) through open-source release (M8).
> Milestones and task IDs match 1:1 with [PROGRESS.md](PROGRESS.md).
> Target baseline: **iOS 27.0 (`24A434`)**, **Xcode 27.0 (`27A266a`)**, **Swift 6.4**, **iPhone-only**, **English-only**, **Free Personal Team**, **LG webOS 25 (`10.3.2-34`)**, **zero third-party dependencies**.
> **AI Agent Rules:** See [AGENTS.md](AGENTS.md) for all mandatory build/test, device, commit/push, and coding rules.

---

## Dependency Overview

```mermaid
flowchart LR
    M0["M0: Repo & Project Setup"] --> M1["M1: WebOSClient Core & Mock Tests"]
    M1 --> M2["M2: Transport, TLS, Keychain & WoL"]
    M1 --> M3["M3: Pointer Input Socket"]
    M2 --> M3
    M0 --> M4["M4: Design System & App Shell"]
    M2 --> M5["M5: Remote, Touchpad, Apps & TV Manager UI"]
    M3 --> M5
    M4 --> M5
    M5 --> M6["M6: Widgets & Control Center Extensions"]
    M6 --> M7["M7: Real-Device Verification & Hardening"]
    M7 --> M8["M8: Open-Source Release & Docs"]
```

---

## M0 — Repo & Project Setup

- **Goal:** Establish clean repository structure, authoritative specs, `.gitignore`, license, and base Xcode/SwiftPM project scaffolding.
- **Tasks:**
  - `M0.1` Create directory skeleton with `.gitkeep` placeholders.
  - `M0.2` Create comprehensive Swift/Xcode/macOS `.gitignore`.
  - `M0.3` Write `SPEC.md`, `PLAN.md`, and `PROGRESS.md` aligned to verified iOS 27.0 SDK findings.
  - `M0.4` Add canonical license text to `LICENSE` (originally AGPL-3.0; switched to MIT on 2027-01-01 for App Store & PR compatibility).
  - `M0.5` Confirm user clarifying answers (`RemoteiOS`, Personal Team, physical-remote-first MVP, iPhone-only, English-only, webOS 25 `10.3.2-34`, Apple TV Remote-style layout, full haptics enabled).
  - `M0.6` Create `Packages/WebOSClient/Package.swift` (`swift-tools-version: 6.4`, `.iOS(.v27)`, `.swiftLanguageMode(.v6)`) and base iPhone-only Xcode project (`TARGETED_DEVICE_FAMILY = 1`) with app, extension, and test targets.
- **Dependencies:** None.
- **Risks & Mitigations:**
  - *Sandbox network block prevents fetching `LICENSE`* → Flag as blocker in `PROGRESS.md`; never fabricate legal text.
  - *Unconfirmed bundle ID / app name* → Keep `RemoteiOS` / `com.example.remoteios` placeholders until user confirms.
- **Definition of Done:** All docs audited and consistent, `LICENSE` contains verbatim AGPL-3.0 text, empty project compiles cleanly on `Xcode 27.0` targeting `iOS 27.0`.

---

## M1 — `WebOSClient` Core Protocol & Mock Tests

- **Goal:** Build and thoroughly test the TV-free protocol, state machine, and domain models inside `Packages/WebOSClient`.
- **Tasks:**
  - `M1.1` Define core models (`TVProfile`, `WebOSError`, `RemoteCommand`, `AppInfo`, `InputInfo`, `PowerState`, `VolumeState`).
  - `M1.2` Implement `SSAPEnvelope`, `SSAPCodec`, `RegistrationPayload` (`PROMPT` + permissions manifest), and request/response correlation types.
  - `M1.3` Define protocol seams (`WebSocketTransport`, `KeychainStoring`, `WakeOnLANSender`, `TVDiscovering`, injectable clock/sleeper).
  - `M1.4` Implement `IPAddressValidator` (strict RFC1918 + link-local IPv4 validation).
  - `M1.5` Implement `ReconnectPolicy` (exponential backoff with full jitter, `0.5s`→`15s`) and `actor WebOSClient` core state machine (keepalive, `6s` command timeout, `60s` pairing timeout, re-subscribable URIs).
  - `M1.6` Write comprehensive unit tests in `Packages/WebOSClient/Tests/WebOSClientTests` covering handshake, correlation, timeouts, errors, validation, subscriptions, and jittered backoff.
  - `M1.7` Fix live volume state synchronization: ensure initial `ssap://audio/getVolume` fetch and persistent subscription immediately populate `tvState.volume` on launch/connect (instead of defaulting to `0` until changed in-app) and reflect external remote changes.
  - `M1.8` Fix & complete picture/power SSAP commands: verify `turnOffScreen`/`turnOnScreen` actually turn off/on the TV panel, wire TV brightness slider writes to `ssap://com.webos.service.settings/setSystemSettings` (`category: picture`, `settings.brightness`), and add best-effort picture mode preset switching (e.g., Standard, Cinema Mode, etc.).
  - `M1.9` Fix `Screen Off` `401 insufficient permissions` error: audit and update the SSAP registration permissions manifest (and document re-pairing if needed) so `turnOffScreen`/`turnOnScreen` are authorized on webOS 25.
  - `M1.10` Fix Brightness `404 no such service or method` error: investigate the supported webOS 25 SSAP service/method for TV brightness control (replacing the failing URI/method) or gracefully handle unsupported firmware responses.
  - `M1.11` Fix idle connection freeze/unresponsiveness: diagnose why the remote stops responding after sitting idle (recovering only after manual disconnect/reconnect) and harden keepalive, stale SSAP/pointer socket detection, and automatic reconnect/re-fetch.
  - `M1.12` Fix TV Brightness slider `401 insufficient permission` error: investigate why `ssap://settings/setSystemSettings` (switched in `M1.10`) returns `401 insufficient permission` on webOS 25, audit required registration permissions/SSAP method, and ensure re-pairing guidance or graceful handling.
  - `M1.13` Add auto-reconnect option for the previously connected TV: persist a user-toggleable **Auto-Reconnect to Last TV** preference in `AppSettings` (exposed in `Settings`) and automatically reconnect to the last connected TV on cold launch and return from background without requiring the user to tap Connect.
  - `M1.14` Silent background reconnect on foreground return: when leaving the app to the Home Screen and returning, do not display a "Reconnecting" banner/message/popup — reconnect silently in the background and reflect status changes only in the top-left TV connection pill.
  - `M1.15` Always-Ready / deep-sleep standby connection & power toggle: allow connecting to a saved TV even when it is powered off/in deep sleep (Always-Ready mode), and allow powering the TV ON and OFF while the phone remains connected.
- **Dependencies:** M0.
- **Risks & Mitigations:**
  - *Flaky timing tests* → Inject deterministic clock/sleeper seam; zero real `Task.sleep` waits in tests.
  - *SSAP payload variance across webOS < 26 firmware* → Tolerant optional decoding with unit test fixtures.
- **Definition of Done:** `swift test` / `xcodebuild test` passes all `WebOSClient` core unit tests with zero Swift 6.4 strict-concurrency warnings.
- **Completion update (2026-12-30):** Settings-write 401 errors now use a typed authorization failure and actionable UI re-pair guidance without deleting the saved key. Auto-reconnect is persisted, user-toggleable, tied to the most recently successful TV profile, and guarded against duplicate startup connects.
- **Completion update (2027-01-02):** `M1.15` per-TV `alwaysReady` persistence, Profile Editor toggle, background session preservation, and silent foreground reconnect fallback are implemented and tested; real Always-Ready/deep-sleep connect and power-off/on behavior remain hardware verification under `M7`. `M1.14` silent foreground reconnect is complete.

---

## M2 — Transport, TLS, Keychain & Wake-on-LAN

- **Goal:** Implement real LAN transport, constrained self-signed TLS trust, device-only Keychain persistence, optional Bonjour browsing, and unicast Wake-on-LAN.
- **Tasks:**
  - `M2.1` Implement `URLSessionWebSocketTransport` (`wss://` 3001 + `ws://` 3000 fallback, ping/pong keepalive).
  - `M2.2` Implement `LocalTLSDelegate` accepting self-signed certs only when host equals selected TV AND is validated private/link-local IPv4, plus optional TOFU leaf cert SHA-256 pinning.
  - `M2.3` Implement `KeychainClientKeyStore` using `SecItem*`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, and optional `accessGroup: String? = nil` seam.
  - `M2.4` Implement `UnicastWoLClient` (102-byte magic packet, `NWConnection` unicast UDP port `9`, 2–3 retries spaced `150–250ms`).
  - `M2.5` Implement optional `BonjourTVBrowser` (`NWBrowser`) behind `TVDiscovering`.
  - `M2.6` Implement `TVProfileStore` and unit tests covering magic packet bytes, Keychain wrapper contract, and TLS host/IP guard logic.
  - `M2.7` Fix `Scan Local Network` TV discovery: diagnose and fix why Bonjour/local network scanning fails to discover the LG webOS TV (service type, endpoint resolution, timeout, and error feedback).
  - `M2.8` Fix `Scan Local Network` still failing to discover TVs (follow-up to `M2.7`): inspect live Bonjour/service advertisements from the LG webOS 25 TV, `Info.plist` `NSBonjourServices` entries, Local Network permission state, and endpoint resolution/timeout handling so scanning reliably finds TVs.
- **Dependencies:** M1.
- **Risks & Mitigations:**
  - *TLS delegate accidentally trusting non-LAN hosts* → Exhaustive unit tests for public IP/hostname rejection.
  - *ARP cache drop during WoL* → Document static IP + DHCP reservation/static ARP workaround and wired Ethernet preference.
- **Definition of Done:** All transport, TLS rule, Keychain seam, and WoL unit tests pass; no `client-key` appears in any log/error string.
- **Completion update (2026-12-30):** Bonjour discovery now aggregates all service-browser states instead of ending on one failed service, bounds resolver timeout/cancellation, and guides users to Local Network privacy settings. Unit tests cover the aggregation and timeout behavior; live TV advertisements remain unverified until M7.

---

## M3 — Pointer Input Socket

- **Goal:** Implement low-latency touchpad input over LG webOS's secondary plain-text pointer socket.
- **Tasks:**
  - `M3.1` Implement `PointerMessageCodec` for plain-text `key:value\n...\n\n` frames (`move`, `click`, `scroll`, `button`).
  - `M3.2` Implement `actor PointerInputClient` with 30–60 Hz `move` delta coalescing.
  - `M3.3` Enforce flush-before-`click`/`button` ordering and automatic socket re-fetch on SSAP reconnect.
  - `M3.4` Write unit tests verifying message formatting, coalescing rate/accumulation, ordering guarantees, and reconnect teardown.
  - `M3.5` Fix `Info` button (`i` in circle — 5th button in the Remote navigation row): verify pointer button name mapping and dispatch over `PointerInputClient` (with SSAP fallback if required on webOS 25).
  - `M3.6` Fix intermittent D-Pad, `Home`, and `Back` unresponsiveness: investigate and fix why pointer-socket navigation buttons stop interacting with the TV while SSAP commands (Volume, app switching) continue working normally.
- **Dependencies:** M1, M2.
- **Risks & Mitigations:**
  - *Dropped or reordered taps during rapid swipe* → Dedicated flush path prior to emitting `click` or `button` events.
  - *Stale socket after TV sleep* → Invalidate pointer socket on primary disconnect and lazily re-fetch on reconnect.
- **Definition of Done:** All pointer codec, coalescing, and ordering tests pass cleanly under Swift 6.4 strict concurrency.
- **Completion update (2027-01-02):** `M3.6` implementation landed in `802687e`: `PointerInputClient` runs an idle pointer-socket ping watchdog (default `10s` interval, `5s` timeout), postpones on outbound activity, invalidates on failure/timeout, and performs one automatic reconnect with fresh-path/observation handling; deterministic tests cover scheduling, postponement, failure/timeout recovery, fresh paths, dropped pending moves, no reconnect loops, stop/disconnect cancellation, and FIFO/coalescing preservation (**281 package tests / 20 suites passed**). Real-TV idle-stall recovery remains hardware verification under `M7.4`.

---

## M4 — Design System & App Shell

- **Goal:** Build the Liquid Glass design system, `@Observable @MainActor WebOSStore`, 3-tab shell, accessibility modifiers, and String Catalogs foundation.
- **Tasks:**
  - `M4.1` Create `App/DesignSystem` tokens (backdrop gradients, neutral + 4 optional accents, glass tokens, semantic colors, typography, `4pt` spacing, `ConcentricRectangle`, `44×44pt` hit target helpers).
  - `M4.2` Implement accessibility fallbacks (`accessibilityReduceTransparency` opaque + `1pt` border + `.glassEffect(.identity)`, increased contrast, reduce motion).
  - `M4.3` Implement `.sensoryFeedback` helpers and UIKit high-frequency touchpad haptic wrapper.
  - `M4.4` Implement `@Observable @MainActor WebOSStore` bridging `WebOSClient`, `PointerInputClient`, `TVProfileStore`, and app foreground/background lifecycle.
  - `M4.5` Build 3-tab floating Liquid Glass `TabView` (`Remote`, `Touchpad`, `Apps`), `.tabBarMinimizeBehavior` rules, modal sheets, and `NSLocalNetworkUsageDescription` + `NSAllowsLocalNetworking` in `Info.plist`.
  - `M4.6` Set up base English String Catalogs (`.xcstrings`) and verify `#Preview` builds across light/dark and key device sizes.
  - `M4.7` Fix button press gradient/paint-spill feedback: render the same-color gradient cleanly on regular taps (not only on long-press) and fix buggy rendering/artifacting.
  - `M4.8` Fix segmented control (`D-Pad | Media | 123`) drag behavior: keep tab text labels stationary while only the Liquid Glass indicator moves when pressed and dragged sideways.
  - `M4.9` Rework top header controls: change the top-left connected TV button to open a quick-switch dropdown menu first (with a bottom action opening detailed TV Manager settings), and fix the Settings button so it responds to a normal tap instead of requiring a long-press.
  - `M4.10` Refine Settings sheet layout & surfaces: disable unintended horizontal (left/right) scrolling and replace section block fills with more cohesive, restrained, tasteful surfaces.
  - `M4.11` Segmented control (`D-Pad | Media | 123`) Liquid Glass state: keep the neutral gray pill while untouched/at rest, and transition to true Liquid Glass when pressed or dragged.
  - `M4.12` Top-left TV switcher morph transition: morph/expand the TV selector button smoothly into the quick-switch menu (and collapse back) instead of popping a separate menu overlay on top of the button.
  - `M4.13` Header bar blur treatment: remove solid/tinted backing surfaces under the Power, Settings, and TV selector buttons and replace them with the same blur material used in Settings.
  - `M4.14` Hardcoded color audit: scan the codebase for any hardcoded colors and replace them with adaptive semantic/theme tokens.
  - `M4.15` Remove button press glow everywhere (temporary): disable/remove the press glow and paint-spill effect across all buttons for now.
  - `M4.16` Persistent bottom error pill banner: present errors as a floating pill positioned above the tab bar at the bottom of the screen; do not auto-dismiss — dismiss only when swiped away by the user.
  - `M4.17` Restore Liquid Glass on header controls & pop-out menu: restore true Liquid Glass material on the Power button, Settings button, and the header pop-out menu (superseding the `M4.13` blur-only backing where Liquid Glass disappeared).
  - `M4.18` Native SwiftUI morphing TV switcher pop-up: replace the iOS 18–style expanding menu on the TV name / `Connected` button (which currently pushes down the interface below it) with a native SwiftUI pop-up/menu overlay using default smooth animation that morphs/flows directly out of the button into the option selection panel without shifting underlying layout (refining `M4.12`).
  - `M4.19` Native SwiftUI segmented control (`D-Pad | Media | 123`) Liquid Glass: replace the custom iOS 18–style segmented control (which shows no glass on press/drag) with Apple's default native SwiftUI segmented `Picker` / control using the same default gray fill as Settings surfaces at rest, so true Liquid Glass automatically appears when pressed and dragged (matching the native tab bar behavior) and returns to that Settings-matching gray resting fill when untouched or released (refining `M4.8`, `M4.11`).
  - `M4.20` Swap top-right Power and Settings buttons: swap the positions of the Power/Wake button and the Settings button in the top-right header cluster.
  - `M4.21` Fix TV switcher button-to-menu morph transition: keep the Liquid Glass morph animation when tapping the `Living Room / Connected` button, but hide/morph the source button itself so it smoothly **becomes** the pop-up menu instead of remaining visible behind it (refining `M4.18`).
  - `M4.22` Unify message, empty-state, and info block fills with Settings: update the `No TV configured` card (`Add your LG webOS TV in TV Manager to get started`) and all similar message/status/info blocks across the app to share the exact same grouped surface fill as `Settings` for a unified color palette.
  - `M4.23` Investigate and fix iPhone crash/respring during active app use: diagnose why the phone unexpectedly exited showing a small loading spinner (SpringBoard respring / watchdog hang / excessive memory or Liquid Glass compositing load) and eliminate the root cause.
  - `M4.24` Tighten `Settings` header alignment and grouped card padding: align the `Settings` title horizontally opposite the `Done` button and shift `Appearance` and subsequent sections upward (keeping existing scroll behavior unchanged); reduce excessive empty vertical padding inside the `Haptics` card and all similar grouped section cards/cells across `Settings` (and matching grouped surfaces) so text sits higher.
  - `M4.25` Frosted Liquid Glass backing under header controls (TV indicator, Power button, Settings button; also referenced from Add Apps/Add TV notes): replace the plain backing surface with a translucent semi-frosted Liquid Glass material matching Apple's iOS Settings style. *(Closed as superseded by `M4.28`.)*
  - `M4.26` Increase glass translucency on D-Pad buttons and vertical sliders: refine primary D-Pad buttons and both vertical sliders (Volume and Brightness) so they read as genuinely glassy/translucent Liquid Glass rather than dense matte material in both light and dark themes (even when iOS Liquid Glass transparency is maximized).
  - `M4.27` Remove duplicate `Appearance` label inside the `Appearance` grouped card in `Settings`: keep the outer section header above the card and remove the redundant inner `Text("Appearance")` label above the segmented picker.
  - `M4.28` Revert frosted backing under the `Remote` header controls (`ca62b79`): remove the `.ultraThinMaterial` rounded-rectangle backing behind the TV pill, Settings button, and Power button so the header buttons float cleanly over the solid backdrop.
  - `M4.29` Rename the inner `Haptics` toggle label inside the `Haptics` section in `Settings` to `In-App Haptics` so the word `Haptics` is not duplicated.
  - `M4.30` Ensure 100% of glass surfaces use native Liquid Glass responsive to the iOS system Liquid Glass setting (Tinted ↔ Clear): replace the final two legacy `.ultraThinMaterial` usages (`RemoteVerticalSlider` track and `ShellErrorPillBanner`) with `.remoteGlass(...)`.
- **Dependencies:** M0.
- **Risks & Mitigations:**
  - *Nested `.glassEffect` visual artifacts* → Enforce single `GlassEffectContainer(spacing:)` per cluster and semantic fills on static cards.
  - *Dynamic Island clipping* → Use `EnvironmentValues.isDynamicIslandLimitedInWidth` on top toolbar pills.
- **Definition of Done:** App shell runs on iOS 27.0 simulator with placeholder/mock state, zero nested glass, zero banned APIs, and clean dark/light rendering.
- **Completion update (2026-12-30):** Static audit of the reported respring paths found no provable device-level root cause without crash logs. Removed dead press-flash task state, kept Touchpad connection animation out of Canvas layout, and corrected Remote deck overflow; physical-device recurrence/profiling remains a M7 check.

---

## M5 — Remote, Touchpad, Apps & TV Manager UI

- **Goal:** Deliver all MVP screens connected to `WebOSStore` with full connection-state handling and accessibility.
- **Tasks:**
  - `M5.1` Build Apple TV Remote–style `Remote` screen with `D-Pad | Media | 123` segmented mode, color buttons, persistent volume/slider/mute + channel rockers, and Power/WoL + Screen Off/On actions. *(Revised by `M5.7`–`M5.9`, `M5.12`–`M5.16`; segmented selector and Media mode removed by `M5.67`–`M5.69`.)*
  - `M5.2` Build `Touchpad` screen with drag/tap/two-finger scroll gestures, 30–60 Hz bridge, `glassClearOverlay` quick bar, and VoiceOver direct-interaction + accessible toolbar fallback. *(Revised by `M5.10`, `M5.16`, `M5.17`.)*
  - `M5.3` Build `Apps` screen (installed apps & HDMI inputs list, foreground badge, soft scroll edges, `.tabBarMinimizeBehavior(.onScrollDown)`). *(Revised by `M5.11`, `M5.18`.)*
  - `M5.4` Build `TVManager` sheets (profiles CRUD, RFC1918 IP validation, optional Bonjour scan, pairing countdown flow, privacy-safe Diagnostics excluding `client-key`).
  - `M5.5` Build `Settings` sheet (appearance, accent, haptics, touchpad tuning, default `wss://`/`ws://`, WoL retries, Screen-Off visibility, MIT license & privacy info). *(Extended by `M5.12` with pinned tile count/selection.)*
  - `M5.6` Implement compact-height (`< 750pt`) iPhone portrait layout safeguards and baseline LTR hardware-cluster ergonomics (additional languages / RTL deferred past v1).
  - `M5.7` Remote layout revision: remove the in-tab "Remote" title and duplicate TV Manager button; remove the TV name/IP/status summary card; replace it with a 2-column pinned app tile grid (4 or 6 pins selectable, with an app picker); remove bottom Power Off and Disconnect actions; move Screen Off/On between the Channel Up/Down buttons; remove 1-step Volume Up/Down buttons.
  - `M5.8` Physical-remote controls & press feedback: circular D-pad ring with four arrow segments and a large inset central OK filling the interior with a small separation margin (small outer ring margins); vertical TV brightness slider left of main controls and vertical volume slider right with a single Mute button directly beneath it; accent-tinted main controls retain Liquid Glass; pressing an accent-tinted control reveals a same-color gradient.
  - `M5.9` Solid adaptive backdrop: pure black in dark mode / pure white in light mode on every tab and sheet (no gradient or glow); accent color restricted to selected accent-bearing controls, never the backdrop.
  - `M5.10` Touchpad revision: move the Back/Home/Mute quick-action strip off the gesture surface into its own non-overlapping lane; solid black/white touchpad surface fill with Freeform-style dot-grid texture.
  - `M5.11` Apps revision: replace list rows with a 2-column tile grid (2 per row) for apps and inputs; Liquid Glass search field.
  - `M5.12` Protocol, settings, localization & verification: best-effort TV brightness command (`ssap://com.webos.service.settings/setSystemSettings`, unit tested), pinned tile count 4/6 + pinned app ID persistence with tolerant decoding, updated `Localizable.xcstrings`, updated unit/UI tests, and verify builds/tests on **iPhone 17e** (`45EE4E96-9EA9-4E9D-A156-C3CC4AF3CC46`, iOS 27.0 Simulator).
  - `M5.13` D-Pad geometry, press isolation & color-button paint spill: remove corner rounding on `DPadArcSegmentShape` arrow edges; isolate glass press feedback so pressing one main button illuminates **only that button** (not the whole `GlassCluster`); upgrade press/long-press feedback on color-bearing buttons to show a soft same-color paint-spill blot underneath (~`1.5×` button size, adapted conditionally by placement and role; respects Reduce Transparency / Reduce Motion).
  - `M5.14` Remote deck sizing, Screen Off accent toggle & full-width rows: enlarge main control deck (circular D-pad and vertical Brightness/Volume sliders) slightly; expand the 5 navigation buttons (`Back`, `Home`, `Inputs`, `Menu`, `Info`) and the 4 color buttons (`Red`, `Green`, `Yellow`, `Blue`) to fill the full width of their respective rows without large side margins; change `Screen Off` button to neutral clear glass (`.glassControl`) when the screen is active and tint it with the app's **active accent color** (`.glassPrimary`, not yellow/orange standby color) only when the screen is off.
  - `M5.15` `Media` & `123` layout rework: resize `123` keypad buttons and flanking Brightness/Volume sliders proportionally to match the updated D-pad size; redesign `Media` mode center cluster to match the updated D-pad footprint — remove separate `Pause` button, place a large central **Play/Pause toggle** button, flank it left/right with `Rewind` and `Fast-Forward`, and place square controls above and below (confirm exact top-slot action alongside `Stop` before coding); track playback toggle state over SSAP `.play`/`.pause`. *(Superseded by `M5.67`–`M5.69`: Media mode removed; numeric keypad now lives in a corner popover.)*
  - `M5.16` Mute icon & toggle fix (`Remote` + `Touchpad`): set the Mute button icon to **`speaker.slash.fill`** on both the Remote tab (below the Volume slider) and the Touchpad quick-action strip (`Back`, `Home`, `Mute`); fix toggle behavior on both buttons so presses reliably alternate mute/unmute instead of only muting when live `tvState.volume?.isMuted` is missing or stale.
  - `M5.17` Touchpad expansion & Accessible Controls removal: remove the `"Accessible Controls"` header text and all 7 buttons (`TouchpadAccessibilityToolbar`) from the Touchpad tab; expand `TouchpadGestureSurface` so the touchpad fills almost the entire tab area while keeping the `Back / Home / Mute` quick-action strip in its own non-overlapping lane.
  - `M5.18` Apps tab icons & polish verification: load and display actual app icons from `AppInfo.iconURL` in `AppsAppTile` (with LAN/self-signed TLS handling for TV-hosted icons and `app.fill` SF Symbol fallback); add/update unit and UI tests for mute/play-pause toggles, icon loading, and updated layouts, and re-verify on iOS 27.0 Simulator.
  - `M5.19` Touchpad hint cleanup: remove the `Drag to move • Tap to click • Two-finger drag to scroll` caption text from the Touchpad tab.
  - `M5.20` Apps tab glass cards & centering: style app cards in the Apps tab with non-nested Liquid Glass surfaces and center both icons and text inside each card.
  - `M5.21` Remote pinned & active app icons: fix pinned app tiles showing a square placeholder instead of the app icon, and ensure the active app displays its actual logo instead of the default fallback icon (reuse `TVAppIconLoader` / `AppInfo.iconURL`).
  - `M5.22` Remote pinned-apps cleanup: remove the `Pinned Apps` label and `Edit` button from the Remote tab and move pinned-app configuration into the Settings sheet.
  - `M5.23` Remote `D-Pad` & `123` geometry fixes: increase `D-Pad` vertical height to eliminate empty space underneath, isolate `D-Pad` segments so pressing highlights only the tapped segment (not the whole `D-Pad` as a single element), and fix overlapping numeric buttons in the `123` keypad. *(`123` mode later replaced by corner numeric keypad popover in `M5.67`–`M5.69`.)*
  - `M5.24` Remote navigation row & Picture Mode menu: slightly enlarge icons in the 5-button navigation row (`Back`, `Home`, `Inputs`, `Menu`, `Info`), and add a popup/dropdown menu button directly beneath the vertical Brightness slider for switching TV picture presets (Cinema Mode, Standard, etc.).
  - `M5.25` Apps card long-press artifact fix: eliminate the visual artifact appearing on Liquid Glass app cards when pressed and held.
  - `M5.26` Remote non-scrollable fixed screen: disable scrolling on the `Remote` tab so it behaves as a single fixed, cohesive screen.
  - `M5.27` Settings grouped section surfaces: style the backing behind Settings sections/rows like iOS Settings — gray in dark mode and white in light mode depending on the active theme.
  - `M5.28` Light-theme slider rendering fix: fix the broken appearance of the vertical Volume and Brightness sliders when the app is in light theme.
  - `M5.29` Screen-edge button inset spacing: nudge edge-adjacent buttons slightly inward so they never touch or clip past the screen edges, leaving visible breathing room.
  - `M5.30` `123` tab vertical stretch: stretch all elements in the `123` mode downward to eliminate empty space below. *(Superseded by `M5.67`–`M5.69`: `123` mode replaced by corner numeric keypad popover.)*
  - `M5.31` Live Settings sheet theme update: ensure manually switching the theme inside Settings immediately updates the open Settings sheet itself without requiring close/reopen.
  - `M5.32` Pinned apps fixed to 4: remove the option to add 6 pinned apps and all related UI/settings/code, leaving only the default 4 pinned apps.
  - `M5.33` `D-Pad` vertical stretch: stretch the `D-Pad` downward so no empty space remains below it.
  - `M5.34` Slider drag/readout overlap fix: fix both Volume and Brightness sliders so holding and dragging the control never overlaps the numeric value readout.
  - `M5.35` Slider icon placement: move the icons inside the Volume and Brightness sliders to the top portion of each slider.
  - `M5.36` Media tab Green & Blue button fills: fix missing fills on the Green and Blue circular color buttons in `Media` mode so each button is filled with its matching circle color.
  - `M5.37` Restore missing Volume slider: fix the layout/visibility regression causing the vertical Volume slider to disappear completely from the Remote screen.
  - `M5.38` Apps tab header cleanup: remove the `Apps` title and the `Installed apps and HDMI inputs reported by the active TV.` subtitle text from the Apps tab.
  - `M5.39` Restore Liquid Glass press effect on D-Pad arrow segments: ensure all four directional D-Pad arrows show the same Liquid Glass press/hold feedback as the central `OK` button.
  - `M5.40` Restore Liquid Glass press/hold effect on Apps cards: ensure pressing and holding an app card on the `Apps` tab displays proper Liquid Glass feedback and responds as expected (without reintroducing visual artifacts from `M5.25`).
  - `M5.41` Smooth Liquid Glass animation on Touchpad `Mute` button: refine the `Touchpad` tab `Mute` button so its Liquid Glass appearance and press/toggle transition animation are smooth and visually consistent.
  - `M5.42` Unify `TV Manager` option fills with `Settings`: match section and option row fills in `TV Manager` to the grouped surface colors used in `Settings`.
  - `M5.43` Clean up Add TV screen header and fills: remove the redundant Back arrow button (keeping only `Cancel`) when adding a TV, and match its option/section fills to `Settings`.
  - `M5.44` Unify `Diagnostics` colors with `Settings`: align background, section, and option fills in the `Diagnostics` view with the grouped surface colors used in `Settings`.
  - `M5.45` Fix pinned app tiles and `Apps` tab list disappearing/corrupting after sleep or relaunch: preserve cached app metadata (icons and display names) across sleep, backgrounding, and cold relaunch so pinned tiles never lose icons or show incorrect names, and keep the `Apps` tab populated while automatically refreshing apps/inputs without requiring manual Refresh.
  - `M5.46` Fix `Touchpad` quick-action strip (`Back`, `Home`, `Mute`) flicker on tab switch: eliminate the transient incorrect layout and flickering that occurs when navigating to the `Touchpad` tab.
  - `M5.47` Smooth out `Mute` / `Unmute` toggle animation: refine the press and state-transition animation on the `Mute` / `Unmute` button so it transitions smoothly without awkward visual jumps (refining `M5.41`).
  - `M5.48` Match D-Pad arrow press glint/highlight effect to `OK` button: add the same glint/highlight press effect present on the central `OK` button to all four directional D-Pad arrow segments (refining `M5.39`).
  - `M5.49` Reposition `Back` button in `D-Pad` mode and stretch remaining 4 nav buttons: move `Back` to sit in the corner to the right of the Picture Mode button directly underneath the Brightness slider, and stretch the remaining 4 navigation buttons (`Home`, `Inputs`, `Menu`, `Info`) across the full width of the row.
  - `M5.50` Split vertical Volume slider into two visual halves with 1-step tap zones: visually divide the Volume slider into upper and lower halves; tapping below the midpoint decrements volume by `1`, and tapping above the midpoint increments volume by `1`. Center the existing speaker icon (`speaker.wave.2.fill`) in the upper half and the single-wave speaker icon (`speaker.wave.1.fill`) in the lower half.
  - `M5.51` Reposition `Home` button on `Remote` tab: move the `Home` (house) button to sit horizontally parallel to `Back`, immediately to the left of the `Mute` button, and keep the remaining 3 navigation buttons (`Inputs`, `Menu`, `Info`) cleanly distributed across their row.
  - `M5.52` Fix Liquid Glass long-press animation on `Apps` tab tiles: replace the opacity-only press treatment with genuine Liquid Glass press/hold animation, preferring a standard native SwiftUI interactive Liquid Glass component (or building a custom Liquid Glass animation if the standard component is unsuitable).
  - `M5.53` Add `Settings` option to swap Volume & Brightness slider columns (with attached buttons): add a persisted user-toggleable setting allowing the left and right control groups to swap sides — **Brightness group** (Brightness slider + Picture Mode preset + `Back`) and **Volume group** (Volume slider + `Mute` + `Home`) move together as paired units. Default: Brightness group on the left, Volume group on the right; swapped: Volume group on the left, Brightness group on the right.
  - `M5.54` Channel row label cleanup: display only the `Channel` label between the Channel Up/Down buttons and remove the horizontal dash/line (`—`) underneath it.
  - `M5.55` Pinned Apps picker duplicate-button cleanup: remove the duplicate left-side square checkbox on each row and keep only the right-side action button (`+` when unpinned, checkmark when pinned, and `-` at the top in the pinned list to remove).
  - `M5.56` `Media` tab track-skip binding: bind Rewind/Previous and Fast-Forward/Next to media track-change/playback events instead of D-pad Left/Right so they skip tracks in apps like Apple Music instead of scrubbing lyrics/subtitles. *(Closed as superseded by `M5.67`: Media UI removed; no verified previous/next-track SSAP URI exists.)*
  - `M5.57` `Media` tab layout cleanup: remove the square `Stop` button (keep only the large central Play/Pause toggle) and remove the top Settings/Menu button above Play/Pause; keep only Rewind, Fast-Forward, and Play/Pause in the central cluster, with `Back` positioned opposite `Home` (matching D-pad), plus `Mute` and Picture Mode preset.
  - `M5.58` `123` tab overlap fix & `Home` removal: fix the `Home` button overlapping `Enter` by removing `Home` from the `123` tab so only `Mute` and the Picture Mode preset remain.
  - `M5.59` Volume slider thumb/handle always visible: keep the horizontal drag-indicator bar/thumb visible on launch and even when volume is adjusted only via single-step taps/buttons (not only after dragging vertically).
  - `M5.60` `Apps` tab active card cleanup: remove the `▶ Active` pill/badge/label from active app cards and indicate the active foreground app solely by highlighting the card with the active accent color.
  - `M5.61` Restore native interactive Liquid Glass press/hold/drag effect on `Apps` tab tiles: switch `AppsInputTile` and `AppsAppTile` back to `.buttonStyle(.glass(...))` (from `6d530ce`) so genuine interactive Liquid Glass returns on press/hold/drag, while keeping the `▶ Active` badge/text removed and preserving the active accent border highlight.
  - `M5.62` Fix disappearing D-Pad Up/Down outer borders in light mode: preserve the translucent glass appearance while ensuring all four D-Pad arrow segments and the center `OK` button keep a crisp, visible hairline border against pure white backdrops in light mode.
  - `M5.63` Fix `Home` and `Mute` button spacing (remove metaball merging): decouple `Home` and `Mute` from `GlassCluster` in `volumeColumn` to match `brightnessColumn`, giving `Home` and `Mute` the exact same separation as `Back` and Picture Mode without merging into a figure-8 blob. *(Refined/superseded by `M5.65`.)*
  - `M5.64` Restore dimensional Liquid Glass volume on active `Apps` tab cards: replace the flat-looking active tint/uniform border with lighter translucent tinted native glass, a subtle diagonal specular sheen/rim gradient, and soft ambient elevation shadow in both dark and light modes (keeping `Active` badge removed). *(Closed as superseded by `M5.66`.)*
  - `M5.65` Enable Liquid Glass sticky press/drag merging on `Remote` corner button pairs: wrap `Picture Mode` + `Back` and `Mute` + `Home` each in their own `GlassCluster(spacing: 2)` (strictly under the `4pt` resting gap) so they remain crisp separate circles at rest and smoothly stick/merge when pressed and dragged toward each other instead of passing underneath.
  - `M5.66` Replace fake outer overlays on `Apps` tab tiles with pure native Liquid Glass: remove the outer diagonal sheen, directional stroke, and drop shadow added in `M5.64` (which stayed pinned behind during drag and looked artificial), letting native `.buttonStyle(.glass(theme.glass(token)))` own the entire tile surface so it moves, morphs, and responds directly to the system Liquid Glass Tinted ↔ Clear setting.
  - `M5.67` Remove the `Media` tab/mode from the `Remote` tab — completed: segmented selector and Media cluster removed; D-pad deck is persistent and `Home`/`Back` remain always visible.
  - `M5.68` Consolidate the four color keys (Red, Green, Yellow, Blue) into a single button placed slightly to the left of the Volume slider, occupying the top-right empty corner space of the `Remote` control deck — completed: `remote.colorMenu` 44×44 glass button with 2×2 swatch glyph and native Red/Green/Yellow/Blue menu, swap-aware with the Volume group.
  - `M5.69` Replace the `123` tab with a dedicated button placed near the Brightness slider (mirroring the color-keys button). Exact tap presentation decided during implementation — completed: `remote.numericKeypadButton` opens an anchored compact popover with close button, `0–9`, Channel List, and Enter (`44×44pt` targets, LTR keypad, existing digit/list/enter identifiers preserved); swap-aware with the Brightness group.
- **Backlog execution status (2027-01-02):** All software-actionable pre-M7 tasks are closed. `M1.14`, `M4.27`–`M4.30`, `M5.54`–`M5.55`, `M5.57`–`M5.69` are implemented/verified with supersession notes for `M4.25`, `M5.56`, `M5.63`, and `M5.64`. `M1.15` real deep-sleep/power behavior and `M3.6` real-TV idle pointer recovery remain hardware verification under `M7`.
- **Dependencies:** M2, M3, M4.
- **Risks & Mitigations:**
  - *Dynamic Type clipping compact deck* → Cap compact hardware button glyphs while keeping lists/sheets scalable to AX5 and full VoiceOver labels.
  - *Accidental `client-key` leak in diagnostics* → Dedicated redacted `DiagnosticsSnapshot` struct with unit test asserting redaction.
  - *Brightness command firmware variance* → Best-effort mapping documented as model-dependent; simulator tests verify payload/correlation only, real-TV check deferred to `M7.5`.
  - *Pinned app IDs referencing removed apps* → Tolerant selection reconciliation: keep IDs in settings, display only apps present in current `TVState`, fill remaining slots with a pin action.
  - *TV-hosted app icon URLs failing TLS or unreachable off-LAN* → Reuse RFC1918/link-local TLS trust rules for icon fetches with caching and graceful `app.fill` fallback.
  - *VoiceOver discoverability after removing Touchpad "Accessible Controls"* → Preserve direct-interaction touch support and quick-action strip (`Back`, `Home`, `Mute`) on Touchpad; document Remote `D-Pad` tab for directional button fallback.
  - *Paint-spill bloom clipping or bleeding over neighbors* → Scale ~`1.5×` conditionally per button placement/role and render strictly behind the pressed button layer.
  - *Media top/bottom square control ambiguity* → Confirm exact command assigned to the top square slot (alongside bottom `Stop`) before implementing `M5.15`.
- **Definition of Done:** Complete end-to-end mocked workflow works on iPhone 17e (iOS 27.0 Simulator) across all connection states, light/dark, Dynamic Type, VoiceOver, and RTL, including the `M5.7`–`M5.18` revision and polish items.
- **Completion update (2026-12-30):** Added per-TV persisted app/input metadata, cache-safe automatic refresh after connect/reconnect, disk-backed TV icon images, stable Touchpad quick-action geometry, animated mute-state transitions, clipped D-pad glints, and the repositioned Back/four-button navigation layout. Icon, LAN and visual feel still need device review.

---

## M6 — Widgets & Control Center Extensions

- **Goal:** Add Home Screen widgets and Control Center controls honoring free Personal Team boundaries.
- **Tasks:**
  - `M6.1` Create shared `Controls/Intents` module (`TVAppEntity`, `OpenRemoteIntent`, `OpenTouchpadIntent`, `WakeTVIntent`, authenticated SSAP intents using `supportedModes`).
  - `M6.2` Implement Personal Team execution split: Open & authenticated SSAP default to Foreground Handoff (`.foreground(.immediate)` / `.dynamic`); WoL executes in `.background` using intent-configured static IP + MAC.
  - `M6.3` Build `Controls/Widgets` (`systemSmall`, `systemMedium`, `systemLarge`), `Button(intent:)`, `.fullColor`/`.accented`/`.vibrant`, `.containerBackground(for: .widget)`, `.supportedMountingStyles([.elevated, .recessed])`, `levelOfDetail`, timestamps, `.invalidatableContent()`.
  - `M6.4` Build `Controls/ControlCenter` (`ControlWidget`, `ControlWidgetButton`, `AppIntentControlConfiguration`, `.promptsForUserConfiguration()`, `actionLabel`, `.disabled`, `.controlWidgetStatus`, `2–3s` timeout).
  - `M6.5` Declare `NSLocalNetworkUsageDescription` in extension `Info.plist` files.
  - `M6.6` Add unit tests for intent execution modes, URL/handoff routing, and WoL background payload validation.
- **Dependencies:** M5.
- **Risks & Mitigations:**
  - *Extension hanging Control Center* → Enforce strict `2–3s` UDP/network timeout.
  - *Missing `NSLocalNetworkUsageDescription` in extension* → Verify explicitly in build checklist and audit.
- **Definition of Done:** Widgets and Control Center controls compile and render on simulator, hand off cleanly to main app tabs/actions, and expose zero App Group dependencies.
- **Completion notes (2026-12-30):** Added the shared AppIntents sources to the app and widget extension targets, `AppHandoffRoute` URL parser/allow-list, `remoteios` scheme declaration, intent mode and WoL payload tests, three widget families, and a configured Wake TV Control Center control. Authenticated controls hand off to the app; only validated unicast WoL runs in the extension. Full simulator build succeeds; package tests pass (264 tests); Xcode unit tests pass 27 tests and UI tests pass 8 tests on iPhone 17e (iOS 27.0 Simulator). Real LAN/handoff UX and TV behavior remain M7 hardware checks.

---

## M7 — Real-Device Verification, Accessibility & Hardening

- **Goal:** Validate every LAN, TLS, TV, haptic, extension, and accessibility behavior on a physical iPhone with a real LG webOS TV (< 26).
- **Tasks:**
  - `M7.1` Verify Developer Mode, device trust, and 7-day Personal Team signing workflow.
  - `M7.2` Verify Local Network permission prompt (app + extension), `wss://` (3001) self-signed TLS handshake, `ws://` (3000) fallback, and TOFU cert pinning/reset.
  - `M7.3` Verify on-TV pairing prompt, Keychain persistence across restarts, reconnect backoff, subscription recovery, and live volume sync when changed from an external remote (`M1.7`).
  - `M7.4` Verify touchpad pointer socket latency, coalescing feel, scroll direction, flush-before-click, `Info` button dispatch (`M3.5`), and UIKit/SwiftUI haptics.
  - `M7.5` Verify unicast UDP port 9 WoL retries (including sleep/ARP-aging behavior), TV-model quirks for `turnOffScreen`/`turnOnScreen` (including `M1.9` 401 permission fix), live TV brightness control (including `M1.10` 404 method fix), and picture mode preset switching (`M1.8`, `M5.24`).
  - `M7.6` Run full simulator & device UI/accessibility pass (VoiceOver walkthrough, Reduce Transparency, Increased Contrast, Reduce Motion, Dynamic Type AX5, RTL, compact height, Dynamic Island).
  - `M7.7` Audit and rewrite slow/flaky simulator `xcodebuild` tests: inspect the Xcode project's simulator test suite (distinct from `swift test` in `Packages/WebOSClient`), identify what causes long runtimes, hangs, bugs, or intermittent failures, and rewrite the tests so they run quickly and reliably.
- **Dependencies:** M6.
- **Risks & Mitigations:**
  - *Physical-device verification constrained (simulator-only builds; partial real-TV pass only)* → Track remaining physical-iPhone and paired-app TV checks explicitly in `PROGRESS.md` and `docs/M7_DEVICE_VERIFICATION.md`; never claim physical-device M7 completion until executed.
- **Definition of Done:** Every item in the `SPEC.md` Acceptance Criteria checklist passes on simulator and physical hardware (or any deferred firmware check is explicitly documented).
- **Progress update (2026-12-31):** `M7.7` complete — `RemoteiOSUITests` and `M5FlowUITests` rewritten for low-latency polling and fewer redundant waits/fallbacks; 8/8 UI tests passed on two consecutive iPhone 17e runs (162.9 s, then 210.8 s test session; baseline 266 s, longest test 47 s → 29 s). `M7.6` simulator portion complete — added DEBUG `-a11y*` overrides and `AccessibilityPassUITests` (11 tests covering VoiceOver semantics/hit targets, `performAccessibilityAudit`, Reduce Transparency, Increased Contrast, Reduce Motion, Dynamic Type AX5, RTL with LTR hardware clusters, compact height, and Dynamic Island); 11/11 passed on iPhone 17e (342.9 s) and iPhone 18 Pro (346.9 s). Fixed AX5 truncation in the header, pinned grid, and Screen Off button, and propagated accessibility overrides into Settings/TV Manager sheets. `M7.1`–`M7.5` software audit/runbook are in `docs/M7_DEVICE_VERIFICATION.md`; a partial real-TV pass was executed via iOS Simulator/host scripts against an LG `55NANO81A6A` (wss/TLS fingerprint + TOFU pin/mismatch/reset, pairing/Keychain relaunch, Screen Off/On, real `401`/`404` brightness/picture-mode quirk, getVolume push, pointer socket handshake/INFO frames, wired-MAC WoL wake in 1.5 s), and production bugs fixed with regression coverage: `WebOSStore` TOFU Keychain wiring and `WebOSClient` confirmed Screen Off/On power-state publication (package tests **266/20 suites**). A simulator UI test against a local WS/SSAP server additionally verified app `ws://` fallback, live volume UI updates, pointer `INFO` dispatch, Screen Off/On, and brightness/picture-mode 401 re-pair guidance. Physical-iPhone checks and remaining real-TV paired-app checks stay explicitly open under the user's simulator-only build constraint.
- **Progress update (2027-01-01):** Closed audit gaps #2 and #5. Screen Off/On TV `401` errors now map to `.authorizationRequired` with re-pair guidance while retaining the saved `client-key` and leaving power state unchanged on failure; authorization summary generalized to “TV denied this request”; 3 package tests added (package suite **269 tests / 20 suites passed**). Added 5 direct unit tests for `TouchpadHapticEngine` throttle/disable/end behavior and `RemoteSensoryFeedbackModifier` gating (`RemoteiOSUnitTests` target **37/37 passed** on iPhone 17e simulator). Fresh host probes re-confirmed TV TLS fingerprint/ports (`3000` upgrade still reset), simulator booted with app installed, and provisioning profiles expiring 2027-01-07; no Team ID/entitlements committed. Independent verification subagent re-ran all tests/builds cleanly: **269/20 package tests**, **37/37 unit**, **9/9 non-accessibility UI**, **11/11 accessibility** (**57/57** full current simulator suite), Release simulator build **0 warnings/errors**, and static lint/banned-API/SPDX/signing/secret checks passed. Physical-iPhone and remaining real-TV paired-app checks remain unexecuted under the simulator-only constraint, so `M7.1`–`M7.6` remain open.

---

## M8 — Open-Source Release & Documentation

- **Goal:** Prepare a clean, auditable, MIT-licensed open-source release ready for GitHub and the Apple App Store.
- **Tasks:**
  - `M8.1` Write user-facing `README.md` (features, LG TV prerequisites, WoL/static-IP setup, Personal Team 7-day signing notes, build instructions, MIT notice).
  - `M8.2` Add `CONTRIBUTING.md` (English Conventional Commits, banned API rules, testing expectations) and `PRIVACY.md` (local-only, zero telemetry).
  - `M8.3` Verify copyright & `SPDX-License-Identifier: MIT` headers across all source files and confirm verbatim `LICENSE`.
  - `M8.4` Run final clean-room audit (no secrets, no `client-key` samples, no unused files, zero banned APIs, zero `#available` guards).
  - `M8.5` Tag initial release (`v0.1.0` / `v1.0.0`, TBD).
- **Dependencies:** M7.
- **Risks & Mitigations:**
  - *Missing canonical `LICENSE` text* → Resolved (`LICENSE` contains verbatim MIT text).
- **Definition of Done:** Clean repository ready for public publication with verified MIT compliance, passing tests, and complete documentation.
