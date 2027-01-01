# AGENTS.md — AI Agent Rules for RemoteiOS

Single source of truth for mandatory rules, constraints, and workflow conventions consolidated from `SPEC.md`, `PLAN.md`, `PROGRESS.md`, and `docs/M7_DEVICE_VERIFICATION.md`.

---

## 1. Build, Test & Device Target (Mandatory)

- **Build & test target:** Build and run all simulator tests **only** on the **iPhone 17e** simulator (`45EE4E96-9EA9-4E9D-A156-C3CC4AF3CC46`, iOS 27.0 Simulator).
- **Physical iPhone 15 restriction:** **Never touch the user's physical iPhone 15** — no building for it, installing, launching, running tests on it, or targeting it in any command.
- **Package tests:** Run `swift test --package-path Packages/WebOSClient` for TV-free unit tests. Keep timing tests deterministic via the injected clock/sleeper seam (zero real `Task.sleep` waits).
- **Simulator UI tests:** Use `-collect-test-diagnostics never` with `xcodebuild test` when needed to avoid the 600 s simulator sysdiagnose timeout after failing runs. Note that `simctl` requires CoreSimulator IPC outside strict sandbox environments.
- **Toolchain baseline:** `Xcode 27.0` (`27A266a`), `Apple Swift 6.4`, `iOS 27.0` (`24A434`), `TARGETED_DEVICE_FAMILY = 1` (iPhone-only, portrait-first).

```bash
swift test --package-path Packages/WebOSClient

xcodebuild test \
  -project RemoteiOS.xcodeproj \
  -scheme RemoteiOS \
  -destination 'platform=iOS Simulator,id=45EE4E96-9EA9-4E9D-A156-C3CC4AF3CC46'
```

---

## 2. Git Commits & Auto-Push (Mandatory)

- **Per-task commits:** Create a **separate commit for each completed task/item** (e.g., `M5.15`, `M5.50`, `M4.24`). Do not batch multiple unrelated tasks into one commit.
- **Commit format:** English **Conventional Commits** referencing the task ID:
  - `feat:` — new user-facing or library functionality
  - `fix:` — bug fix
  - `docs:` — documentation changes
  - `refactor:` — code restructuring without behavior change
  - `test:` — adding or updating tests
  - `chore:` — tooling, skeleton, build config, maintenance
- **Primary account identity only:** Use **only** the user's primary GitHub-verified account configured in `git config user.name` and `git config user.email` for all commits and pushes. **Never** override author or committer identity with local, placeholder, fabricated, or `noreply` addresses (no `--author`, `GIT_AUTHOR_*`, or `GIT_COMMITTER_*` overrides). Verify `git config user.name` and `git config user.email` before committing.
- **Auto-push:** **Automatically push** every created commit (`git push`) right after committing.
- **Signing hygiene:** Do not commit a personal `DEVELOPMENT_TEAM` ID. Keep `CODE_SIGN_STYLE = Automatic` with no committed Team ID.

---

## 3. Language, Documentation & Licensing

- **English-only policy:** Use English for all documentation, code identifiers, UI base strings (String Catalogs `.xcstrings`), and commit messages.
- **Authoritative tracking:** Keep task IDs, milestones, and status synchronized across [SPEC.md](SPEC.md), [PLAN.md](PLAN.md), and [PROGRESS.md](PROGRESS.md).
- **Verification honesty:** Never mark physical-device or real-TV checks as complete until actually executed with evidence; leave unexecuted M7 items explicitly unchecked.
- **License & headers:** Project is licensed under the **MIT License** (`LICENSE` verbatim) so contributions can be accepted freely and the app can be published to the Apple App Store. Add a copyright notice and `SPDX-License-Identifier: MIT` header to new source files.
- **v1 scope limits:** No iPad/landscape layouts, no additional UI languages/translations, and no webOS 26+ support.

---

## 4. Technical Baseline & Banned APIs

- **Zero third-party dependencies:** Native Apple frameworks only (`Foundation`, `Network`, `Security`, `SwiftUI`, `Observation`, `WidgetKit`, `AppIntents`, minimal `UIKit` solely for high-frequency touchpad haptics and `UIApplication.openSettingsURLString`).
- **Swift 6.4 strict concurrency:** Use `actor` isolation for I/O and state machines (`WebOSClient`, `PointerInputClient`), `async`/`await`, and `@Observable` for UI state (`WebOSStore`).
- **Minimum target:** **iOS 27.0** — call APIs directly with zero legacy OS fallbacks.
- **Framework placement:** `ControlWidget` lives in `SwiftUI`; `ControlWidgetButton`, `ControlWidgetToggle`, and `AppIntentControlConfiguration` live in `WidgetKit`.
- **Enforced banned APIs:**

| Banned Pattern / API | Required Replacement |
| --- | --- |
| `#available(...)` checks & legacy OS fallbacks | Call iOS 27.0 APIs directly |
| `AppIntent.openAppWhenRun` | `AppIntent.supportedModes` |
| `ForegroundContinuableIntent` | `supportedModes = .foreground(.dynamic)` |
| `Text + Text` concatenation | String interpolation inside `Text("...")` |
| `PreviewProvider` | `#Preview` macro |
| `IntentTimelineProvider` | `AppIntentTimelineProvider` |

---

## 5. UI, Liquid Glass & Accessibility Rules

- **Never nest `.glassEffect` inside another `.glassEffect`.**
- Use `GlassEffectContainer(spacing:)` **once per control cluster**.
- **Static surfaces are not glass:** Informational cards, empty-state cards, status/message blocks, Settings rows, TV Manager/Add TV options, and Diagnostics readouts must use the unified grouped semantic fill matching `Settings` (`systemGroupedBackground` / `secondarySystemGroupedBackground`).
- **Backdrop:** Solid pure black (dark mode) or pure white (light mode) on every tab and modal sheet — no backdrop gradients or glow.
- **Colors:** Avoid hardcoded UI colors; use adaptive semantic/theme tokens.
- **Pressed glow policy:** Previous pressed paint-spill / glow feedback is **temporarily disabled** across all buttons (`M4.15`). Keep crisp, artifact-free press states without lingering glow or bleed.
- **Scroll & spacing:** Apply `.scrollEdgeEffectStyle(.soft, for: [.top, .bottom])` on scrollable lists. Follow the strict `4pt` spacing grid and `44×44pt` minimum interactive target.
- **Accessibility:**
  - `accessibilityReduceTransparency`: opaque semantic fills, `1pt` hairline border, `.glassEffect(.identity)`.
  - `colorSchemeContrast == .increased`: strengthen labels, borders, and active tints.
  - `accessibilityReduceMotion`: disable decorative spring morphs and transition slides.
  - Lists/sheets scale cleanly up to Dynamic Type **AX5**.
  - Spatial hardware clusters (D-Pad, Numpad `1–9`/`0`, Media Playback, Color Keys R/G/Y/B, Touchpad axes) remain **LTR** in RTL locales.
- **Testability:** Keep protocol seams (`WebSocketTransport`, `KeychainStoring`, `WakeOnLANSender`, `TVDiscovering`, injectable clock/sleeper) mockable for TV-free testing.

---

## 6. Security, Privacy, Networking & Personal Team Rules

- **Never leak `client-key`:** Never print, log, display, or export `client-key` (including in Diagnostics or error messages). Store it strictly in Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and `accessGroup: String? = nil`.
- **Zero telemetry:** Local network communication only — zero analytics, crash reporting, tracking, accounts, or cloud servers.
- **Strict self-signed TLS rule:** Accept a self-signed certificate **only** when both hold:
  1. `challenge.protectionSpace.host == selectedTVHost` (exact match), AND
  2. `selectedTVHost` is a validated RFC1918 (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`) or link-local (`169.254.0.0/16`) IPv4 literal.
- **Free Personal Team constraints:** No App Groups (`group.*`), no shared Keychain access groups, and no `com.apple.developer.networking.multicast` entitlement.
- **Wake-on-LAN:** Unicast UDP port `9` only (102-byte magic packet, static IPv4 + MAC, 2–3 retries spaced `150–250ms`). Never rely on broadcast/multicast WoL or SSDP.
- **Widget / Control Center execution split:**
  - Open tabs & authenticated SSAP intents: **Foreground Handoff** (`supportedModes = .foreground(.immediate)` / `.dynamic`).
  - Wake-on-LAN: `.background` using intent-configured static IP + MAC with a short `2–3s` timeout.
- **Local Network plist requirement:** Declare `NSLocalNetworkUsageDescription` in **both** the main app `Info.plist` and each extension target's `Info.plist` that performs LAN traffic.
- **Pointer socket ordering:** Coalesce `move` deltas at `30–60 Hz` and flush pending `move` deltas **before** sending `click` or `button` events.
