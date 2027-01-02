# M7.1–M7.5 Physical Device & Real-TV Verification Runbook

> **Status (updated 2027-01-02):** Software audit is complete and a **partial real-TV pass** was executed against an LG `55NANO81A6A.BDRFLJP` at `192.168.0.230` using the iOS Simulator and host protocol scripts (results below). On 2027-01-02, `M3.6` pointer heartbeat/recovery and `M5.67`–`M5.69` Remote corner controls were implemented and verified in the iPhone 17e simulator; the full suite passed **57/57** after fixing the scroll-sensitive Netflix contrast assertion, and the Release simulator build passed with zero warnings/errors. Light/dark screenshots confirm the new Remote deck glass/translucency. Per the user's instruction, builds/installs are **simulator-only** and no further physical-iPhone or real-TV checks were run. Physical-iPhone items (Local Network prompts, real-device Keychain/haptics, 7-day expiry/re-sign, device VoiceOver walkthrough), real-TV idle pointer recovery (`M3.6`), and Always-Ready deep-sleep/power behavior (`M1.15`) stay open in `PROGRESS.md`/`SPEC.md` until executed.

References use paths relative to the repository root. Commands assume `Xcode 27.0 (27A266a)` / `Swift 6.4` / `iOS 27.0` deployment target.

## Execution Log — 2026-12-31 (Real LG TV + iOS Simulator)

**TV identified:** LG `55NANO81A6A.BDRFLJP`, IPv4 `192.168.0.230`, Ethernet/Wi-Fi MACs advertised via UPnP: wired `D0:CD:BF:0F:F1:D4`, Wi-Fi `64:75:DA:4A:2D:18` (`http://192.168.0.230:1745/`).

| Area | Executed check | Result / evidence |
| --- | --- | --- |
| M7.2 TLS | `openssl s_client -connect 192.168.0.230:3001` | LG self-signed chain (`CN=LGE TV SSG`, issuer `LGE SSG Intermediate CA`), SHA-256 `11:C5:B1:C5:90:77:50:AB:B9:DA:2A:66:65:CC:CE:2B:B2:88:A5:83:F4:5A:33:39:E7:1F:87:BF:2F:80:85:52`, valid 2018-03-12 → 2034-08-15. |
| M7.2 endpoints | TCP/HTTP probe of TV ports `3000` and `3001`; app-level `ws://` UI test against local WS/SSAP server on Mac `192.168.0.200:3000` (`testM7MockServerFallbackUI`, **passed 57.2 s**) | Real TV `3001` answered TLS/HTTP; TV `3000` accepted TCP but reset a raw WebSocket upgrade/HTTP probe. The local WS server test verified app `ws://` fallback connects on port 3000 and Diagnostics shows `192.168.0.200:3000`; app-vs-real-TV `ws://` remains unverified on this TV.
| M7.2 TOFU | Simulator UI test against fake TLS server on Mac `192.168.0.200:3001` (`testM7TOFUMismatchAndReset`, **passed 39.3 s**) | First connection pinned cert A; second connection with cert B rejected (`certificate fingerprint changed`); Edit TV → Reset Certificate Pin succeeded; retry accepted and re-pinned cert B (fingerprints A `9ef0a769…83b`, B `c6a474d2…7d4`). |
| M7.2 TOFU (real TV) | Simulator UI test `testM7HardwareTVSmoke` (temporary, **passed 38.3 s** before temp test removal) | Connected to real TV over `wss://192.168.0.230:3001`; Diagnostics showed `192.168.0.230:3001` and the TV fingerprint above; fingerprint persisted after terminate/relaunch. |
| M7.2 bug fix | `WebOSStore` default transports now receive the store's Keychain (`WebOSStore.makeDefaultTransport(keychain:)`) | Previously `URLSessionWebSocketTransport()` was created with `keychain: nil`, which silently disabled TOFU pinning in production. Fixed in `Packages/WebOSClient/Sources/WebOSClient/Client/WebOSStore.swift` + regression test; current `swift test` result below. |
| M7.2/M7.5 bug fix | Screen Off/On now publish confirmed `PowerState` from `WebOSClient.sendCommand` | Previously `WebOSStore.sendCommand` optimistically set `.screenOff` then `syncTVStateFromClient()` overwrote it with stale `.active` unless the TV pushed `getPowerState` (fake-server UI test caught this; real TV passed only because it pushed state). Added `publishPowerState` + regression test `screenCommandsPublishPowerStateTransitions`; fake-server Screen Off/On UI test now passes; `swift test` **266 tests / 20 suites passed**. |
| M7.3 pairing/Keychain | Real-TV simulator test (temporary `testM7HardwareTVSmoke`) | User approved the on-TV prompt; app paired, connected, and after terminate/relaunch auto-reconnected using the Keychain `client-key` without another prompt. |
| M7.3 live volume (protocol + UI) | Mac SSAP client subscribed to `getVolume`, second client called `setVolume(15)`; simulator UI test against local WS server pushed `12 → 15 → 12` | Real TV pushed subscription event `volume: 15, muteStatus: false`; restored to `12`. Simulator app UI displayed initial `12%`, updated live to pushed `15%`, and restored to `12%` (inside `testM7MockServerFallbackUI`). |
| M7.4 pointer socket (protocol + UI) | Requested `getPointerInputSocket` → `wss://192.168.0.230:3001/resources/<token>/netinput.pointer.sock`; fake-server UI test tapped `Info` | Real TV WebSocket handshake `101 Switching Protocols`; sent `type:move` + `type:button name=INFO` frames (0.09 ms send time). Simulator UI test connected pointer socket and server recorded `POINTER_FRAME 'type:button\nname:INFO\n\n'` with no error pill. App-level latency/coalescing feel, scroll direction, flush behavior and haptics remain device-only/pending. |
| M7.5 screen | Real-TV simulator UI (temporary test) + fake-server UI test | Real TV: tapping `remote.screenOffButton` changed app label to `Screen On` and TV power state to `Screen Off`; tapping again returned `Screen Off`/`Active`; direct SSAP `turnOffScreen`/`turnOnScreen` returned `Screen Off`/`Active`. Simulator UI test against local WS server also passed after the `publishPowerState` bug fix. |
| M7.5 brightness/picture mode | Direct SSAP probe with TV's `getSystemSettings`/`setSystemSettings`; simulator UI test against local WS server returning 401 | Real TV: read `brightness: "50"`, `pictureMode: "normal"`; setting `brightness` or `pictureMode` via `ssap://settings/setSystemSettings` returned **`401 insufficient permissions`**; fallback `ssap://com.webos.service.settings/setSystemSettings` returned **`404 no such service or method`**. App UI (fake server): both brightness and Picture Mode 401s produced the error pill with re-pair guidance (summary wording later generalized from “TV denied this settings request” to “TV denied this request” on 2027-01-01). TV values unchanged and restored/left at 50/normal. |
| M7.5 WoL | Sent 3×102-byte magic packet (unicast UDP port 9) to wired MAC after TV entered standby | TV entered standby (~4.7 s after `system/turnOff`, `getPowerState` EOF), then woke to `Active` **1.5 s after the magic packet**. Volume/screen commands work before/after. App Wake TV button end-to-end wake pending paired-app run. |
| M7.1 signing (constrained) | Project signing audit + generated Personal Team profile (`<PERSONAL_TEAM_ID>`) for `com.example.remoteios` | Profile `iOS Team Provisioning Profile: com.example.remoteios`, created 2026-12-31 12:13 UTC, expires **2027-01-07 12:13 UTC** (7 days). A temporary physical-iPhone build/install/launch succeeded before the user's simulator-only instruction; app and test runner were uninstalled, and no further iPhone builds were performed. Full 7-day expiry/re-sign passage remains unverified. |
| M7.6 | `AccessibilityPassUITests` + full simulator validation | **11/11** passed on iPhone 17e (342.9 s) and iPhone 18 Pro (346.9 s); Release simulator build clean. Device VoiceOver/haptics walkthrough excluded by simulator-only constraint. |
| M7.7 | Rewritten UI tests | **8/8** passed in two isolated runs on iPhone 17e on 2026-12-31 (162.9 s / 210.8 s test session; baseline 266 s; suite has since grown to 9 non-accessibility UI tests with `M5.53`). |
| M7.2 fresh host probe (2027-01-01) | `ping`, `openssl s_client`, TCP `3000`/`3001`, RFC6455 upgrade probe to `3000`, UPnP `:1745` | TV reachable (3/3 ping, ~5.8 ms avg). TLS leaf SHA-256 again `11:C5:B1:C5:90:77:50:AB:B9:DA:2A:66:65:CC:CE:2B:B2:88:A5:83:F4:5A:33:39:E7:1F:87:BF:2F:80:85:52` (valid to 2034-08-15). TCP `3000`/`3001` accepted; port `3000` reset a valid WebSocket upgrade with no HTTP response. UPnP `:1745` refused at probe time (prior 2026-12-31 UPnP MAC/model data in this log remains historical). Simulator iPhone 17e booted with `com.example.remoteios` v0.1.0 installed. |
| M7.1 signing refresh (2027-01-01) | Provisioning-profile metadata check on host | App profile creation 2026-12-31 12:13 UTC, expires **2027-01-07 12:13 UTC**; extension profile expires **2027-01-07 12:12:58 UTC**; UI-test runner profile expires **2027-01-07 12:16:21 UTC**. Project still has `CODE_SIGN_STYLE = Automatic`, zero committed `DEVELOPMENT_TEAM` entries, zero entitlements/App Groups. Device Developer Mode/trust/expiry/re-sign checks remain unexecuted. |
| M7.5 screen 401 fix (2027-01-01) | Package regression tests after `WebOSClient.sendScreenCommand` mapping | `.screenOff`/`.screenOn` TV `401` now throws `.authorizationRequired(code: 401, message:)`, preserves the saved `client-key`, and leaves published `powerState` unchanged; non-401 errors remain `.tvError`. UI authorization summary generalized to “TV denied this request” with unchanged re-pair guidance. Added 3 package tests (`screenOffAuthorizationFailure…`, `screenOnAuthorizationFailure…`, `screenCommandNonAuthorizationFailure…`); package suite **269 tests / 20 suites passed**. |
| M7.4 haptics tests (2027-01-01) | Direct unit tests for `TouchpadHapticEngine` and `RemoteSensoryFeedbackModifier` | Added 5 tests: 45 ms move-tick throttle with injected clock, disabled suppression/re-enable reset, `end()` throttle reset, and sensory-feedback emission gating/condition semantics. `RemoteiOSUnitTests` target passed **37/37** on iPhone 17e simulator. Tactile feel and real-device haptics toggle remain physical-iPhone checks. |
| Independent verification (2027-01-01) | Separate verification subagent re-ran package tests, Xcode unit tests, UI tests, accessibility pass, Release simulator build, and static hygiene checks | **PASS.** Package tests **269/20 suites**; Xcode unit target **37/37**; UI tests split **9/9** (`RemoteiOSUITests` 2 + `M5FlowUITests` 7) and `AccessibilityPassUITests` **11/11** → full current simulator suite **57/57**; Release simulator build succeeded with **0 warnings/errors**; plist/pbxproj/xcstrings lint, banned-API scan, SPDX headers, automatic signing/no Team ID/no entitlements, and no secret/untracked files all passed. |
| Final backlog verification (2027-01-02) | iPhone 17e package/UI/full-suite/Release/light-dark visual pass | **PASS.** Package suite **281 tests / 20 suites**; full iPhone 17e simulator suite **57/57** (37 unit + 9 non-accessibility UI + 11 accessibility) with the final contrast scroll fix; Release simulator build succeeded with **0 warnings/errors**; JSON/plist lint, banned-API, `.ultraThinMaterial`, and no-legacy-API scans passed. `M3.6` real-TV idle recovery and `M1.15` real deep-sleep/power behavior remain hardware-blocked and unchecked.

**Remaining open items after this partial pass:** physical-iPhone Local Network prompts (app + extension), real-device Keychain persistence/7-day expiry/re-sign, physical-device pointer feel/haptics/VoiceOver, real-TV paired-app checks not yet run without simulator prompt (real-TV app `ws://` fallback if supported by firmware, real-TV app-level brightness/picture-mode 401 banner confirmation, real-TV paired-app live-volume UI sync, real-TV Wake TV button end-to-end wake, fresh re-pair for screen 401 guidance), hardware reconnect-backoff/subscription recovery, and any TV firmware-specific model versions beyond `55NANO81A6A`. (Simulator/local-server UI tests now exercise ws fallback, live volume UI updates, Info pointer dispatch, Screen Off/On, and 401 re-pair guidance; new unit tests cover screen 401 mapping and haptics logic.)

## 0. Evidence Log (fill on hardware)

| Field | Value |
| --- | --- |
| Test date / tester | |
| Xcode / Swift version | |
| iPhone model / iOS version | |
| LG TV model / webOS version | |
| TV network (subnet / router / DHCP reservation) | |
| Host IP / port / scheme (`wss://`:3001 or `ws://`:3000) | |
| Apple ID Personal Team ID / signing style | |
| Initial install date/time | |
| Personal Team expiry (install + 7 days) | |
| Re-sign date / result | |
| Local Network permission state (app / extension) | |
| Evidence location (screen recordings, screenshots, Diagnostics export, `openssl` fingerprint) | |

**Preconditions for all items**

- [ ] iPhone and TV are on the same non-isolated LAN (no client isolation / guest Wi-Fi AP isolation).
- [ ] TV has a DHCP reservation/static IPv4 address and its MAC address is recorded (required for WoL and profile).
- [ ] Mac has Xcode 27.0 installed, a signed-in Apple ID, and a free Personal Team selected.
- [ ] TV is an LG webOS TV below webOS 26 (target test TV: webOS 25 `10.3.2-34`).

---

## 1. M7.1 — Developer Mode, Device Trust, and 7-Day Personal Team Signing

### What the repository currently configures

- All app/extension/test targets use `CODE_SIGN_STYLE = Automatic`; **no `DEVELOPMENT_TEAM` is committed** (`RemoteiOS.xcodeproj/project.pbxproj`: app target configs around lines 231/303, extension target around lines 210/396, test targets around lines 323/467/482/596).
- Bundle identifiers:
  - Main app: `com.example.remoteios`
  - Widget/Control Center extension: `com.example.remoteios.controls` (must remain prefixed by the app bundle ID)
  - Unit tests: `com.example.remoteios.unittests`
  - UI tests: `com.example.remoteios.uitests`
- The widget/Control Center extension is embedded via the “Embed Foundation Extensions” copy phase into `PlugIns` (`RemoteiOS.xcodeproj/project.pbxproj`: lines 147–154, 582).
- Main app `Info.plist` declares `NSAllowsLocalNetworking`, Bonjour service types, `NSLocalNetworkUsageDescription`, and the `remoteios` URL scheme (`App/App/Info.plist`: lines 22–46). Extension `Info.plist` declares `NSLocalNetworkUsageDescription` (`Controls/Widgets/Info.plist`: lines 28–29).
- No `.entitlements` files, App Groups, shared Keychain access groups, multicast entitlement, or push entitlements exist in the repository.

### Setup and build steps

- [ ] In Xcode, open **Settings → Accounts** and add the Apple ID used for the free Personal Team.
- [ ] Open `RemoteiOS.xcodeproj`. For both the **RemoteiOS** app target and the **RemoteiOSControls** extension target, set **Signing & Capabilities → Team** to the same Personal Team and leave **Automatically manage signing** enabled. (Setting `DEVELOPMENT_TEAM` in Xcode is preferred; do not commit a personal Team ID unless intended.)
- [ ] If the bundle IDs are already registered to another team, choose unique reverse-DNS IDs. If the app ID changes, change the extension ID so it still starts with the app ID.
- [ ] On the iPhone: **Settings → Privacy & Security → Developer Mode → On**, then restart and confirm. (iOS requires Developer Mode for development-signed apps.)
- [ ] Connect the iPhone, trust the Mac when prompted, and enable the device in Xcode’s Devices window if requested.
- [ ] When physical-device builds are permitted, build and install from Xcode with the iPhone selected and the Personal Team configured on both app and extension targets (the simulator destination does not exercise Personal Team provisioning). **Do not run physical-iPhone device builds under the current simulator-only constraint.**
- [ ] On first launch, trust the developer certificate: **Settings → General → VPN & Device Management → Apple Development: <Apple ID> → Trust**.

### 7-day expiry workflow

- [ ] Record install time and expiry time (`install + 7 days`). A free Personal Team provisioning profile expires after 7 days; after expiry the app stops launching until re-signed.
- [ ] Before/at expiry, connect the iPhone to the Mac and re-run the app from Xcode (or rebuild/install with `-allowProvisioningUpdates`) **without deleting the app**.
- [ ] Confirm after re-signing that saved TV profiles, App Settings, and Keychain-backed `client-key` pairing still work (launch and reconnect without a new TV prompt).
- [ ] Confirm the widget and Control Center extension still appear/launch after re-signing.

### Evidence to capture

| Check | Result | Evidence |
| --- | --- | --- |
| Personal Team selected for app + extension | | Xcode Signing screenshot |
| Device trusts Mac / Developer Mode enabled | | Settings screenshots |
| App installed and launches on iPhone | | Screen recording / screenshot |
| Widget renders and Control Center control appears | | Home Screen / Control Center screenshot |
| App stops at expiry (or note exact observed behavior) | | Error dialog / console |
| Re-sign at expiry and launch succeeds | | Install/re-sign timestamps |
| Profiles + Keychain pairing survive re-sign | | Reconnect without TV prompt |

---

## 2. M7.2 — Local Network Permission, `wss://` TLS, `ws://` Fallback, TOFU Pinning/Reset

### What the repository currently implements

- **Local Network permissions (app):** `NSLocalNetworkUsageDescription` and `NSBonjourServices` (`_webos._tcp`, `_lg-smart-device._tcp`, `_lge-ssap._tcp`) are in `App/App/Info.plist`: lines 39–46; `NSAllowsLocalNetworking = true` is at lines 33–37.
- **Local Network permissions (extension):** `Controls/Widgets/Info.plist`: lines 28–29. The extension uses unicast UDP WoL (no Bonjour services required).
- **Bonjour scan:** `Packages/WebOSClient/Sources/WebOSClient/Networking/BonjourTVBrowser.swift` (multiple service types, endpoint resolution/cancellation, aggregated browser state). UI guidance in `App/Features/TVManager/TVManagerSheet.swift`: around lines 543–593; `App/App/ShellComponents.swift`: line 127.
- **Endpoint validation:** `URLSessionWebSocketTransport.validateEndpoint` (`Packages/WebOSClient/Sources/WebOSClient/Transport/URLSessionWebSocketTransport.swift`) allows only `ws`/`wss`, a valid port, exact host match to the selected profile, and a validated private/link-local IPv4 literal. `ws://` uses no TLS delegate certificate decision; `wss://` installs `LocalTLSDelegate`.
- **Strict self-signed trust + TOFU pinning:** `LocalTLSDelegate` / `LocalTLSTrustEvaluator` (`Packages/WebOSClient/Sources/WebOSClient/Transport/LocalTLSDelegate.swift`):
  - Accepts a self-signed certificate only when `challengeHost == allowedLocalHost` and the host is a private/link-local IPv4 address.
  - Computes the leaf certificate SHA-256 hex fingerprint with CryptoKit.
  - When pinning is enabled and no pin exists, stores the fingerprint in Keychain under `tls-pin|<host>` (`TLSPinning.defaultAccountPrefix`).
  - Rejects a changed fingerprint with “TV certificate fingerprint changed; reset trust in TV Manager to re-pair”.
  - Rejects if the pin cannot be read from or written to Keychain.
- **Pin reset UI:** Edit TV → Certificate Pin card → **Reset Certificate Pin** (confirmation alert), only shown for an existing profile with TLS enabled (`App/Features/TVManager/ProfileEditorView.swift`: reset card lines 462–494, action lines 328–344; identifier `tvManager.editor.resetPin`, result `tvManager.editor.resetPinResult`). It calls `WebOSStore.resetCertificatePin(for:)` (`Packages/WebOSClient/Sources/WebOSClient/Client/WebOSStore.swift`: lines 605–614), which deletes only the `tls-pin|<host>` account.
- **Diagnostics:** `WebOSStore.makeDiagnosticsSnapshot()` reads the stored pin for display (`WebOSStore.swift`: lines 568–602) and never reads/exposes `client-key`. Diagnostics UI (`App/Features/TVManager/DiagnosticsView.swift`) shows endpoint, scheme, last error code, latency, reconnect attempt, certificate fingerprint, and redacted copy output.
- **TV-hosted app icon TLS:** `App/Features/Apps/TVAppIconLoader.swift`: lines ~94–119 reuses `LocalTLSDelegate` with `enableTOFUPinning: false` for same-host private/link-local icon fetches.

### Hardware verification steps

**A. Local Network permission prompt**

- [ ] Fresh-install the app (or reset Location & Privacy / delete and reinstall), launch it, and add a TV profile with the TV’s IPv4 address. Trigger **Scan Local Network** in TV Manager as well.
- [ ] Confirm the iOS Local Network prompt appears with the app’s usage description and verify **Allow**.
- [ ] Deny the prompt on a second fresh install and confirm the UI surfaces `Local Network permission is required. Enable it in Settings.` (and the TV Manager guidance text); then enable RemoteiOS under **Settings → Privacy & Security → Local Network** and confirm scanning/connecting works.
- [ ] Add the **Wake TV** Control Center control / widget, trigger it, and record whether the extension prompts separately for Local Network access. Confirm it can send unicast WoL to the TV when the app is not foregrounded. (If the extension prompt does not appear, record that behavior; the plist key is still required.)
- [ ] Run **Scan Local Network** on the same LAN. If no TV appears, capture the on-screen guidance; note that not all LG TVs advertise over Bonjour—manual IP entry must still work. Record whether the TV’s advertisement was visible.

**B. `wss://` self-signed TLS on port 3001**

- [ ] Add/edit a profile with TLS on (`wss://`), port `3001`, valid IPv4 host and name.
- [ ] Connect and approve the pairing prompt on the TV.
- [ ] Open TV Manager → **Diagnostics** and confirm:
  - endpoint is `<tv-ip>:3001`, scheme is `wss`,
  - connection state is `connected`,
  - a 64-char lowercase SHA-256 certificate fingerprint is shown (not `None`),
  - latency is populated.
- [ ] Optionally independently compare the TV certificate fingerprint, e.g.:
  ```sh
  openssl s_client -connect <tv-ip>:3001 </dev/null 2>/dev/null \
    | openssl x509 -noout -fingerprint -sha256
  ```
  The app displays the leaf DER SHA-256 hex; confirm the values correspond. (Record any difference in formatting only.)
- [ ] Confirm the Diagnostics copy output contains no `client-key`/secret and the UI never prints a key.

**C. `ws://` plaintext fallback on port 3000**

- [ ] Add a second profile (or edit the existing one) with TLS off, port `3000`.
- [ ] Connect, verify pairing/approval succeeds and Diagnostics shows scheme `ws` and endpoint `<tv-ip>:3000`.
- [ ] Verify remote controls and subscriptions work over `ws://`; confirm no TLS pin is required/used for plaintext.

**D. TOFU pinning and reset**

- [ ] With a pinned `wss://` profile, verify Diagnostics shows the fingerprint from step B.
- [ ] Verify pinning behavior on certificate change. On a real TV this normally requires the TV’s certificate to change (for example after resetting/reinstalling TV firmware); record the real-device result if feasible. A reproducible synthetic check can be done against a Mac on the same LAN acting as a self-signed TLS endpoint on a private IPv4 address:
  1. Create self-signed cert A, serve TLS on port 3001, add a TV profile pointing to the Mac’s LAN IP with TLS on, and attempt to connect. The TLS layer pins cert A’s fingerprint even if the WebSocket upgrade subsequently fails; verify the fingerprint appears in Diagnostics/Keychain pin reset flow.
  2. Replace the endpoint with self-signed cert B (same IP/port) and attempt to connect; confirm the app rejects with the certificate-fingerprint-changed message and does **not** silently trust B.
  3. Edit TV → **Reset Certificate Pin** → confirm the alert; verify the success message `Certificate pin reset`; reconnect and verify cert B is now accepted/pinned (or the TLS error is gone and any remaining error is at the WebSocket/SSAP layer).
- [ ] Record the exact error text shown when a changed fingerprint is rejected, and confirm that reset only clears the pin for that TV host (other profiles’ pins remain).

### Evidence to capture

| Check | Result | Evidence |
| --- | --- | --- |
| App Local Network prompt shown (and usage string) | | Screenshot |
| Denied → guidance → enabled → scan/connect works | | Screen recording |
| Extension Local Network prompt / WoL works | | Control Center screenshot/recording |
| `wss://`:3001 handshake + fingerprint in Diagnostics | | Diagnostics screenshot + openssl output |
| Pairing/control works over `ws://`:3000 | | Diagnostics screenshot |
| TOFU pin persists across app relaunch | | Relaunch Diagnostics screenshot |
| Changed cert rejected with reset guidance | | Screenshot |
| Reset pin succeeds and re-trusts | | Screenshot / Diagnostics |

---

## 3. M7.3 — On-TV Pairing, Keychain Persistence, Reconnect Backoff, Subscription Recovery, Live Volume

### What the repository currently implements

- **Pairing prompt & registration:** `WebOSClient.performRegistration(for:)` (`Packages/WebOSClient/Sources/WebOSClient/Client/WebOSClient.swift`: lines 397–437) sends `register` with `pairingType: "PROMPT"` and the saved `client-key` if present; waits up to `pairingTimeoutSeconds = 60s` (`WebOSClientConfiguration` defaults). A rejected saved key deletes only that profile’s Keychain item and throws `.clientKeyExpired`; a new `client-key` is saved on success. `RegistrationPayload.defaultPermissions` (`Packages/WebOSClient/Sources/WebOSClient/Protocol/RegistrationPayload.swift`: lines 7–36) includes audio, power, screen, input, TV channel, and settings permissions.
- **Keychain persistence:** `KeychainClientKeyStore` / `KeychainQueryBuilder` (`Packages/WebOSClient/Sources/WebOSClient/Storage/KeychainClientKeyStore.swift`): service default `com.example.remoteios.webos`, account `${profile.id.uuidString}|${host}` (`TVProfile.keychainAccount`, `Models/TVProfile.swift`: lines 46–48), accessibility `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (lines 41, 161), optional paid-team `accessGroup` seam defaults to `nil` (Personal Team). Secrets are never logged; errors carry status only.
- **Reconnect policy:** `ReconnectPolicy` (`Packages/WebOSClient/Sources/WebOSClient/Client/ReconnectPolicy.swift`): base `0.5s`, cap `15s`, max `8` attempts, full jitter (`random * upperBound`). `WebOSClient.scheduleReconnect` (lines 817–888) emits `.reconnecting(attempt:nextDelaySeconds:)`, tears down zombie loops, and stops on manual disconnect/non-retryable errors.
- **Keepalive/idle recovery:** defaults `keepaliveIntervalSeconds = 15`, `keepaliveTimeoutSeconds = 5`; failed keepalive ping triggers reconnect (`WebOSClient.performKeepalivePing` around lines 356–390). A timed-out command probes health immediately.
- **Subscription recovery:** `SSAPURI.defaultSubscriptions` (`Protocol/SSAPURI.swift`: lines 48–55) = `getVolume`, `getForegroundAppInfo`, `getPowerState`, `getCurrentChannel`; `restoreSubscriptions(generation:)` (`WebOSClient.swift`: lines 624–640) re-subscribes all registered URIs after reconnect, then explicitly fetches `getVolume` when volume is still `nil`.
- **Live volume sync:** `WebOSClient.applyStateUpdate` handles `getVolume` (`WebOSClient.swift`: lines 642–670), reading `volume` and nested `volumeStatus` (`volume`, `muteStatus`, `muted`). `WebOSStore.applyTVState` (`WebOSStore.swift`: lines 223–250) publishes `tvState.volume` and `effectiveIsMuted`; Remote slider/mute UI binds to `store.tvState.volume` and `store.toggleMute()`.
- **Lifecycle/auto-reconnect:** `WebOSStore.bootstrap` (lines 121–135), `handleLifecycleChange` (lines 740–790), and `RemoteiOSApp.swift` (lines 54–113) disconnect on background, reconnect on foreground for the last successful profile when `autoReconnectToLastTV` is enabled, and guard one-shot startup reconnect.

### Hardware verification steps

- [ ] Fresh profile: add a TV, start connection, confirm the on-TV pairing prompt appears (exact TV wording/remote approval) and that the in-app 60-second countdown runs; approve on TV and confirm the app transitions to connected.
- [ ] Confirm Keychain persistence:
  - [ ] Force-quit the app (swipe up) and relaunch; confirm auto-reconnect succeeds **without** a new TV pairing prompt (saved `client-key` reused) and the profile appears active.
  - [ ] Lock/unlock the iPhone once and repeat launch/reconnect; confirm it works with `AfterFirstUnlockThisDeviceOnly`.
  - [ ] (If practical) reboot the iPhone, unlock it, and launch the app; confirm reconnect works.
- [ ] Confirm rejected/expired key handling: remove RemoteiOS from the TV’s paired-device list (or re-register on TV), then reconnect. Record whether the app surfaces “Saved pairing expired. Pair again.”, deletes only that TV’s key, and re-pairs cleanly after approval.
- [ ] Confirm reconnect backoff:
  - [ ] While connected, break connectivity (unplug TV Ethernet/Wi-Fi or temporarily block phone-to-TV traffic) without manually disconnecting.
  - [ ] Observe the app state **Reconnecting…** and Diagnostics `reconnectAttempt` progression; measure approximate delays (0.5s → 1s → 2s → 4s → … capped 15s with jitter). Restore connectivity and confirm automatic recovery and state `connected`.
  - [ ] Manually tap Disconnect during a reconnect/backoff and confirm reconnection stops rather than continuing in the background.
  - [ ] Leave the app idle past the keepalive interval (15s) and verify a command still works afterward (or auto-recovers without manual disconnect/reconnect).
- [ ] Confirm subscription recovery and live volume:
  - [ ] On the TV’s physical remote, change volume up/down and mute/unmute; confirm the app’s Volume slider/readout and Mute state update live via `getVolume` without app interaction.
  - [ ] Change the foreground app on the TV and confirm the Apps active foreground indicator updates.
  - [ ] After triggering a reconnect, repeat volume changes from the physical remote and confirm subscriptions were restored (live updates resume automatically).
  - [ ] Change channel on the TV (if the TV reports channel state) and confirm current channel state updates where shown.
- [ ] Confirm Diagnostics never exposes a `client-key`: inspect the Diagnostics screen and tap Copy; verify fields are limited to state/endpoint/scheme/error code/latency/reconnect attempt/fingerprint. Do not screenshot secret material elsewhere.
- [ ] Confirm Always-Ready / deep-sleep behavior (`M1.15`):
  - [ ] Enable **Always Ready** in the TV profile editor (`tvManager.editor.alwaysReady`), connect, and leave the app foregrounded; put the TV in Always-Ready/deep-sleep standby and verify the saved session stays usable or reconnects silently as designed without a reconnect banner.
  - [ ] While connected, power the TV off and back on from the app; confirm the power state/UI reflects the TV and that commands continue working after wake/reconnect.
  - [ ] Background and foreground the app while the TV is in deep sleep; confirm the silent foreground reconnect restores the session without a modal/banner or duplicate pairing prompt.

### Evidence to capture

| Check | Result | Evidence |
| --- | --- | --- |
| On-TV pairing prompt + 60s countdown | | Video/screenshot |
| Relaunch auto-connect without TV prompt | | Video/screenshot |
| Reboot/unlock reconnect | | Notes |
| Removed pairing → clientKeyExpired guidance → re-pair | | Screenshot |
| Backoff attempt/delay log + recovery | | Screen recording / Diagnostics |
| Manual disconnect cancels reconnect | | Screen recording |
| Idle >15s command still works | | Screen recording |
| External-remote volume/mute sync live | | Video showing TV remote + app |
| Volume sync works after reconnect | | Video |
| Diagnostics contains no client-key | | Copy output |
| Always-Ready deep-sleep connect/power toggle | | Screen recording / notes |

---

## 4. M7.4 — Touchpad Pointer Socket, Coalescing, Scroll, Flush-Before-Click, `Info`, Haptics

### What the repository currently implements

- **Pointer socket lifecycle:** `PointerInputClient` (`Packages/WebOSClient/Sources/WebOSClient/Transport/PointerInputClient.swift`) obtains a fresh socket path through `WebOSClient.requestPointerSocketPath()` (`getPointerInputSocket`), opens a secondary WebSocket, observes primary connection states, invalidates on non-connected states, and automatically re-fetches/reconnects when active (lines 221–236, 650+). `WebOSStore.sendCommand` retries a pointer-button command once if the idle pointer socket closed (`WebOSStore.swift`: lines 425–450). For `M3.6`, `PointerInputClient` also runs an idle liveness watchdog (`PointerInputConfiguration.idlePingIntervalSeconds` default `10s`, `pingTimeoutSeconds` default `5s`): it starts after connect, postpones on outbound activity, races `ping()` with a timeout, invalidates the dead socket on failure/timeout, and performs one automatic fresh-path reconnect (with no reconnect loops; cancelled on stop/disconnect/observation end). Deterministic tests cover all paths with the injected sleeper seam.
- **Coalescing:** `PointerInputConfiguration.updateRateHz` is clamped to `30...60` (default 60) and converts to `moveIntervalSeconds` (`PointerInputClient.swift`: lines 20–45, 239–246, 412–470). Move deltas accumulate while a tick is pending and are sent in one frame; discrete operations flush pending moves synchronously first (`click`, `scroll`, `button` lines 248–275, 467–492). Outbound frames drain through a FIFO writer so ordering survives actor reentrancy/suspended sends.
- **Wire protocol:** `PointerMessageCodec` (`Protocol/PointerMessageCodec.swift`) encodes strict LF-only `type:move/click/scroll/button` frames ending in `\n\n`; button names must be 1–64 uppercase ASCII `A-Z 0-9 _`.
- **UI gestures:** `TouchpadGestureSurface` (`App/Features/Touchpad/TouchpadGestureSurface.swift`: lines 256–380) uses a one-finger pan for pointer movement, tap for click, and two-finger pan for scroll; `TouchpadTabView` scales deltas by `touchpadSensitivity` (0.5–2.0), applies `invertTouchpadScroll` to `dy` (lines 233–283), and exposes direct touch accessibility with hint “Activate to control the pointer directly” (`TouchpadGestureSurface.swift`: lines 78–79).
- **Haptics:** SwiftUI `RemoteSensoryFeedback` (`App/DesignSystem/Haptics.swift`: lines 9–108) respects the Settings `hapticsEnabled` toggle. Touchpad uses `TouchpadHapticEngine` (lines 112–224): reusable UIKit `UIImpactFeedbackGenerator`/`UISelectionFeedbackGenerator`, move ticks throttled to 45 ms, click selection cue, release impulse; enabled/prepared on appear and responds to Settings changes (`TouchpadTabView.swift`: lines 78–88). Buttons use `.remoteSensoryFeedback(.press, ...)` and sliders use `.release` feedback.
- **`Info` button:** Remote UI button `remote.button.info` (`App/Features/Remote/RemoteTabView.swift`: lines 774–782) sends `.info`; `RemoteCommand.pointerButtonName` maps `.info -> "INFO"` (`Models/RemoteCommand.swift`: line 99); dispatch goes over `PointerInputClient` as `type:button\nname:INFO`.

### Hardware verification steps

- [ ] Connect to the TV, switch to the Touchpad tab, and verify pointer movement responds smoothly with no visible lag spikes or drift; test small slow drags and fast flicks.
- [ ] Verify coalescing feel: continuous dragging should not queue up stale motion after the finger stops; check responsiveness at the default 30–60 Hz.
- [ ] Verify one-finger tap clicks at the pointer location; verify drag-then-tap (flush-before-click) clicks at the final dragged position, not the pre-drag position.
- [ ] Verify two-finger scroll direction; toggle **Settings → Invert Scroll Direction** and confirm direction reverses immediately. Check vertical and horizontal scroll where the TV supports it.
- [ ] Adjust **Touchpad Sensitivity** (low/high) and confirm pointer travel distance changes proportionally without erratic jumps.
- [ ] Verify the quick-action strip Back/Home/Mute works and never overlaps the gesture surface.
- [ ] Tap **Info** (`i` circle) in the Remote navigation row and confirm the TV shows program/input information. Also test Info from a pointer-unavailable state (if reproducible) and record exact UI error; see software gap note below.
- [ ] Verify haptics on a physical iPhone (simulator does not produce tactile feedback):
  - [ ] Move ticks feel light and throttled (not buzzing on every touch sample).
  - [ ] Tap click and release cues feel distinct.
  - [ ] Toggle **Settings → Haptics** off and confirm all haptic feedback stops (including Touchpad and buttons/sliders); toggle back on and confirm it resumes.
- [ ] Confirm the pointer socket recovers after TV sleep/wake or a primary reconnect: return to Touchpad and verify pointer movement/click works without manually restarting the app.
- [ ] Confirm idle pointer-heartbeat recovery (`M3.6`): leave the Remote idle for well over `10s` (with the TV still connected), then press D-Pad segments, `Home`, and `Back` and confirm every press reaches the TV. If the TV drops the idle pointer socket, verify the watchdog invalidates/reconnects with a fresh pointer path and navigation resumes without manually leaving the screen; record timing and any visible error.

### Evidence to capture

| Check | Result | Evidence |
| --- | --- | --- |
| Pointer latency/feel during drag | | Screen recording |
| Coalescing: no stale movement after stop | | Screen recording |
| Tap click + drag-then-tap position | | Screen recording |
| Scroll direction + invert toggle | | Screen recording |
| Sensitivity low/high | | Notes / recording |
| Info button opens TV info | | TV screen photo/video |
| Move tick / click / release haptics | | Tester notes (device only) |
| Haptics toggle off/on | | Tester notes |
| Pointer recovers after reconnect | | Screen recording |
| Idle pointer-heartbeat recovery (D-pad/Home/Back after >10s idle) | | Screen recording / notes |

---

## 5. M7.5 — Unicast UDP Port 9 WoL, Screen Off/On, Brightness, Picture Mode

### What the repository currently implements

- **WoL packet & retries:** `UnicastWoLClient` (`Packages/WebOSClient/Sources/WebOSClient/Networking/UnicastWoLClient.swift`):
  - `MagicPacketBuilder` builds exactly 102 bytes (`6 × 0xFF` + `16 × MAC`) and validates MAC via `IPAddressValidator.parseMACAddress`.
  - Destination host uses strict unicast private/link-local validation (`validateUnicastLocalIPv4`), rejecting network/broadcast suffixes, public addresses, and IPv6.
  - `sendMagicPacket` (lines 230–292): `retries` is total attempts clamped to `2...3` (default 3); interval clamped to `0.15...0.25s` (default 0.2s); default UDP port `9`; stops immediately on `localNetworkPermissionDenied`/cancelled; throws the last error if all attempts fail.
  - `NetworkUDPDatagramSender` (lines 32–110) uses `NWConnection` over `NWParameters.udp` (single unicast datagram, no multicast entitlement). Only `EPERM`/`EACCES` map to `.localNetworkPermissionDenied`; reachability failures map to `.wakeOnLANFailed`.
- **WoL app wiring:** `WebOSStore.wakeTV()` (`WebOSStore.swift`: lines 533–560) requires active profile + valid MAC, uses the profile’s IPv4 host and UDP port 9, and passes `wakeOnLANRetries` (set from Settings `2`/`3` options; UI at `App/Features/Settings/SettingsSectionViews.swift` around lines 705–736; `RemoteTabView` Wake button visible when a MAC exists). Extension background WoL uses the same validation/client (`Controls/Intents/WakeTVIntent.swift`).
- **Screen Off/On:** `RemoteCommand.screenOff`/`.screenOn` send `ssap://com.webos.service.tvpower/power/turnOffScreen` and `turnOnScreen` with `standbyMode: "active"` (`WebOSClient.swift`: lines 293–304; `SSAPURI.swift`: lines 37–38). Registration manifest includes `CONTROL_TV_SCREEN`, `CONTROL_TV_STANBY`, `CONTROL_POWER`, `CONTROL_DISPLAY`, `CONTROL_AUDIO`, `WRITE_SETTINGS`, etc. (`RegistrationPayload.swift`). The Remote button toggles based on `tvState.powerState == .screenOff`, and its visibility is controlled by `settings.showScreenOffButton` (default on).
- **Brightness + 404/401 handling:** `.setBrightness` clamps `0...100` and calls `sendSettingsUpdate` with `category: "picture"`, `settings.brightness` (`WebOSClient.swift`: lines 305–350). Primary URI `ssap://settings/setSystemSettings`; on `404` / “no such service” it retries `ssap://com.webos.service.settings/setSystemSettings` (`SSAPURI.swift`: lines 40–42); if both return 404/no service it maps to `.unsupportedOnModel`; a `401` from either maps to `.authorizationRequired` with re-pair guidance and **does not delete the saved client key** (`WebOSError.swift`; `ShellComponents.swift` error summary). The slider sends the rounded 0–100 value on drag release (`RemoteVerticalSlider` in `RemoteControlComponents.swift`; `RemoteTabView.swift`: brightness slider around lines 567–615/1138–1156); VoiceOver adjustable actions step by 5%.
- **Picture mode presets:** `.setPictureMode` sends the same `category: "picture"` / `settings.pictureMode` with preset raw values (`cinema`, `normal`, `vivid`, `eco`, `sports`, `game`, `filmMaker`) via `sendSettingsUpdate`, including fallback/401/404 handling (`RemoteCommand.swift`: lines 6–28, 83; `WebOSClient.swift`: lines 307–330). Remote Menu exposes presets from `PictureMode.allCases` and shows the active preset from `tvState.pictureMode` (`RemoteTabView.swift`: lines 614–649).

### TV setup before testing

- [ ] Assign the TV a static IP or DHCP reservation and record its MAC address (e.g. TV **Settings → Network** / router DHCP table). Update the saved TV profile with that MAC.
- [ ] For WoL from full standby: enable the TV’s network standby / Quick Start+ setting if present. Note that WoL behavior differs on Ethernet vs Wi-Fi; test on the connection the user will actually use and record which one.
- [ ] Ensure the iPhone and TV are on the same L2 network/broadcast domain; ARP entries can age after the TV sleeps, so test both immediate wake and wake after the TV has been off for an extended period (e.g. 30–60+ minutes).
- [ ] After changing the app’s SSAP permissions manifest (e.g. upgrading from an older build), remove RemoteiOS from the TV’s paired-device list (or clear the saved TV profile) and **re-pair** so the TV grants the new permissions.
- [ ] Record TV model and webOS version; quirks are model/firmware dependent.

### Hardware verification steps

**A. Unicast UDP port 9 WoL retries**

- [ ] Turn the TV fully off (standby), wait briefly, tap **Wake TV** on the Remote tab (or the Wake TV widget/Control Center control). Confirm the TV powers on.
- [ ] Set **Settings → Wake-on-LAN Attempts** to 2 and repeat; set to 3 and repeat. Confirm wake succeeds for both settings.
- [ ] Confirm retries help across ARP aging: leave the TV off long enough for ARP cache entries to age out on the router/iPhone, then wake it. Record if the first attempt fails and retries succeed.
- [ ] Verify error handling: enter a TV host with no reachable device or invalid MAC / no MAC; confirm the Wake button is absent or errors are surfaced clearly and the app does not crash. If Local Network permission is denied, confirm the permission guidance error is shown.
- [ ] Verify the Control Center Wake TV control and widget WoL path from the Home Screen/Lock Screen/Control Center (background extension execution, no app foreground required).

**B. Screen Off/On and 401 permission behavior**

- [ ] With the TV connected and paired after a fresh re-pair, tap **Screen Off** (between channel buttons). Confirm the TV screen turns off while audio/system stays in standby. Confirm the app shows the active screen-off state/tint and the button changes to **Screen On**.
- [ ] Tap **Screen On** and confirm the screen returns.
- [ ] If either returns `401 insufficient permission`: record the exact TV model, webOS version, error text, and whether re-pairing (delete saved profile/remove TV pairing and pair again) fixes it. Update the manifest/re-test if a TV-specific permission is missing. (As of 2027-01-01, screen-command 401s map to the same explicit re-pair guidance as brightness/settings 401s while leaving the saved client key intact; re-pairing remains a hardware check.)

**C. Live brightness control**

- [ ] Drag the vertical **Brightness** slider and confirm the TV picture brightness changes live; verify the changed value persists visually on the TV.
- [ ] Confirm whether the TV accepts the primary `ssap://settings/setSystemSettings` URI or requires the fallback `ssap://com.webos.service.settings/setSystemSettings`; record the TV model/firmware result.
- [ ] If the TV returns 404/no such service from both URIs, confirm the app shows “Not supported on this TV” rather than crashing.
- [ ] If the TV returns 401, confirm the app shows the re-pair guidance (“TV denied this request … remove RemoteiOS from the TV’s paired-device list and pair again …”) and that the saved pairing is not silently deleted; then re-pair and retest.
- [ ] Verify the brightness value is clear of overlap with the slider readout on drag (visual check).

**D. Picture mode preset switching**

- [ ] Tap **Picture Mode** under Brightness; verify the menu lists Cinema, Standard, Vivid, Eco, Sports, Game, Filmmaker.
- [ ] Select each preset and confirm the TV’s picture mode changes (TV picture settings menu reflects it). Record which presets the TV accepts or rejects (including 404/401 behavior).
- [ ] Confirm the menu checkmark/accessibility value reflects the active preset after selection.
- [ ] Re-test preset switching after an app restart/reconnect to confirm UI state and TV behavior stay consistent.

### Evidence to capture

| Check | Result | Evidence |
| --- | --- | --- |
| WoL from standby (2 and 3 attempts) | | TV photo/video + settings screenshots |
| WoL after ARP aging / extended sleep | | Notes + timestamps |
| WoL error/validation behavior | | Screenshot |
| Widget/Control Center background WoL | | Home/Control Center screen recording |
| Screen Off → TV screen off + state UI | | TV photo + app screenshot |
| Screen On restores display | | TV photo |
| Screen 401 behavior / re-pair fix | | Exact error + retest notes |
| Brightness live change & URI path | | Video + Diagnostics/notes |
| Brightness 404/401 behavior | | Screenshot |
| Picture Mode menu + TV preset change | | Video for each preset |
| Picture Mode unsupported/401 handling | | Screenshot / notes |

---

## 6. Automated Software Verification Already Present

Run these before hardware testing:

```sh
swift test --package-path Packages/WebOSClient
xcodebuild test -project RemoteiOS.xcodeproj -scheme RemoteiOS \
  -destination 'platform=iOS Simulator,id=<SIMULATOR_UDID>'
```

**Package tests (`Packages/WebOSClient/Tests/WebOSClientTests/`, 281 tests / 20 suites):**

- `LocalTLSTrustTests.swift` — host mismatch/non-private rejection, TOFU pin first-use/match/mismatch, SHA-256, delegate pin read/write failure behavior, pin account derivation.
- `URLSessionWebSocketTransportTests.swift` — endpoint validation for `wss`/`ws`, host/port rejection, TLS/local-network error mapping, pinned fingerprint clearing.
- `KeychainClientKeyStoreTests.swift`, `KeychainQueryBuilderTests.swift` — device-only query construction, Personal Team no-access-group, add/update/retry/delete contract, no secret leakage in errors.
- `WebOSClientTests.swift` — pairing saves key/subscribes, reconnect uses saved key, expired key deleted, pairing/command timeouts, pointer socket path, pointer command unavailable behavior, brightness clamp + 401 re-pair mapping, screen off/on power-state publication + 401 re-pair mapping (key retained, state unchanged on failure), keepalive reconnect + resubscribe.
- `WebOSClientLifecycleTests.swift` — cancellation, reconnect backoff retries/exhaustion, manual disconnect during backoff, zombie-loop teardown, stale-socket generation guards, keepalive timeout reconnect.
- `ReconnectPolicyTests.swift` — exponential upper bounds/cap/full jitter/max attempts.
- `WebOSStoreTests.swift` — connect/save/select/delete profiles, command routing (pointer vs SSAP), touchpad bridge, WoL success/failure/in-flight, background/foreground auto-reconnect, mute toggle stale-state fallback, app/input cache.
- `WakeOnLANTests.swift` — 102-byte packet, validation, 2–3 attempts, 150–250 ms spacing, port 9, partial success/failure, permission/cancel short-circuit, `NWError` mapping.
- `PointerMessageCodecTests.swift`, `PointerInputClientTests.swift` — frame encode/decode validation, 30–60 Hz clamp/coalescing, flush-before-click/button/scroll, FIFO ordering, reconnect re-fetch/invalidation, valid command button-name mapping.
- `DiagnosticsAndDiscoveryTests.swift`, `BonjourTVBrowserTests.swift` — redacted diagnostics snapshot/copy text (never secrets), pin reset, pairing countdown, discovery aggregation/dedupe/cancel/timeout, plus regression coverage that `WebOSStore.makeDefaultTransport` injects the Keychain for TOFU pinning.

**Xcode unit tests (`Tests/UnitTests/`, 37 tests):** `ShellPresentationTests` (including authorization-summary re-pair guidance check), `AppSettingsTests`, `ControlsIntentsTests`, and `RemoteiOSUnitTests` (including 5 direct `TouchpadHapticEngine`/`RemoteSensoryFeedbackModifier` tests: throttle clock, disabled/re-enable, `end()` reset, gating/condition semantics). Latest observed: **37/37 passed** on iPhone 17e simulator.

**Simulator UI tests (`Tests/UITests/`, 20 tests total):** `RemoteiOSUITests` (2), `M5FlowUITests` (7; existing tab/sheet/remote/touchpad/apps/TV Manager/settings flows, rewritten for M7.7 with low-latency element polling and fewer redundant waits, plus the M5.53 swap-sides and M5.67–M5.69 corner-quick-button flows), and `AccessibilityPassUITests` (11; M7.6 simulator accessibility pass: VoiceOver semantics/hit targets, `performAccessibilityAudit`, Reduce Transparency, Increased Contrast, Reduce Motion, Dynamic Type AX5, RTL with LTR hardware clusters, compact height, and Dynamic Island bounds). Final validation: non-accessibility UI **9/9**, accessibility **11/11**, full current simulator suite **57/57** (37 unit + 9 UI + 11 accessibility). The final Increased Contrast test scrolls the Apps grid before asserting Netflix bounds, preventing a below-fold false failure. The accessibility pass injects deterministic DEBUG-only overrides through launch arguments parsed by `DebugAccessibilityConfiguration` in `App/App/DebugMockState.swift` (`-a11yLayoutDirection rtl|ltr`, `-a11yDynamicType ax5`, `-a11yCompactHeight`, `-a11yReduceTransparency`, `-a11yIncreasedContrast`, `-a11yReduceMotion`, `-a11yProbe`); simulator-wide accessibility settings are not mutated. Device VoiceOver walkthrough/haptics remain pending M7.6 hardware checks.

---

## 7. Software Gaps / Warnings to Verify on Hardware

These are gaps found during the static M7.1–M7.5 audit that must be resolved or explicitly accepted after real-device testing:

1. **`Info` button has no SSAP fallback implementation.** `WebOSStore.sendCommand` routes all commands with `pointerButtonName != nil` exclusively through `PointerInputClient` (retrying the pointer socket once on disconnected/connectionFailed/pointerSocketUnavailable) and does not fall back to an SSAP request (`Packages/WebOSClient/Sources/WebOSClient/Client/WebOSStore.swift`: lines 425–450; `WebOSClient.sendCommand` defaults pointer-button commands to `.pointerSocketUnavailable`, `Client/WebOSClient.swift`: lines 254–328; `RemoteCommand.pointerButtonName` maps `.info -> "INFO"` at `Models/RemoteCommand.swift`: line 99). M7.4 must verify whether webOS 25 accepts `INFO` over the pointer socket; if not, an SSAP fallback URI/method must be implemented and verified.
2. **Screen Off/On 401 error presentation** — **fixed 2027-01-01.** `.screenOff`/`.screenOn` now route through `sendScreenCommand` and map TV 401 errors to `.authorizationRequired(code: 401, message:)` with re-pair guidance, preserving the saved `client-key` and not changing published power state on failure (non-401 errors remain `.tvError`; package tests added). The UI authorization summary is generalized to “TV denied this request”. Fresh re-pair on the real TV remains a hardware check because it requires on-TV approval.
3. **Brightness/Picture Mode support is TV-model/firmware dependent.** Primary/fallback URIs and payload may still be rejected on some webOS 25 models; M7.5 must record exact model/firmware acceptance (including 404 vs 401 vs success).
4. **`turnOffScreen`/`turnOnScreen` and manifest permissions require fresh pairing.** Because an existing `client-key` may retain old permissions after the manifest change, hardware testing must use a fresh re-pair before concluding a 401 is a code bug.
5. **Haptics unit coverage** — **closed 2027-01-01.** Added direct unit tests for `TouchpadHapticEngine` (deterministic 45 ms throttle, disable/re-enable suppression and reset, `end()` throttle reset) and `RemoteSensoryFeedbackModifier` gating/condition semantics; `RemoteiOSUnitTests` target passed 37/37 on iPhone 17e. Tactile feel and the physical-device Settings haptics toggle still require a real iPhone (`App/DesignSystem/Haptics.swift`, `App/Features/Touchpad/TouchpadTabView.swift`: lines 78–88).
6. **Simulator cannot validate** real Local Network prompts/permissions, self-signed TLS handshakes, TOFU certificate change behavior, on-TV pairing prompts, live Keychain persistence across app/device restarts, live pointer latency/feel, tactile haptics, actual UDP WoL/ARP aging, TV-model SSAP quirks, or real TV audio/volume feedback. These remain hardware-only M7 checks.
7. **Physical-iPhone verification is excluded by the user's simulator-only build instruction; one real LG `55NANO81A6A` TV was available and partially exercised through the simulator/host scripts (execution log above).** Keep `M7.1`–`M7.5` and the device portion of `M7.6` unchecked in `PROGRESS.md`/`SPEC.md` until the remaining physical-iPhone and paired-app items are executed and evidence is attached.
8. **Fixed during this verification pass:** (a) `WebOSStore` now passes its Keychain into the default primary/pointer `URLSessionWebSocketTransport`s — previously TOFU pinning was silently disabled in production (covered by `defaultTransportReceivesKeychainForTOFUPinning`); (b) `WebOSClient.sendCommand` now publishes confirmed `.screenOff`/`.active` power states so the Screen Off/On button no longer reverts when a TV does not push `getPowerState` (covered by `screenCommandsPublishPowerStateTransitions`); (c) screen-command 401 errors map to `.authorizationRequired` without deleting the saved key or publishing a false power state (covered by 3 new package tests); (d) direct haptics/sensory-feedback tests added for throttling, disable/re-enable reset, and gating semantics.
