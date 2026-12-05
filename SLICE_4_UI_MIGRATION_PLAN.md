# Future Plans — UI Polish, Settings & Multi-Notch-Mac Geometry

Captures deferred work from the boring.notch V2 port (slice 6b) and the original
`AskAgentPlan.md` "Future Features (Phase 2)" list. Each section has a target slice
and effort estimate. Items are ordered by user-value × feasibility.

## Status — 2026-11-17

**Legend:** ✅ built · ⬜ not built

| § | Work | Slice | State |
|---|---|---|---|
| 1 | Settings UI + customizable geometry and hover timing | 7a | ✅ built 2026-07-02, extended since (see below) |
| 2 | Multi-notch-Mac geometry auto-detection | 7b | ✅ `7d251d3` — `NotchMetricsCache` keyed by display UUID |
| 3 | Full-screen edge-reveal zone | 7c | ✅ `e17ec14` — done in `NotchViewModel`, with a reveal-height setting; no `EventMonitors.swift` was needed |
| 4 | Pan gesture | 7d | ⬜ not started |
| 5 | Position pin, closed-state content, themes | — | ⬜ still deferred |

**How §1 was built, where it differs from the text below:**

- The gear button lives in `NotchView.swift` and the page in `SettingsView.swift`. There is no `NotchHeader.swift`.
- Storage is plain `UserDefaults` through `Settings.swift`, not the `Defaults` package. Reads are clamped per key ([NOTCH_HOVER_FIX_PLAN.md](NOTCH_HOVER_FIX_PLAN.md)).
- Categories as shipped: **Notch Size**, **Notch Speed**, **Font Size**, **Shortcut Keys**, **Display**, **API Keys**. The General category was folded into Notch Speed in `5936008`.
- Built from the §1.2 table: every Notch row and every Hover row.
- Added beyond the table: Hover Guard Area (horizontal and vertical, with a red/green preview while tuning), terminal font size, notch brightness, text brightness, toggle-notch shortcut, full-screen reveal height, Keychain-backed API keys. (A start-recording shortcut also shipped; it was removed with voice input on 2026-11-17.)
- ⬜ Not built from the table: display choice, full-screen behaviour picker (hide / compress / edge-reveal), sharing-type toggle (hardcoded to hidden from recording), launch at login, show-menu-bar-icon, Hermes executable path, plugin auto-install toggle. The STT model and audio input device rows are moot: voice input was removed on 2026-11-17.
- ⬜ Not built from §1.1: the detached settings window (1.1c) and the menu-bar "Settings" item (1.1d). Settings open only from the gear inside the notch.
- ✋ The hold-to-talk combo is gone. One editable shortcut remains: toggle notch (Ctrl+O).
- Defaults that moved: open size is 640×380 (table says 640×190), hover open delay is 20 ms (table says 240).

---

## 1. Settings UI + customizable notch geometry/hover timing  `[GLUE]`  → slice 7a

**Why now**: the V2 port hardcodes a fixed `windowSize` (640×210), `openNotchSize`,
`cornerRadiusInsets`, hover delay (240ms), and close delay (100ms). These need to
adapt to different Mac models (14" MBP vs 16" MBP vs external displays) and
different user preferences.

### 1.1 Settings page (in-notch)

| Step | File | Change |
|------|------|--------|
| 1.1a | `AA/NotchHeader.swift` (new) | Add a small `gearshape.fill` button in the right side of the opened notch (matches boring.notch's `BoringSettingsButton`). Tap opens the settings page. |
| 1.1b | `AA/SettingsView.swift` (new) | SwiftUI form view with sections (see 1.2). Rendered as the `openedContent` when the settings tab is active. |
| 1.1c | `AA/SettingsWindowController.swift` (new) | Optional detached settings window for users who want to configure without opening the notch (matches boring.notch's `SettingsWindowController`). Can be deferred. |
| 1.1d | `AA/AppDelegate.swift` | Add menu bar item → "Settings" → `SettingsWindowController.shared.showWindow()`. |

### 1.2 Settings categories (modeled on boring.notch's `SettingsView`)

| Section | Setting | Type | Default | Notes |
|---|---|---|---|---|
| **Notch** | Closed width override | Int (pt) | 0 (= auto from `auxiliaryTopLeft/Right`) | 0 means use screen-detected width |
| | Closed height override | Int (pt) | 0 (= `safeAreaInsets.top` if notched, else `menuBarHeight`) | |
| | Open width | Int (pt) | 640 | |
| | Open height | Int (pt) | 190 | |
| | Shadow padding | Int (pt) | 20 | extra height for shadow during open state |
| | Corner radius — closed (top/bottom) | Pair | 6 / 14 | |
| | Corner radius — open (top/bottom) | Pair | 19 / 24 | |
| **Hover** | Hover-to-expand enabled | Bool | true | |
| | Open delay (ms) | Int | 240 | time cursor must hover before opening |
| | Close delay (ms) | Int | 100 | time cursor must leave before closing |
| | Animation — open spring | Double (response) | 0.42 | |
| | Animation — close spring | Double (response) | 0.45 | |
| | Animation — hover spring | Double (response) | 0.38 | `interactiveSpring` for the cursor tracking |
| **Display** | Show on which display | Enum (builtin / main / always-all) | builtin | boring.notch has full multi-display, defer the always-all case |
| | Full-screen behavior | Enum (hide / compress / edge-reveal) | hide | `hide` matches current V2; `compress` and `edge-reveal` are ping-island-style |
| | Edge-reveal height (pt) | Int | 8 | only used when full-screen behavior = edge-reveal |
| | Sharing type | Enum (visible / hidden from recording) | hidden | boring.notch's `sharingType = .none` |
| **General** | Launch at login | Bool | false | `SMAppService` |
| | Show menu bar icon | Bool | true | status item |
| **Hermes** | Executable path | String | `which hermes` | inline picker for custom installs |
| | Plugin auto-install on launch | Bool | true | currently happens unconditionally |
| **STT** | faster-whisper model | String | `medium` | INT8 multilingual, hardcoded for MVP |
| | Audio input device | String | system default | |
| **Hotkey** | Hold-to-talk combo | KeyCombo | Left Option + Cmd | Phase 2 per `AskAgentPlan.md` |

### 1.3 Storage

Use `Defaults` (Sindre Sorhus's SwiftPM package, MIT — already transitively
present via boring.notch-style code, can add directly). Each setting keyed
`notch.width`, `notch.hover.openDelay`, etc. The `NotchSizing.swift` constants
and the `NotchView`'s animation timings all read from `Defaults[.notchWidth]`
etc. with a fallback to the current hardcoded value.

### 1.4 Effort estimate
- Settings page UI: ~300 lines (mostly the form)
- Header button: ~30 lines
- Defaults wiring through `NotchSizing` + `NotchView`: ~50 lines
- **Total: ~400 lines** — small enough to land in one slice.

---

## 2. Multi-notch-Mac geometry auto-detection  `[GLUE]`  → slice 7b

**Why**: the V2 port assumes a single `windowSize` and a single
`getClosedNotchSize` call. On different Mac models the notch has different
physical sizes (24pt on M2 MBP Air, 32pt on M2/M3 MBP Pro 14", etc.). The
`getClosedNotchSize()` already reads `safeAreaInsets.top` and
`auxiliaryTopLeftArea`/`auxiliaryTopRightArea` correctly. We just need to
expose this to the user as "auto" vs "override" in the settings.

| Step | File | Change |
|------|------|--------|
| 2a | `AA/NotchSizing.swift` | Add `closedNotchSizeForScreen(uuid:, override:)` that respects user override. |
| 2b | `AA/NotchViewModel.swift` | On screen change (already observed in AppDelegate), re-read notch size if the new screen has different geometry. |
| 2c | `AA/ScreenNotchMetrics.swift` | Add a `NotchMetricsCache` keyed by `displayUUID` so we don't re-compute on every layout pass. |

### Effort: ~80 lines, half a slice.

---

## 3. Full-screen edge-reveal zone (Phase 4)  `[GLUE]`  → slice 7c

The V2 port hides the notch entirely during full-screen (via `hideOnClosed`
opacity 0). The original plan called for an 8pt reveal strip at the top of the
screen during full-screen. This is a future enhancement, not blocking.

| Step | File | Change |
|------|------|--------|
| 3a | `AA/NotchViewModel.swift` | Add `fullscreenRevealTriggerRect` (8pt strip, same width as notch, centered) |
| 3b | `AA/EventMonitors.swift` | Detect when cursor enters reveal zone during full-screen; trigger `openNotch()` |
| 3c | `AA/NotchView.swift` | Show compact pill (Color.clear but with thin hover-detection view) when in full-screen + reveal zone hover |

### Effort: ~60 lines, third of a slice.

---

## 4. Pan gesture (down to open, up to close)  `[GLUE]`  → slice 7d

Boring.notch's `ContentView` has `panGesture(direction: .down)` to open and
`panGesture(direction: .up)` to close, both with `gestureSensitivity` setting.
This is a nice-to-have for users who want tactile control.

| Step | File | Change |
|------|------|--------|
| 4a | `AA/NotchView.swift` | Add `.panGesture(direction: .down) { ... doOpen() }` |
| 4b | `AA/NotchView.swift` | Add `.panGesture(direction: .up) { ... close() }` |
| 4c | `AA/NotchSizing.swift` | Add `gestureSensitivity: CGFloat = 50` (translate distance in pt before triggering) |

### Effort: ~40 lines, optional.

---

## 5. Other settings-ecosystem items (low priority)

- **Notch position pin** (left/right/center): when the notch is wider than the
  physical notch, the user might want to left- or right-align it. boring.notch
  doesn't expose this — defer unless asked.
- **Custom closed-state content** (Show weather / Show battery / Show next
  calendar event): boring.notch has these as live activities. Defer until
  we have actual integrations to show.
- **Themes / color picker**: defer.

---

## Slice 6 retrospective (the plan that was)

The original `SLICE_4_UI_MIGRATION_PLAN.md` had four phases (Notch appearance,
window frame, hover, full-screen edge reveal). All four were addressed, but
through the boring.notch V2 port rather than the incremental ping-island
approach originally planned. See commit `8c91346` "feat(slice-6b): V2
boring.notch architecture port" and `1b27b8a` "fix(slice-6b): restrict hover
trigger to closed notch size only".

| Original phase | Status |
|---|---|
| Phase 1 — Notch appearance & basic open/close | ✅ done via V2 port |
| Phase 2 — Window frame management | ✅ done (V2 uses fixed `windowSize`, dynamic per-screen sizing via Phase 2 above) |
| Phase 3 — Hover expansion | ✅ done with 240/100ms delays, restricted to notch size |
| Phase 4 — Full-screen edge reveal | ✅ done in slice 7c (`e17ec14`) |

---

## Out of scope (per `AskAgentPlan.md`)

These are explicitly out of scope for the project (Phase 2+ at the earliest).
**Update 2026-11-17:** three of them have since been built, marked below.
- Custom mascot animation (would need ping-island's 2,443-line `MascotView.swift`
  or boring.notch's animated face) — ✅ built as a small AskAgent-drawn `PixelMascotView` instead
- OpenClaw agent support — ✅ built, monitor-only ([HOOKS_DETAILED_PLAN.md](HOOKS_DETAILED_PLAN.md))
- Cloud STT
- Multilingual Whisper
- Wake-word / always-listening mode
- Streaming token-by-token rendering
- New session / find sessions / modify thinking / show reasoning (all
  full session-management UI, MVP is single-session only) — ✅ new sessions are
  built as terminal tabs; find / modify thinking / show reasoning are not
- App icon + asset catalog
- Sparkle auto-updater
- Telemetry
