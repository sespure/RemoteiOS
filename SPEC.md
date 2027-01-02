# RemoteiOS — Technical Specification

> **Status:** Confirmed v1.0 baseline (ready for `M0.6` project scaffolding; Bundle ID prefix & copyright holder name still editable).
> **App Name:** `RemoteiOS` (confirmed)
> **Bundle ID Prefix:** `com.example.remoteios` (placeholder — confirm before signing/release)
> **Target Device & Locale:** iPhone-only (`TARGETED_DEVICE_FAMILY = 1`), English-only UI for v1
> **Primary Test TV:** LG **webOS 25** (`10.3.2-34`)
> **Signing Model:** Free Apple **Personal Team** (no App Groups, no shared Keychain, no multicast entitlement, 7-day signing)
> **License:** MIT ([LICENSE](LICENSE) present verbatim)

---

## 1. Overview, MVP Scope & Non-Goals

`RemoteiOS` is a native, pure-Swift iOS remote control app for **LG webOS smart TVs running webOS versions below 26** (webOS 26+ is out of scope and unverified). It communicates directly with the TV over the local network with zero third-party dependencies, zero accounts, and zero telemetry.

### 1.1 Technical Principles

- **Platform target:** **iOS 27.0 minimum**. No runtime `#available` branching and no legacy OS fallbacks.
- **Language & concurrency:** Swift 6.4 (`.swiftLanguageMode(.v6)`), strict concurrency, `actor` isolation for I/O and state machines, `async`/`await`, `@Observable` for UI state.
- **Frameworks (native only):** `Foundation`, `Network`, `Security`, `SwiftUI`, `Observation`, `WidgetKit`, `AppIntents`, and minimal `UIKit` solely for high-frequency touchpad haptics (`UIImpactFeedbackGenerator` / `UISelectionFeedbackGenerator`) and `UIApplication.openSettingsURLString`.
- **Dependencies:** Zero third-party packages.
- **Language policy:** English for all documentation, code identifiers, UI base strings (via String Catalogs `.xcstrings`), and commit messages.

### 1.2 MVP Scope (v1 — Physical Remote Parity First)

Priority order confirmed by user: **core physical remote functions first; secondary extras deferred to later versions.**

- **Connection & Pairing (Core):**
  - `wss://` on port `3001` (preferred for webOS 25) with `ws://` on port `3000` fallback.
  - On-TV pairing prompt (`PROMPT` registration) and persistent Keychain `client-key` storage.
  - Multi-TV profile management (add, edit, delete, rename, switch active TV).
- **Core Physical Remote Controls (Core):**
  - Power / Wake-on-LAN (unicast UDP port `9`, static IP + MAC, 2–3 retries).
  - D-pad (Up, Down, Left, Right), OK, Back, Home, Input, Settings, Info.
  - Volume rocker, Mute toggle, and compact Volume slider/readout.
  - Channel Up/Down rocker.
  - Color keys (Red, Green, Yellow, Blue) grouped behind one corner quick-button menu, and Numpad (`0–9`) behind one corner quick-button popover.
  - Media playback SSAP commands remain available in the client library and widget/Control Center intents; the Remote tab no longer exposes a dedicated Media mode (`M5.67`).
  - Quick app shortcuts & HDMI inputs.
- **Secondary v1 / Deferred Extras ("later" after core remote works end-to-end):**
  - Full Touchpad pointer mode (`getPointerInputSocket`, 30–60 Hz coalesced pointer movement, scroll gestures) — implemented after core physical remote.
  - Screen Off / Screen On toggle (optional/firmware-dependent on webOS 25).
  - Home Screen widgets (`WidgetKit` + `AppIntents`) and Control Center controls (`ControlWidgetButton` + `ControlConfigurationIntent`) — free Personal Team execution split.
  - Optional Bonjour (`NWBrowser`) discovery — deferred behind manual IP entry.
  - Optional manual `clientKey` power-user field in intents — excluded from v1 MVP (Foreground Handoff only).

### 1.3 Explicit Non-Goals (v1)

- On-TV text/keyboard input via the TV keyboard socket (deferred to future v2).
- Voice search / microphone streaming.
- Cloud sync, user accounts, analytics, crash reporting, or telemetry.
- Third-party libraries or external package dependencies.
- Support for iOS versions below `27.0`.
- Support for LG webOS 26+.
- SSDP multicast discovery on a free Personal Team (requires paid-team multicast entitlement).
- Persistent live WebSocket connections running inside Widget or Control Center extensions.
- **iPad & landscape layouts** (v1 is **iPhone-only**, portrait-first).
- **Additional UI languages / translations** (v1 is **English-only**).
- **Optional manual `clientKey` field in Widget / Control Center intents** (use Foreground Handoff on Personal Team).

---

## 2. Local Environment & iOS 27.0 SDK Findings

Verified local toolchain facts (must stay synchronized across all docs and build configs):

| Component | Verified Value |
| --- | --- |
| Xcode | `Xcode 27.0` (`27A266a`) |
| Swift Compiler | `Apple Swift 6.4` (`swiftlang-6.4.0.34.1`) |
| Swift Package Manager | `Swift Package Manager - Swift 6.4.0-dev` |
| SDKs | `iphoneos` `27.0`, `iphonesimulator` `27.0` |
| Simulator Runtime | `iOS 27.0 (27.0 - 24A434)` |
| Available Simulators | iPhone 18 Pro, iPhone 18 Pro Max, iPhone 17e, iPhone 17; iPad Pro, iPad Air, iPad mini |
| Tooling Note | `simctl` requires CoreSimulator IPC outside strict sandbox environments |

### 2.1 SwiftPM Configuration Baseline

- Tools version: `// swift-tools-version: 6.4`
- Minimum platform: `.iOS(.v27)` (or `.iOS("27.0")`)
- Language mode: `.swiftLanguageMode(.v6)`

### 2.2 Verified APIs & SDK Availability Notes

The minimum target is **iOS 27.0**, so all APIs introduced in iOS 26.0, 26.1, and 27.0 are used directly without `#available` guards. SDK introduction versions are noted purely as factual reference:

- **Liquid Glass (introduced iOS 26.0; `GlassButtonStyle.init(_:)` introduced iOS 26.1):** `.glassEffect(...)`, `GlassEffectContainer(spacing:)`, `.buttonStyle(.glass)` / `.buttonStyle(.glassProminent)`, `.scrollEdgeEffectStyle(.soft, for:)`, `.tabBarMinimizeBehavior(...)`, `.rect(corners: .concentric)` / `ConcentricRectangle`.
- **Observation:** `Observations` `AsyncSequence` (introduced iOS 26.0); `withObservationTracking(options:_:onChange:)` (introduced iOS 27.0).
- **Verified iOS 27.0 additions:**
  - `ToolbarItemVisibilityPriority` and `.visibilityPriority(_:)`
  - `EnvironmentValues.isDynamicIslandLimitedInWidth`
  - `WidgetFamily.systemExtraLargePortrait`
  - `AppIntent.allowedExecutionTargets`
- **Framework placement (important for imports):**
  - `ControlWidget` lives in `SwiftUI`.
  - `ControlWidgetButton`, `ControlWidgetToggle`, and `AppIntentControlConfiguration` live in `WidgetKit`.
  - `Button(intent:)` and `Toggle(isOn:intent:)` live in `_AppIntents_SwiftUI` (surfaced when importing `SwiftUI` + `AppIntents`).

### 2.3 Enforced Deprecation Policy (Banned APIs)

Because the deployment target is iOS 27.0, the following rules are strictly enforced in code review and CI:

| Banned Pattern / API | Required Replacement |
| --- | --- |
| `#available(...)` checks & legacy OS fallbacks | Call iOS 27.0 APIs directly |
| `AppIntent.openAppWhenRun` | `AppIntent.supportedModes` |
| `ForegroundContinuableIntent` | `supportedModes = .foreground(.dynamic)` |
| `Text + Text` concatenation | String interpolation inside `Text("...")` |
| `PreviewProvider` | `#Preview` macro |
| `IntentTimelineProvider` | `AppIntentTimelineProvider` |

---

## 3. Liquid Glass Design System & Accessibility

### 3.1 Appearance, Backdrop & Accents

- **Dark mode is primary** (suited to living-room TV viewing); **light mode is fully supported**.
- **Backdrop canvas:** Solid single-color canvas on every tab and modal sheet — pure **black** in dark mode and pure **white** in light mode (following the system appearance). No backdrop gradients, glow, or accent-tinted background.
- **Accent palette:** Neutral monochrome default + 4 optional user-selectable accents. Accent colors apply only to selected accent-bearing controls (for example the main remote controls, D-pad clickpad, active sliders/toggles, and primary actions). Accented controls keep their Liquid Glass material and refraction; neutral secondary controls stay monochrome.
- **Pressed accent / glow policy (temporarily disabled):** Previous pressed paint-spill / glow feedback is **temporarily removed across all buttons** until redesigned (see `M4.15`). Keep crisp, artifact-free press states without lingering glow or bleed. When re-enabled in the future, press feedback must isolate to the pressed button only and honor Reduce Motion and Reduce Transparency.
- **Color audit policy:** Avoid hardcoded UI colors; use adaptive semantic/theme tokens that respond cleanly across dark and light modes (see `M4.14`).
- **Haptics default:** **Full haptics enabled by default** (user toggleable in Settings).

### 3.2 Glass Tokens & Anti-Misuse Rules

| Token | Usage |
| --- | --- |
| `glassControl` | Neutral interactive buttons, rockers, quick-buttons, utility chips |
| `glassPrimary` | Accent-tinted primary controls/actions (e.g., main D-pad controls, OK center button, primary CTA); retains Liquid Glass material |
| `glassTintedDestructive` | Destructive / Power Off actions |
| `glassTintedStandby` | Screen Off / Standby / Wake-on-LAN state actions |
| `glassClearOverlay` | Floating chrome or overlays atop live interactive surfaces (e.g., touchpad hints) |
| `glassContainerGroup` | Logical `GlassEffectContainer(spacing:)` grouping for adjacent controls |

**Strict Anti-Misuse Rules:**
1. **Never nest `.glassEffect` inside another `.glassEffect`.**
2. Use `GlassEffectContainer(spacing:)` **once per control cluster** (e.g., D-pad, numeric keypad popover, volume/channel block).
3. Static informational cards, empty-state cards (e.g., `No TV configured — Add your LG webOS TV in TV Manager to get started`), status/message blocks, Settings rows, TV Manager/Add TV options, and Diagnostics readouts use **one unified grouped semantic surface fill** matching `Settings` (`systemGroupedBackground` / `secondarySystemGroupedBackground` — gray in dark mode, white in light mode), not glass (see `M4.22`, `M5.42`–`M5.44`).
4. Apply `.scrollEdgeEffectStyle(.soft, for: [.top, .bottom])` on scrollable lists (Apps, TV Manager, Settings).

### 3.3 Color, Typography, Spacing & Geometry

- **Semantic colors:** System semantic foreground/secondary/tertiary/fill colors adjusted for contrast over solid black/white backdrops.
- **Typography:** Dynamic Type–safe SF Pro text styles, `.monospacedDigit()` for volume levels, channel numbers, IP addresses, and port numbers, and SF Symbols for all hardware/remote glyphs.
- **Grid & hit targets:** Strict `4pt` spacing grid; minimum interactive target `44×44pt`.
- **Corners:** `ConcentricRectangle` / `.rect(corners: .concentric)` aligned to device bezel and container radii.

### 3.4 Motion & Haptics Matrix

| Interaction | Feedback API | Haptic / Motion Behavior |
| --- | --- | --- |
| Remote button press | `.sensoryFeedback` (`.press`) | Crisp press feedback |
| Menu / popover interaction | `.sensoryFeedback` (`.selection`) | Light selection tick |
| Toggle release / slider end | `.sensoryFeedback` (`.release`) | Subtle release cue |
| Connection / pairing success | `.sensoryFeedback` (`.success`) | Confirmation pulse |
| Connection / command error | `.sensoryFeedback` (`.error`) | Error pulse |
| Touchpad drag ticks / tap-click | `UIImpactFeedbackGenerator` / `UISelectionFeedbackGenerator` | Low-latency UIKit generator for 30–60 Hz streams |

### 3.5 Accessibility Requirements

- **Reduce Transparency (`accessibilityReduceTransparency`):** Replace translucent glass with high-contrast opaque semantic fills, a `1pt` hairline border, and `.glassEffect(.identity)`.
- **Increased Contrast (`colorSchemeContrast == .increased`):** Strengthen key labels, borders, and active tints.
- **Reduce Motion (`accessibilityReduceMotion`):** Disable decorative spring morphs and transition slides; use crisp cross-fades or immediate state swaps.
- **VoiceOver:**
  - Explicit concise `accessibilityLabel` and `accessibilityHint` for every icon-only remote button.
  - Volume slider configured as `.adjustable` with increment/decrement actions announcing percentage/dB step.
  - Custom rotor or grouped navigation for rapid D-pad, color-key menu, and numeric keypad access.
  - Touchpad supports **direct interaction** (`allowsDirectInteraction`) on the full canvas, paired with the non-overlapping quick-action strip (`Back`, `Home`, `Mute`). The previous visible "Accessible Controls" heading and 7-button toolbar on the Touchpad tab are removed so the gesture surface fills nearly the entire screen; directional button navigation remains available on the Remote `D-Pad` tab.
- **Dynamic Type:** Lists, sheets, pairing prompts, and settings scale cleanly up to **AX5**. Compact hardware remote deck icons/labels are capped carefully to preserve physical ergonomics and prevent overlap while keeping VoiceOver labels full-text.
- **RTL Support:** Standard navigation chrome, lists, headers, and settings mirror naturally in RTL locales. **Spatial hardware clusters remain LTR**: D-pad, Numpad (`1–9`/`0`), Color Keys (R/G/Y/B), and Touchpad axes.

---

## 4. Information Architecture & Screens

### 4.1 Reconciled Navigation Model

- **3-tab floating Liquid Glass `TabView`:**
  1. **Remote** (default) — persistent D-pad deck with swap-aware corner quick-buttons for Color Keys and the Numeric Keypad; the former `D-Pad | Media | 123` segmented selector and Media mode were removed (`M5.67`–`M5.69`)
  2. **Touchpad**
  3. **Apps**
- **Modal Sheets:**
  - **TV Manager & Pairing** (accessible from header TV pill / switcher)
  - **Settings** (accessible from toolbar button)
- **Tab Bar Behavior:**
  - `.tabBarMinimizeBehavior(.onScrollDown)` on scrollable tabs (`Apps`).
  - `.tabBarMinimizeBehavior(.never)` on interaction-dense tabs (`Remote`, `Touchpad`).

*Trade-off note:* The 3-tab model keeps one-handed thumb travel shorter and reserves the tab bar for distinct spatial modes. The former in-Remote segmented `D-Pad | Media | 123` selector was removed in favor of one persistent D-pad deck with compact corner quick-buttons for Color Keys and Numeric Keypad (`M5.67`–`M5.69`).

### 4.2 Connection States Matrix

| State | Visual Indicator | Primary Actions | Controls Enabled |
| --- | --- | --- | --- |
| **Empty (No TVs)** | Friendly onboarding card + Add TV CTA | Add TV | Disabled |
| **Connecting** | Subtle spinner/pulse in header TV pill | Cancel / Switch TV | Disabled (except WoL if configured) |
| **Pairing Prompt Waiting** | Sheet/banner instructing user to accept on TV (60s timer) | Cancel / Retry | Disabled |
| **Connected** | TV name + solid dot / active glass state | Disconnect / Switch TV | Enabled |
| **Reconnecting** | Silent background reconnect (no popup/banner on foreground return); status updates only in the top-left TV pill | Retry Now / Cancel (via header/TV Manager) | Buffered/disabled with feedback |
| **TV Off / WoL Ready** | Standby badge + Wake button; Always-Ready / deep-sleep TVs stay connected or reconnect silently for Power ON/OFF | Wake TV (unicast WoL) / Power ON-OFF | WoL enabled; SSAP stays connected when Always-Ready |
| **Error** | Floating pill banner at bottom above tab bar (swipe-to-dismiss only, no auto-dismiss) with `WebOSError` summary | Swipe to dismiss / Retry / Diagnostics | Disabled (WoL if configured) |

### 4.3 Screen Specifications

- **Remote:**
  - Fixed, **non-scrollable single screen** (vertical/horizontal scrolling disabled on the Remote tab). Edge-adjacent buttons keep a small inset margin from the screen edges so nothing clips or sits flush against the bezel.
  - Shared top bar: Power button, Settings button, and the header pop-out menu MUST retain true **Liquid Glass** (superseding the plain blur-only treatment in `M4.13` where Liquid Glass disappeared; see `M4.17`). The `M4.25` frosted backing rectangle was reverted in `M4.28`; header controls float natively with Liquid Glass over the solid backdrop and no extra backing surface. Tapping the top-left active TV button (**TV name** + `Connected` label) opens a **native SwiftUI floating pop-up / menu** with default smooth animation so the button **itself smoothly morphs into the pop-up menu without remaining visible behind it** and **without pushing down or shifting the UI below it** (no iOS 18–style layout-pushing dropdown; see `M4.18`, `M4.21`). Right side holds the **Settings** button and the Power / Wake button **with their positions swapped** relative to the previous layout (`M4.20`; Settings responds reliably to a normal single tap). No duplicate in-tab "Remote" title or duplicate TV Manager button.
  - Pinned app tiles replace the old TV summary window (TV name/IP/status): a 2-column tile grid fixed to **4 default pinned apps (2×2)**. The 6-pinned-apps option and all related UI/settings/code are **removed**. Tiles load and display each app's actual icon from `AppInfo.iconURL` (never a blank square placeholder), and the active foreground app shows its own logo rather than a generic default icon. Cached app icons and display names MUST persist across sleep, backgrounding, and app relaunch without disappearing or showing incorrect titles (`M5.45`). No `Pinned Apps` header label or `Edit` button is shown on the Remote tab; pinned-app configuration lives in **Settings** (where each row MUST show only the right-side action button — `+` when unpinned, checkmark when pinned, and `-` in the top pinned section to remove — with the duplicate left-side checkbox square removed; see `M5.55`).
  - Remote simplification (`M5.67`–`M5.69`): there is **no** segmented `D-Pad | Media | 123` selector and **no** Media mode; the D-pad deck is always visible, and `Home` and `Back` remain visible on every layout. Two compact `44×44pt` quick-buttons sit in the deck's upper corners beside the sliders and never shift or overlap the D-pad.
  - D-pad deck: circular clickpad with four arrow segments arranged in a ring with **sharp, unrounded edges** (no corner rounding on arrow wedges), small outer margins, and a large central OK button filling the interior circle with a small separation margin. Primary D-Pad buttons MUST use a more translucent, genuinely glassy **Liquid Glass** material instead of a dense/opaque matte finish in both light and dark modes (even at maximum iOS Liquid Glass transparency; `M4.26`), with a crisp visible hairline border in light mode (`M5.62`). Each segment (`Up`, `Down`, `Left`, `Right`, `OK`) MUST behave and highlight independently (never treated or lit up as a single unified element), and all four directional arrow segments MUST display the **same Liquid Glass press/hold glint/highlight effect as the central `OK` button** (`M5.39`, `M5.48`). Place the **`Back`** button in the corner **to the right of the Picture Mode button directly underneath the Brightness slider** (`M5.49`), and move the **`Home`** button (house icon) onto the **same horizontal row parallel to `Back`, positioned immediately to the left of the `Mute` button** (`M5.51`). Below the main cluster, the remaining **3 navigation buttons (`Inputs / Menu / Info`)** expand cleanly across the **full width of their row** (with small screen-edge inset padding) and **slightly larger icons**; the `Info` (`i` in circle) button MUST dispatch cleanly over the pointer socket (with SSAP fallback if needed on webOS 25). D-Pad, `Home`, and `Back` MUST remain responsive without intermittent pointer-socket stalls while SSAP commands like Volume and app switching continue working (`M3.6`).
  - Color Keys quick-button (`M5.68`): one `44×44pt` glass button (`remote.colorMenu`) with a 2×2 R/G/Y/B swatch glyph sits in the deck's top-right empty corner, slightly left of the Volume slider (`remote.color.red/green/yellow/blue` in a native menu). When Volume/Brightness sides are swapped, it moves with the Volume group to the left corner.
  - Numeric Keypad quick-button (`M5.69`): one `44×44pt` `123` glass button (`remote.numericKeypadButton`) sits near the Brightness slider (top-left by default; top-right when swapped). Tapping opens an anchored compact popover (`presentationCompactAdaptation(.popover)`) with a header/close button (`remote.numericKeypad.close`), `0–9` grid, Channel List, and Enter; the existing `remote.digit.0`…`9`, `remote.numeric.list`, and `remote.digit.enter` identifiers are preserved, every key is at least `44×44pt`, the keypad grid remains LTR, and the popover dismisses via outside tap, close button, or disconnect.
  - Persistent control deck: slightly enlarged vertical **TV brightness** slider paired with its **Picture Mode dropdown menu button** and **`Back`** button (`M5.49`), and the vertical **Volume** slider paired with **`Mute`** (`speaker.slash.fill`) and **`Home`** (`M5.51`). **Default placement:** Brightness group on the left, Volume group on the right. When the **Swap Volume & Brightness Sides** toggle in `Settings` is enabled (`M5.53`), both groups and their corner quick-buttons swap sides as linked units (Volume + `Mute` + `Home` + Color Keys on the left; Brightness + Picture Mode + `Back` + `123` on the right). Each corner pair (`Picture Mode` + `Back`, `Mute` + `Home`) sits in a dedicated `GlassCluster(spacing: 2)` so circles remain separate at rest (`4pt` gap) and merge smoothly on press/drag (`M5.65`). Brightness is wired live to a verified webOS 25 SSAP command (resolve current `401 insufficient permission` error after `M1.10` URI switch; see `M1.12`). The **Volume** slider (**must always remain visible on screen — fix `M5.37` regression where it disappeared**) MUST display the TV's actual current volume immediately on app launch/connect (never defaulting to `0` until changed in-app), stay synchronized with changes from external remotes via `getVolume` subscription, and **always display its horizontal drag-indicator bar/thumb handle** from launch even when volume is changed only via single-step taps/buttons (`M5.59`). Both vertical sliders MUST use a more translucent, genuinely glassy **Liquid Glass** appearance instead of a matte finish in both light and dark modes (`M4.26`). **Visually split the Volume slider into two equal halves** (`M5.50`): tapping **above the midpoint** increments volume by `1`, and tapping **below the midpoint** decrements volume by `1`; center the existing speaker icon (`speaker.wave.2.fill`) inside the **upper half** and a single-wave speaker icon (`speaker.wave.1.fill`) inside the **lower half**. The **Mute toggle** always toggles mute on/off even when live volume state is missing or stale. No 1-step Volume Up/Down buttons. Both Volume and Brightness sliders render cleanly in **light mode** without visual breakage and keep the numeric value readout **clear of overlap** when holding and dragging (Brightness keeps its icon at the **top**; Volume uses the centered upper/lower half icons per `M5.50`).
  - Channel row: Channel Up / Channel Down buttons with **Screen Off/On** placed between them (respecting the Settings visibility toggle). When Screen Off/On is hidden, show **only** the `Channel` label and remove the horizontal dash/line (`—`) underneath it (`M5.54`). Screen Off MUST actually turn off the TV screen via SSAP (resolve current `401 insufficient permissions` error). When the TV screen is **active**, Screen Off renders as **neutral clear glass** (no color tint); when the screen is **off**, it tints with the app's **active accent color** (not yellow/orange standby color).
  - No bottom Power Off or Disconnect buttons on the Remote tab; Power/Wake stays in the shared header.
- **Touchpad:**
  - Maximized interactive gesture surface occupying **almost the entire tab area** on a solid black/white fill with a Freeform-style dot-grid texture (no separate list/card background), supporting drag-to-move, tap-to-click, and two-finger scroll. No `Drag to move • Tap to click • Two-finger drag to scroll` hint caption is shown.
  - The visible **"Accessible Controls"** text header and all 7 of its buttons (Move Up/Down/Left/Right, Click, Back, Home) are **removed** to reclaim vertical space for the touchpad canvas.
  - `glassClearOverlay` quick-action strip (**Back**, **Home**, **Mute**) sits in its own non-overlapping lane outside the gesture surface and MUST render cleanly without initial layout glitch or flicker when switching onto the Touchpad tab (`M5.46`). The Mute button uses SF Symbol **`speaker.slash.fill`**, operates as a reliable **mute/unmute toggle** (same contract as the Remote Mute button), and MUST feature a **smooth, genuinely Liquid Glass** press and state-transition animation (`M5.41`, `M5.47`). Keyboard-future placeholder hidden in v1.
- **Apps & Inputs:**
  - Remove the in-tab **`Apps` title** and the **`Installed apps and HDMI inputs reported by the active TV.`** subtitle text (`M5.38`). Searchable two-column tile grid (2 tiles per row) of installed apps and HDMI inputs rendered as **non-nested Liquid Glass cards** with **centered icons and text**, responsive **genuine Liquid Glass press/hold animation** (not an opacity-only overlay — use a standard native SwiftUI interactive Liquid Glass component, or implement a custom Liquid Glass press animation if the standard component is unsuitable; `M5.25`, `M5.40`, `M5.52`), loading **actual app icons from `AppInfo.iconURL`** (with LAN/self-signed TLS handling for TV-hosted icons and graceful SF Symbol `app.fill` fallback), and input badges. Active foreground apps MUST omit the **`▶ Active`** pill/badge/label and indicate active status solely by highlighting the card with the active accent color (`M5.60`). Liquid Glass search field; soft scroll edge effects. Apps and icons MUST persist/auto-refresh across sleep, backgrounding, and relaunch so the list never appears empty until a manual refresh is tapped (`M5.45`).
- **TV Manager & Pairing Flow:**
  - List of saved TV profiles (active indicator, static IP, port, TLS mode, WoL MAC badge), using the **same grouped surface option fills as `Settings`** (`M5.42`).
  - Add/Edit form with RFC1918 / link-local IPv4 validation, port selection (`3001` `wss://` default, `3000` `ws://` fallback), optional MAC address for WoL, working **`Scan Local Network`** Bonjour scan button (`M2.7`, `M2.8` — must discover the LG webOS TV reliably), and optional certificate fingerprint reset. When **adding a TV**, remove the redundant **Back arrow button** and keep only the **`Cancel`** button; match all option/section fills to **`Settings`** (`M5.43`).
  - Guided pairing step showing live handshake progress and 60s on-TV confirmation countdown.
  - **Diagnostics view (privacy-safe):** Uses the **same colors and grouped surface fills as `Settings`** (`M5.44`). Shows connection state, endpoint (`ip:port`), scheme, last error code, latency, reconnect attempt count, and certificate SHA-256 fingerprint. **MUST NEVER print, log, or export `client-key`.**
- **Settings:**
  - Vertical-only scrolling (no unintended left/right horizontal scroll). Align the **`Settings` title horizontally opposite the `Done` button** and shift `Appearance` and subsequent sections upward to remove unused top space, while keeping existing scroll behavior unchanged (`M4.24`). Section blocks use **iOS Settings–style grouped fills** — gray in dark mode and white in light mode depending on the active theme. Tighten excessive empty vertical padding inside the **`Haptics` card and all similar grouped section cards/cells** so text sits higher/more compactly (`M4.24`).
  - Appearance (System / Dark / Light, Accent choice — manual theme changes apply **immediately to the open Settings sheet** without close/reopen), **Auto-Reconnect to Last TV** toggle (automatically connects to the previously connected TV on app launch or foreground return without tapping Connect; see `M1.13`), **Swap Volume & Brightness Sides** toggle (`M5.53` — swaps the left/right placement of the Brightness + Picture Mode + `Back` group and the Volume + `Mute` + `Home` group together), Haptics toggle, Touchpad sensitivity & scroll inversion, Default transport preference (`wss://` vs `ws://`), WoL retry count (2–3), Screen-Off button visibility, **pinned app selection fixed to 4 default tiles** (6-tile option removed), About / Open-Source License (MIT) / Privacy statement (local-only, zero telemetry).

### 4.4 Device, Layout & Localization Notes

- **Baseline viewport:** **iPhone-only** (`TARGETED_DEVICE_FAMILY = 1`), portrait `393×852pt`.
- **Compact-height safeguard:** For viewports `< 750pt` tall (e.g., compact devices or zoomed Display Zoom), compress vertical padding and stack/condense secondary labels while maintaining `44×44pt` targets.
- **Dynamic Island awareness:** Check `EnvironmentValues.isDynamicIslandLimitedInWidth` to keep top-bar TV pills and toolbar items concise without clipping.
- **iPad & landscape:** Explicitly **out of scope for v1** (iPhone-only, portrait-first).
- **Localization:** **English-only for v1** using Xcode String Catalogs (`.xcstrings`) so UI text remains clean and localization-ready without adding translation overhead now.

---

## 5. Repository & Module Architecture

```text
RemoteiOS/
├── Packages/
│   └── WebOSClient/
│       ├── Sources/
│       │   └── WebOSClient/
│       │       ├── Models/       # TVProfile, WebOSError, RemoteButton, AppInfo, InputInfo, PowerState, VolumeState
│       │       ├── Protocol/     # SSAPEnvelope, SSAPCodec, RegistrationPayload, PointerMessageCodec, RemoteCommand
│       │       ├── Transport/    # WebSocketTransport protocol, URLSessionWebSocketTransport, LocalTLSDelegate, PointerInputClient
│       │       ├── Storage/      # KeychainStoring protocol, KeychainClientKeyStore, TVProfileStore
│       │       ├── Networking/   # IPAddressValidator, WakeOnLANSender, UnicastWoLClient, TVDiscovering, BonjourTVBrowser
│       │       └── Client/       # WebOSClient actor, ReconnectPolicy, WebOSStore (@Observable @MainActor), InjectableClock
│       └── Tests/
│           └── WebOSClientTests/ # Mock transport/keychain/WoL/clock unit & protocol tests
├── App/
│   ├── App/                      # Entry point, AppIntents handoff routing, scene lifecycle
│   ├── Features/
│   │   ├── Remote/               # Remote screen, D-Pad, Media, 123, volume/channel deck
│   │   ├── Touchpad/             # Pointer gesture surface, coalescing bridge, VoiceOver fallback
│   │   ├── Apps/                 # Installed apps & HDMI inputs list
│   │   ├── TVManager/            # Multi-TV profiles, Add/Edit form, pairing flow, diagnostics
│   │   └── Settings/             # Appearance, haptics, touchpad, WoL, license/privacy
│   ├── DesignSystem/             # Liquid Glass tokens, colors, typography, spacing, haptics helpers
│   └── Resources/                # String Catalogs (.xcstrings), assets, privacy/app config
├── Controls/
│   ├── Widgets/                  # Home Screen WidgetKit extension
│   ├── ControlCenter/            # ControlWidgetButton & AppIntentControlConfiguration extension
│   └── Intents/                  # Shared AppIntents, TV AppEntity, Execution Mode routing
└── Tests/
    ├── UnitTests/                # App ViewModel/store & intent unit tests
    └── UITests/                  # Simulator UI, accessibility, Dynamic Type, RTL tests
```

### 5.1 Concurrency & Isolation Boundaries

- **`Packages/WebOSClient`:** Nonisolated library package by default.
  - `actor WebOSClient`: Owns active WebSocket connection, request correlation table, keepalive timer, subscriptions, and reconnect loop.
  - `actor PointerInputClient`: Owns secondary pointer socket, 30–60 Hz move coalescing buffer, and flush-before-click/button ordering.
  - `@Observable @MainActor WebOSStore`: Publishes immutable UI snapshot state to SwiftUI views and coordinates scene foreground/background lifecycle.
- **Testability Seams (TV-free unit testing):**
  - `WebSocketTransport`
  - `KeychainStoring`
  - `WakeOnLANSender`
  - `TVDiscovering`
  - Injectable clock / sleeper protocol (`Clock` / `Sleeper`) for deterministic backoff, keepalive, and timeout tests.

---

## 6. Protocol, Transport, TLS, Touchpad, Keychain & Wake-on-LAN

### 6.1 Discovery & Addressing

- **Primary:** Manual IPv4 address + port entry, strictly validated to **RFC1918 private ranges** (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`) or **link-local** (`169.254.0.0/16`).
- **Optional:** Bonjour discovery via `NWBrowser` (requires `NSBonjourServices` in `Info.plist`).
- **Out of scope on Personal Team:** SSDP multicast discovery (`239.255.255.250:1900`), because `com.apple.developer.networking.multicast` is unavailable on free Personal Teams.

### 6.2 Transport & TLS Trust Policy

- **Endpoints:** `wss://<host>:3001` (preferred) with automatic or user-configured fallback to `ws://<host>:3000`.
- **ATS / Local Network:** `NSAllowsLocalNetworking = true` and `NSLocalNetworkUsageDescription` declared in **both** the main app `Info.plist` and extension `Info.plist` files.
- **WebSocket implementation:** `URLSessionWebSocketTask` behind `WebSocketTransport`.
  - *Trade-off note:* `NWProtocolWebSocket` offers finer socket control and direct `Network.framework` integration, while `URLSessionWebSocketTask` integrates more simply with `URLSession` TLS delegate callbacks and standard WebSocket ping/pong framing for MVP. The `WebSocketTransport` seam keeps migration straightforward if needed.
- **Self-signed TLS trust rule:** Accept a self-signed server certificate **ONLY** when **both** conditions hold:
  1. `challenge.protectionSpace.host == selectedTVHost` (exact match), AND
  2. `selectedTVHost` is a validated RFC1918 private or link-local IPv4 literal.
- **Optional TOFU pinning:** Store the leaf certificate SHA-256 fingerprint in Keychain on first trust and warn/reject on unexpected changes (with explicit user reset in TV Manager).

### 6.3 SSAP Framing, Pairing & Lifecycle

- **Envelope:** JSON text frames (`id`, `type`, `uri`, `payload`) matching LG webOS SSAP semantics.
- **Handshake:** `register` request with `pairingType: "PROMPT"`, required permissions manifest, and persisted `client-key` (if present).
- **Keepalive & idle recovery:** Periodic WebSocket ping every `15–20s` with a `5s` pong timeout. Leaving the remote idle MUST NOT leave the session silently stuck or unresponsive; stale SSAP or pointer sockets must be detected and automatically reconnected/re-fetched without requiring manual disconnect and reconnect (`M1.11`). The pointer socket additionally runs an idle ping watchdog (`10s` default interval, `5s` ping timeout), postpones on outbound pointer activity, invalidates a dead socket, and performs one automatic reconnect with a fresh pointer path (`M3.6`).
- **Request correlation & timeouts:** In-flight map keyed by message `id`; default command timeout **`6s`**, pairing confirmation timeout **`60s`**.
- **Re-subscribable URIs (auto-restored on reconnect):**
  - `ssap://audio/getVolume`
  - `ssap://com.webos.applicationManager/getForegroundAppInfo`
  - `ssap://com.webos.service.tvpower/power/getPowerState`
  - `ssap://tv/getCurrentChannel`

### 6.4 Remote Command Surface

| Category | Mechanism | Notes |
| --- | --- | --- |
| D-Pad (`UP`/`DOWN`/`LEFT`/`RIGHT`), `ENTER`/`OK`, `BACK`, `HOME`, `MENU`/`SETTINGS`, `INFO`, `CC`, `RED`/`GREEN`/`YELLOW`/`BLUE`, `0–9` | Pointer socket `type:button` | Low-latency hardware-key equivalents |
| Volume Up/Down, Mute, Set Volume | `ssap://audio/volumeUp`, `volumeDown`, `setMute`, `setVolume` | Subscribe to `getVolume` for live state |
| TV Brightness & Picture Mode (best-effort) | `ssap://com.webos.service.settings/setSystemSettings` (`category: picture`, `settings.brightness` / `pictureMode`) | Model/firmware dependent on webOS < 26; verify per TV generation |
| Channel Up/Down, Get Current Channel | `ssap://tv/channelUp`, `channelDown`, `getCurrentChannel` | Live channel state optional per tuner availability |
| Media Playback | `ssap://media.controls/play`, `pause`, `stop`, `rewind`, `fastForward` | Active foreground media context; retained in client library and widget intents, no dedicated Remote UI mode after `M5.67` |
| Apps & Inputs | `ssap://com.webos.applicationManager/listLaunchPoints`, `launch`, `ssap://tv/getExternalInputList`, `switchInput` | Populate Apps & Inputs tab |
| Power & Screen | `ssap://system/turnOff`, `ssap://com.webos.service.tvpower/power/turnOffScreen`, `turnOnScreen` | Model/firmware dependent on webOS < 26; verify per TV generation |

### 6.5 Pointer Input Socket (Touchpad)

- Obtained via `ssap://com.webos.service.networkinput/getPointerInputSocket`.
- Uses a **plain-text `key:value\n...\n\n` protocol** over its own WebSocket connection supporting:
  - `move` (`dx`, `dy`, `down`)
  - `click`
  - `scroll` (`dx`, `dy`)
  - `button` (`name`)
- **Coalescing:** `actor PointerInputClient` coalesces high-frequency drag deltas at **30–60 Hz** to avoid saturating TV input buffers.
- **Ordering guarantee:** Flush any pending coalesced `move` delta **before** transmitting `click` or `button` events.
- **Reconnect:** Re-fetch the pointer socket URI whenever the primary SSAP session reconnects. An idle liveness ping watchdog (`10s` default interval, `5s` timeout) invalidates dead pointer sockets and performs one automatic fresh-path reconnect (`M3.6`; real-TV confirmation tracked under `M7.4`).

### 6.6 Keychain Storage

- Implemented directly with `Security` (`SecItemAdd`, `SecItemUpdate`, `SecItemCopyMatching`, `SecItemDelete`).
- Scoped by service identifier and per-TV account key (never logged).
- Accessibility class: **`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`** (required so background app/extension scenarios after device unlock aren't blocked needlessly while remaining non-exportable and device-bound).
  - *Trade-off note:* `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` is stricter when locked; `AfterFirstUnlockThisDeviceOnly` better supports locked-screen/Control Center triggers without weakening device-only binding.
- Paid-team extensibility seam: `accessGroup: String? = nil` parameter on `KeychainClientKeyStore` (unused / `nil` on free Personal Team).

### 6.7 Wake-on-LAN (STRICT Personal Team Rule)

> **Important:** Free Personal Teams do **not** have the `com.apple.developer.networking.multicast` entitlement. Broadcast/multicast Wake-on-LAN is **not** assumed or relied upon.

- **Packet format:** Standard 102-byte magic packet (`6 × 0xFF` followed by `16 × MAC`).
- **Transport:** Direct **unicast UDP port `9`** via `NWConnection(host: .init(tv.host), port: 9, using: .udp)`.
- **Configuration requirement:** Requires the TV's **static IPv4 address** and **MAC address**.
- **Reliability:** Send **2–3 retries** spaced `150–250ms` apart.
- **Operational caveats to document in UI & README:**
  - Router/switch **ARP cache aging** can drop unicast packets after the TV sleeps deeply.
  - Workarounds: configure a **DHCP reservation** + **static ARP entry** on the router where supported.
  - **Wired Ethernet** is significantly more reliable than Wi-Fi for WoL.
  - Required TV settings (naming varies by model): enable **Turn on via Wi-Fi** / **Mobile TV On** and **Quick Start+**.

### 6.8 Error Model, Backoff & App Lifecycle

- **`WebOSError` enum (representative cases):**
  - `invalidAddress`
  - `localNetworkPermissionDenied`
  - `connectionFailed(underlying: String)`
  - `tlsValidationFailed(reason: String)`
  - `pairingRejected`
  - `pairingTimedOut`
  - `requestTimedOut(uri: String)`
  - `tvError(code: Int, message: String)`
  - `pointerSocketUnavailable`
  - `unsupportedOnModel(command: String)`
  - `wakeOnLANFailed(underlying: String)`
  - `notConnected`
- **Reconnect policy:** Exponential backoff with **full jitter**, base `0.5s`, capped at `15s`, cancelled cleanly when user switches TV, powers off, or backgrounds app.
- **Scene lifecycle:** Suspend keepalive/sockets cleanly when entering background; resume and re-subscribe on foreground return. When the **Auto-Reconnect to Last TV** setting is enabled, automatically reconnect to the last connected TV on cold launch or return from background without requiring the user to tap Connect (`M1.13`). Reconnection on foreground return MUST happen **silently in the background** without presenting a "Reconnecting" banner/popup — reflect state transitions only in the top-left TV connection pill (`M1.14`).
- **Always-Ready / deep-sleep standby:** For a saved TV with Always-Ready / deep-sleep standby enabled, the app MUST allow connecting (and staying connected) even while the TV is powered off/in deep sleep, so the user can power the TV ON and OFF while remaining connected (`M1.15`).

---

## 7. Home Screen Widgets & Control Center Extensions

### 7.1 Home Screen Widgets (`WidgetKit`)

- **Families:** `systemSmall`, `systemMedium`, `systemLarge` (optional future evaluation of `systemExtraLargePortrait`).
- **Interactivity:** `Button(intent:)` controls bound to shared `AppIntents`.
- **Rendering modes:** Full support for `.fullColor`, `.accented`, and `.vibrant`.
- **Background & mounting:** `.containerBackground(for: .widget)`, `.supportedMountingStyles([.elevated, .recessed])`, and `levelOfDetail` adaptation for compact/ambient contexts.
- **Honest staleness:** No persistent background WebSocket in widgets. Display a clear last-updated timestamp, use `TimelineReloadPolicy` conservatively, and apply `.invalidatableContent()` during active intent execution.

### 7.2 Control Center (`ControlWidgetButton`)

- Uses `ControlWidget` (`SwiftUI`), `ControlWidgetButton`, and `AppIntentControlConfiguration` (`WidgetKit`) paired with a `ControlConfigurationIntent`.
- User configuration: `.promptsForUserConfiguration()` to bind a control to a saved TV profile or action target.
- Runtime UX: `actionLabel` running state, `.disabled` state when unconfigured, `.controlWidgetStatus` for concise feedback, and **short `2–3s` network timeouts** so Control Center never hangs.
- **Button vs. Toggle rule:** Prefer stateless `ControlWidgetButton` over `ControlWidgetToggle` unless a control is backed by a `SetValueIntent` and reliably known TV state.

### 7.3 Personal Team Execution Split (CRITICAL)

Because free Personal Teams lack App Groups (`group.*`) and shared Keychain access groups, extension targets cannot read the main app's private Keychain `client-key` or profile database.

| Action Category | Execution Mode | Personal Team Behavior |
| --- | --- | --- |
| **Open Remote / Open Touchpad** | `supportedModes = .foreground(.immediate)` | Works out of the box; launches directly into target tab |
| **Wake-on-LAN** | `supportedModes = .background` | Works directly in background using static IP + MAC from intent configuration (**no App Group needed**) |
| **Authenticated SSAP Actions** (Mute, Volume, Play/Pause, Screen Off, Power Off, App Launch) | **Default: Foreground Handoff** (`supportedModes = .foreground(.immediate)` or `.foreground(.dynamic)`) | Hands off to main app to execute using private Keychain `client-key`. Paid-team seam (`App Group` + shared Keychain `accessGroup`) enables seamless background execution later |

*Power-user note:* An optional manual `clientKey` field in intent configuration may be considered strictly as an opt-in advanced mode with clear security/UX caveats (never the default).

### 7.4 Extension Permissions Requirement

**`NSLocalNetworkUsageDescription` MUST be declared in BOTH the main app `Info.plist` AND each extension target's `Info.plist`** that initiates LAN traffic (e.g., Wake-on-LAN).

---

## 8. Free Personal Team Limitations

| Limitation | Impact on `RemoteiOS` | Mitigation |
| --- | --- | --- |
| No App Groups (`group.*`) | Extensions cannot share saved TV profile DB with main app | Intent configuration stores minimal WoL target; authenticated SSAP uses Foreground Handoff |
| No shared Keychain access group | Extensions cannot read main app `client-key` | Default Foreground Handoff; `accessGroup: String? = nil` seam ready for paid team |
| No `com.apple.developer.networking.multicast` entitlement | SSDP multicast and broadcast WoL unreliable/blocked | Manual RFC1918 IP entry + optional Bonjour + **unicast UDP port 9 WoL** |
| 7-day provisioning expiry | App stops launching after 7 days until re-signed | Document periodic Xcode re-signing workflow |
| Device Trust & Developer Mode | First install requires enabling Developer Mode and trusting certificate in iOS Settings | Document setup checklist in README |

---

## 9. Simulator vs. Real TV Testing Matrix

| Capability | iOS 27.0 Simulator | Physical iPhone + Real LG webOS TV (< 26) |
| --- | --- | --- |
| `WebOSClient` unit & protocol tests | Yes (mocked transport/clock/keychain) | Optional smoke check |
| Error mapping, backoff, coalescing logic | Yes (deterministic tests) | Verify live feel |
| Liquid Glass visual hierarchy & dark/light modes | Yes | Yes (final specular/contrast check) |
| Dynamic Type (to AX5), VoiceOver, RTL | Yes | Yes |
| Layout across iPhone 18/17 sizes & Dynamic Island | Yes | Yes |
| Self-signed TLS handshake & TOFU pinning | No (mocked only) | **Required** |
| iOS Local Network permission prompt | No | **Required** |
| On-TV pairing prompt & `client-key` roundtrip | No | **Required** |
| Pointer input socket latency, scroll, feel | No | **Required** |
| Tactile haptics (`sensoryFeedback` / UIKit) | No | **Required** |
| Unicast UDP port 9 WoL across ARP aging | No | **Required** |
| Widget & Control Center live LAN / handoff UX | Partial (UI + handoff flow) | **Required** |
| 7-day Personal Team signing & Developer Mode | No | **Required** |

---

## 10. Acceptance Criteria

### Architecture & Build
- [x] Builds cleanly with `Xcode 27.0` (`27A266a`) and `Swift 6.4` strict concurrency with zero warnings/errors.
- [x] Minimum target is `iOS 27.0` with **zero** `#available` checks and **zero** banned deprecated APIs.
- [x] Zero third-party dependencies.
- [x] All protocol/client seams (`WebSocketTransport`, `KeychainStoring`, `WakeOnLANSender`, `TVDiscovering`, clock) are mocked in tests.

### Protocol & Networking
- [x] Manual RFC1918/link-local IPv4 validation rejects public/malformed inputs.
- [ ] `wss://` (3001) connects with constrained self-signed TLS rule; `ws://` (3000) fallback works.
- [ ] Pairing prompt flow saves `client-key` in Keychain and reconnects silently on subsequent launches.
- [x] Diagnostics view never prints, logs, or exports `client-key`.
- [x] Pointer socket coalesces movement at 30–60 Hz and flushes pending moves before clicks/buttons.
- [ ] Wake-on-LAN sends 102-byte magic packet via unicast UDP port 9 with 2–3 retries.
- [ ] Reconnect backoff uses exponential full jitter (`0.5s`–`15s`) and re-subscribes all 4 state URIs.

### UI, Liquid Glass & Accessibility
- [x] 3-tab floating Liquid Glass `TabView` (`Remote`, `Touchpad`, `Apps`) with persistent Remote D-pad deck and swap-aware corner quick-buttons for Color Keys and Numeric Keypad (`M5.67`–`M5.69`).
- [x] Solid black/white backdrop on all tabs and sheets; accent-tinted main controls preserve Liquid Glass and show an accent gradient on press.
- [x] M5 polish (`M5.13`–`M5.18`): isolated single-button press feedback (no cluster-wide illumination), conditional colored-button press treatment, unrounded D-pad arrow edges, proportional D-pad/sliders/`123` keypad, redesigned `Media` cluster with central Play/Pause and Menu/Stop slots, full-width navigation/color rows, stateful Screen Off tint, reliable Mute toggles on Remote and Touchpad, expanded Touchpad surface, and TV app icon loading with fallback.
- [x] Queued UI fixes (`M4.17`–`M4.20`, `M5.37`–`M5.38`): restore missing vertical Volume slider on the Remote tab, restore true Liquid Glass on the Power button, Settings button, and pop-out menu, replace the layout-pushing TV name/`Connected` dropdown with a native SwiftUI floating pop-up that smoothly morphs out of the button without shifting underlying UI, switch `D-Pad | Media | 123` to Apple's default native SwiftUI segmented control with the same default gray resting fill as Settings so Liquid Glass appears on press/drag (matching tab bar), swap the positions of the Power and Settings buttons in the top-right header, and remove the `Apps` title and `Installed apps and HDMI inputs reported by the active TV.` subtitle on the Apps tab.
- [x] Queued QA fixes (`M1.9`–`M1.10`, `M4.11`–`M4.16`, `M5.25`–`M5.36`): handle Screen Off permission and Brightness 404 responses; refine segmented control and TV switcher behavior; complete header color/press and persistent error-pill work; fix Apps press feedback; make Remote fixed-height; unify grouped surfaces; fix light-mode sliders, edge insets, `123`/D-pad stretch, live Settings theme updates, four-pin limit, slider readout/icon placement, and Media color fills.
- [x] Queued post-M5 QA fixes (`M1.11`, `M2.7`, `M4.21`–`M4.22`, `M5.39`–`M5.44`): fix idle remote freeze/unresponsiveness without requiring manual disconnect/reconnect, fix `Scan Local Network` TV discovery, morph the `Living Room / Connected` button itself into the pop-up menu (no lingering button behind it), restore Liquid Glass press feedback on D-Pad arrow segments (matching `OK`), restore responsive Liquid Glass press/hold feedback on Apps cards, smooth out Liquid Glass animation on the Touchpad `Mute` button, remove the redundant Back arrow on Add TV (keeping only `Cancel`), and unify surface/option/message fills in `TV Manager`, Add TV, `Diagnostics`, `No TV configured`, and all similar blocks to match `Settings`.
- [x] Queued follow-up QA fixes & auto-reconnect (`M1.12`–`M1.13`, `M2.8`, `M4.23`, `M5.45`–`M5.49`): map brightness settings `401` responses to safe re-pair guidance; persist and apply Auto-Reconnect to Last TV; aggregate Bonjour browser state and expose Local Network permission guidance; statically audit and harden animation/compositing/layout paths against reported respring risks; persist per-TV app/input metadata and disk-cache icons while refreshing on connection; stabilize the Touchpad quick-action strip and Mute animation; add segment-isolated D-Pad press glints; and reposition Back beside Picture Mode while stretching Home/Inputs/Menu/Info across their row. Real-device checks remain in M7.
- [x] Queued UI polish edits (`M4.24`, `M5.50`–`M5.53`): align `Settings` title opposite `Done` with content shifted up and scroll behavior preserved; tighten vertical padding in `Haptics` and all grouped section cards/cells; split the vertical Volume slider into upper/lower halves with ±1 tap zones and centered `speaker.wave.2.fill` / `speaker.wave.1.fill` icons; move the `Home` button parallel to `Back` immediately left of `Mute`; implement genuine Liquid Glass long-press animation on `Apps` tab tiles (standard native component preferred, custom fallback if needed); and add a `Settings` toggle to swap the Brightness (`Back` + Picture Mode) and Volume (`Mute` + `Home`) slider groups left/right together. Completed 2027-01-01.
- [x] Queued UX, Liquid Glass & UI backlog: `M1.14`, `M5.54`–`M5.55`, and `M5.57`–`M5.60` complete; `M4.25` closed as superseded by `M4.28`; `M4.26` clear-glass D-pad/OK and glass slider tracks visually verified in light/dark on simulator; `M5.56` closed as superseded by `M5.67` (no Media UI; no unverified track-skip SSAP URI invented). `M1.15` real deep-sleep/power behavior and `M3.6` real-TV idle pointer recovery remain hardware-gated under M7.
- [x] Queued Turn-4 UI polish & regression fixes (`M4.27`–`M4.28`, `M5.61`–`M5.63`): duplicate inner `Appearance` label removed; frosted Remote header backing reverted (`ca62b79` → `496de26`); native interactive `.buttonStyle(.glass)` restored on Apps tiles with `Active` badge removed and active `.glassPrimary` token; light-mode D-pad hairline border retained; `Home`/`Mute` resting separation preserved without figure-8 merging (`M5.63` refined/superseded by `M5.65`).
- [x] Queued Turn-5 Liquid Glass polish (`M5.64`–`M5.65`): `M5.64` closed as superseded by `M5.66` (static outer sheen/rim/shadow overlays removed in favor of pure native Liquid Glass); each Remote corner pair (`Mute` + `Home`, `Picture Mode` + `Back`) wrapped in its own `GlassCluster(spacing: 2)` so circles stay separate at rest (`4pt` gap) and stick/merge on press/drag.
- [x] Queued Turn-6 Liquid Glass authenticity & Settings cleanup (`M4.29`–`M4.30`, `M5.66`): inner Settings toggle renamed `In-App Haptics`; both legacy `.ultraThinMaterial` surfaces (`RemoteVerticalSlider` track, `ShellErrorPillBanner`) migrated to native `.remoteGlass(...)` with zero `.ultraThinMaterial` runtime references remaining; static outer overlays removed from Apps tiles so pure `.buttonStyle(.glass(...))` owns the surface.
- [x] Remote simplification & corner quick-buttons (`M5.67`–`M5.69`, completed 2027-01-02): segmented `D-Pad | Media | 123` selector and Media mode removed; permanent D-pad deck with always-visible `Home`/`Back`; `44×44pt` `Color Keys` menu button (`remote.colorMenu`, R/G/Y/B items) near Volume and `123` button (`remote.numericKeypadButton`) near Brightness opening an anchored compact numeric keypad popover; both follow swapped slider sides.
- [x] Queued simulator test hardening (`M7.7`): audit and rewrite slow, buggy, or flaky `xcodebuild` simulator tests (distinct from `swift test`) so they complete quickly and reliably. Completed 2026-12-31: UI tests rewritten and passed 8/8 on repeated iPhone 17e runs (see `PROGRESS.md`).
- [x] M5 revision: no in-tab Remote title/duplicate TV Manager button; four pinned app tiles replace TV summary; vertical brightness (left) and volume (right) sliders with Mute below volume; no 1-step volume buttons or bottom Power Off/Disconnect; Screen Off between channel buttons; circular clickpad D-pad; touchpad dot-grid surface with non-overlapping quick strip; 2-column Apps tiles and Liquid Glass search.
- [x] No nested `.glassEffect`; static cards use grouped semantic fills; soft scroll edges on scrollable lists.
- [ ] Reduce Transparency, Increased Contrast, Reduce Motion, Dynamic Type (AX5 on lists/sheets), VoiceOver (including touchpad direct interaction + quick-action strip), and RTL (hardware clusters LTR) all verified. Simulator automation covers these via `AccessibilityPassUITests` (updated for `M5.67`–`M5.69`); direct unit tests cover haptics throttle/disable/end logic and sensory-feedback gating (37 app unit tests total). Physical-device VoiceOver walkthrough and real tactile haptics remain pending M7.6 hardware verification.

### Extensions & Release
- [x] Home Screen widgets (`small`, `medium`, `large`) and Control Center `ControlWidgetButton` implement the Personal Team execution split (`Open` & authenticated SSAP foreground handoff, configured WoL background).
- [x] `NSLocalNetworkUsageDescription` present in both main app and extension `Info.plist`.
- [x] Full canonical MIT `LICENSE` present; privacy policy states local-only / zero telemetry.
- [ ] All repository docs, comments, identifiers, and commit messages are in English.

---

## 11. Licensing, Privacy & Commit Conventions

### 11.1 MIT License Summary

`RemoteiOS` is licensed under the **MIT License** (switched from GNU AGPL-3.0 on 2027-01-01 to allow seamless App Store publication and external contributions without requiring a CLA):

- **Permissive:** Anyone may use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the software.
- **App Store & contributions:** External pull requests can be accepted directly and published to the Apple App Store without GPL/AGPL DRM conflicts.
- **Notice requirement:** The copyright notice and permission notice must be included in all copies or substantial portions of the software.
- **No warranty:** Software is provided as-is, without warranty of any kind.
- **Source headers:** All source files carry `// SPDX-License-Identifier: MIT`.

*(This is an engineering summary, not legal advice. The exact canonical MIT text is in `LICENSE`.)*

### 11.2 Privacy Stance

- Local network communication only (directly between iPhone and configured LG webOS TV).
- Zero analytics, zero crash-reporting SDKs, zero tracking, zero cloud servers.
- `client-key` stays strictly in the device-only iOS Keychain and is never displayed in diagnostics or logs.

### 11.3 Commit Conventions

All commit messages use English **Conventional Commits**:
- `feat:` — new user-facing or library functionality
- `fix:` — bug fix
- `docs:` — documentation changes
- `refactor:` — code restructuring without behavior change
- `test:` — adding or updating tests
- `chore:` — tooling, skeleton, build config, maintenance

### 11.4 AI Agent Workflow Rules

See [AGENTS.md](AGENTS.md) for the consolidated mandatory rules (iPhone 17e simulator-only builds/tests, physical iPhone 15 restriction, per-task commits, auto-push, banned APIs, Liquid Glass, accessibility, security, and Personal Team rules).
