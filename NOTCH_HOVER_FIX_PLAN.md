# Notch Hover-Expand Fix Plan

**Symptom (reported 2026-07-26):** the notch no longer expands when the mouse moves
over the notch region.

**Legend:** ⬜ not done · 🔄 in progress · ✅ done · ❌ blocked
This file is updated after every step — check the Status Log at the bottom.

## Root-cause analysis (verified against `main` @ `4dba3b8`)

The hover chain is:
`NotchView.closedOrHeader` (rect sized `closedNotchSize` × `effectiveClosedNotchHeight`,
centered in a fixed 640×400 panel) → `.onHover` → `handleHover` → sleep
`Settings.int(.hoverOpenDelayMs)` → `viewModel.openNotch()`.

Findings, in order of likelihood:

1. **Settings values are unclamped and can silently kill hover.** The settings-UI
   overhaul (`4dba3b8`, the last commit before the symptom appeared) added raw
   `TextField(format: .number)` inputs for every geometry and timing value
   ([SettingsView.swift:408-505](AA/SettingsView.swift)). `Settings.int()` returns
   whatever was persisted — the "0 = use default" sentinel promised in
   [Settings.swift:7-8](AA/Settings.swift) is **not implemented** for reads. Consequences:
   - `notchOpenWidth/Height` = 0 (or tiny/negative) → `windowSize` collapses → the
     whole panel is ~0-sized → no hover target at all, notch can never open.
   - `hoverOpenDelayMs` typo (e.g. `24000`) → 24 s delay → hover looks dead.
   - `notchClosedWidthOverride/HeightOverride` tiny (e.g. `1`) → 1 pt hover target.
2. **Recovery is impossible in-app once poisoned.** The only "Reset to defaults"
   button lives *inside* the opened notch (SettingsView:570) — unreachable when the
   notch can't open.
3. **`hoverToExpandEnabled` is inert.** The toggle exists (SettingsView:340) but
   nothing reads the key — `handleHover` never checks it. Toggling it does nothing
   (so it is *not* the cause, but it's a lie in the UI).
4. **The panel never resizes after open-size edits.** `NotchWindowController` pins
   `contentMinSize = contentMaxSize = windowSize` at init; SwiftUI content recomputes
   sizes live from Settings → window/content mismatch until relaunch.
5. Ruled out: screen-change repositioning (AppDelegate observes
   `didChangeScreenParametersNotification` and repositions — present and correct);
   the overhaul's `NotchView` diff (only removed the auto-scroll toggle);
   `PassThroughHostingView.hitTest` (covers full bounds — permissive, not blocking).

Note: no `com.askagent.app` defaults exist under this macOS account, so the poisoned
values (if that's the trigger) live under the account that runs the app. The fix
below makes every path self-healing regardless.

## Fix checklist

| # | Fix | File(s) | Status |
|---|---|---|---|
| 1 | Read-side clamping: per-key valid ranges in `Settings.int()` (open size ≥ 300×150, delays 0–5000 ms, corner radii 0–40, brightness 10–100; overrides keep 0-sentinel, clamp only when > 0) | `AA/Settings.swift` | ✅ |
| 2 | Wire `hoverToExpandEnabled` into `handleHover` (hover-open path only; tap-to-open and hotkey still work when off) | `AA/NotchView.swift` | ✅ |
| 3 | Live window resize: observe `UserDefaults.didChangeNotification`, on `windowSize` change update min/max + frame + reposition | `AA/NotchWindowController.swift` | ✅ |
| 4 | Diagnostics: log effective closed/open/window sizes at window creation and on resize | `AA/NotchWindowController.swift` | ✅ |
| 5 | Build passes (`xcodebuild`) | — | ✅ unsigned (see log) |
| 6 | Runtime verification on a real notch Mac | — | 🔄 app launched + window geometry confirmed via window server; hover feel awaiting user |

## Status log

- **2026-11-17** — Progress review, no code change. Fixes 1–5 stand. Item 6 is still 🔄: the owner's "hover works" was never written down here. Two rounds of notch work have been built on top since (round 2 on 2026-07-27, the Hover Guard Area in `5936008` on 2026-10-18), which suggests hover is fine, but it needs a yes from the owner to close. Changes since this plan: default hover open delay went 240 → 20 ms, and the open panel gained transparent guard zones (40 pt each side, 20 pt below, both in Settings → Notch Speed).
- **2026-07-26** — Diagnosis complete (findings 1–5 above). Plan written. Fixes 1–4 not started.
- **2026-07-26** — Fixes 1–4 implemented (`Settings.swift` clamping, `NotchView.swift` hover gate, `NotchWindowController.swift` live resize + logging).
- **2026-07-26** — Build: signed build fails (Apple Development cert `<Apple ID> (<team>)` expired/revoked — machine issue, predates these changes); unsigned build **succeeds** (`CODE_SIGNING_ALLOWED=NO`). Item 6 (runtime check on the notch) is with the user. Changes uncommitted per repo policy.
- **2026-07-26** — Launched the ad-hoc-signed Debug build under the owner's account. Window server reports the notch panel at 640×400, (415, 0), layer 27, onscreen — correct size and position. Remaining: user hovers the notch to confirm expansion.
