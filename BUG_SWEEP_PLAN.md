# Bug Sweep Plan — post-cba7b38 codebase

**Scope:** every bug found in a full read of the current code (all files touched by
`cba7b38` + the slice-6 UI + my recent fixes). Each fix lands separately, statuses
update after every step.

**Legend:** ⬜ not done · 🔄 in progress · ✅ done · ✋ deliberately not fixed (reason given)

## Bug inventory

| # | Sev | Bug | File | Status |
|---|---|---|---|---|
| 1 | P1 | Closed/restarted tabs never terminate their shell: `destroyTerminal` only drops dict entries; SwiftTerm's `LocalProcess.deinit` does a WNOHANG `waitpid` (reaps, doesn't kill) → live `zsh` accumulates per closed tab. App quit relies on the same wrong assumption (comment in `applicationWillTerminate` claims SwiftTerm kills the child). | `TerminalManager.swift`, `AppDelegate.swift` | ✅ |
| 2 | P1 | Stuck red pulse: `classifyWaitingState` regex-matches the whole 8 KB rolling buffer, so an old `[y/n]` prompt keeps matching long after it was answered → `.permissionRequired` sticks. Also `"tool use"` pattern matches any mention of the phrase. | `TerminalManager.swift` | ✅ |
| 3 | P1 | Attention tracking only works for programmatically-sent commands: `lastCommands` is set only in `sendText`; typing `claude⏎` on the keyboard is invisible → no pulse for the main usage path. | `HermesTerminalView.swift`, `TerminalManager.swift` | ✅ |
| 4 | P1 | `sendText` marks the session `.working` and records a command even for text without Enter (STT preview text) → tab shows "working" forever at an idle prompt. | `TerminalManager.swift` | ✅ |
| 5 | P2 | Tab click sets `activeSessionId` directly via binding, bypassing `selectSession` (skips `hasBeenSelected`, start-if-needed, persistence of active tab). | `NotchView.swift` | ✅ |
| 6 | P2 | Quick-launch agent grid is unreachable on first run: `onAppear` auto-creates "Terminal 1" whenever sessions are empty, replacing the chooser the same commit added. | `NotchView.swift` | ✅ |
| 7 | P2 | Four settings are lies — nothing consumes them: `notchBrightness`, `textBrightness`, `shortcutToggleNotch`, `shortcutStartRecording` (hotkey capture UI stores strings; event tap still hardcodes Ctrl+O for recording, conflicting with the UI's stated defaults). | `SettingsView.swift`, `AppDelegate.swift`, `TerminalManager.swift`, `NotchView.swift`, `Settings.swift` | ✅ |
| 8 | P2 | `Settings.defaultInt` returns `0` for the two shortcut keys, which hold Strings — type-confused accessor surface. | `Settings.swift` | ✅ |
| 9 | P2 | Live window-resize observer (added in the hover fix) reacts to every keystroke in the settings TextFields: typing "700" resizes at "7" (clamped 300) → window thrash while typing. Needs debounce. | `NotchWindowController.swift` | ✅ |
| 10 | P2 | `recordOutput` dispatches a main-queue block + array search per output chunk → main-thread churn during heavy output (e.g. `cat` of a large file). Throttle. | `TerminalManager.swift` | ✅ |
| 11 | P3 | Debug `print()`s left in, including one logging every command/STT text typed. | `NotchView.swift`, `TerminalManager.swift` | ✅ |
| 12 | P3 | `SessionTabBar.swift` is dead on arrival (added and replaced by `NotchTabBar` in the same commit, zero references). | delete + xcodegen | ✅ |
| 13 | P3 | Menu item "Send test prompt to Hermes" actually sends to the active terminal tab, whatever it runs. | `AskAgentApp.swift` | ✅ |
| 14 | P3 | Verify `AskAgentPTYTest` target still builds after the PTYHarness removal. | `AA-PTYTest/main.swift` | ✅ |
| 17 | P2 | Session log is never written: `FileHandle(forWritingTo:)` throws for a nonexistent file and every session's log path contains a fresh UUID, so `logHandle` is always nil. Found during batch 1, not in the original sweep. | `HermesTerminalView.swift` | ✅ |
| 15 | ✋ | `classifyWaitingState` calls any 1.5 s-idle agent "waiting for input" (false pulse while an agent thinks silently). Heuristic quality — bounded by design; hooks Slices B–C replace this with real events. Not worth deepening the heuristic now. | — | ✋ |
| 16 | P3 | Settings TextFields display raw persisted values while reads clamp (type 50 → shows 50, effective 300). Was deferred; fixed 2026-11-18 by snapping each field to its range on Return / focus loss (`ClampOnCommit` in `SettingsView.swift`). | `SettingsView.swift`, `Settings.swift` | ✅ |

## Fix batches

- **Batch 1 — terminal state machine (bugs 1, 2, 3, 4, 10):** terminate processes on destroy + quit; classify only the last lines; keyboard command sniffing via `keyDown` override; Enter-gated status/command recording; throttled output→status pokes. Build.
- **Batch 2 — UI wiring (bugs 5, 6, 11, 13):** selection through `selectSession`; remove auto-create; strip prints; honest menu label. Build.
- **Batch 3 — settings honesty (bugs 7, 8, 9):** wire brightness into terminal/notch rendering; parse stored shortcut strings in the event tap (settings defaults win: Ctrl+O = toggle notch, Ctrl+Shift+R = recording); `Settings.string()` accessor; debounce window resize. Build.
- **Batch 4 — hygiene (bugs 12, 14):** delete dead file, regenerate project, verify both targets build.
- **Batch 5 — verify:** full build, relaunch, empirical orphan-shell check (spawn + close a session, count child processes), update all statuses.

## Status log

- **2026-11-18** — Bug 16 fixed. Each of the 20 numeric settings fields now snaps to its allowed range when you press Return or leave the field; values are still written per keystroke, so typing "700" is never cut off at "7". Checked in the running app on Open width: "700" typed key by key stays 700; "50" + Return shows and stores 300. The same script on the old code showed and stored 50.
- **2026-11-17** — Progress review, no code change. Sweep is closed: 15 fixed, 2 left on purpose (bug 16 was fixed the next day, see above). Bug 15 has since been mostly dealt with elsewhere — hooks now give real approval/question events, and [NOTCH_UX_ROUND2_PLAN.md](NOTCH_UX_ROUND2_PLAN.md) task 5 raised the idle threshold to 5 s and stopped plain "waiting" from pulsing. Bug 16 (settings fields show the raw value while reads clamp) is still open.
- **2026-07-26** — Full-code read complete (all cba7b38 files + session layer + my fixes). 14 fixable bugs + 2 deliberate non-fixes catalogued. No fixes started.
- **2026-07-26** — Batch 5 verify done. Both targets build. PTYTest extended into a PASS/FAIL harness for bug 1's assumptions and run: Mirror finds `process`, shellPid valid, interactive login zsh **survives SIGTERM** and **exits on SIGHUP** — empirically confirms `terminateShell`'s design (and that SwiftTerm's own `terminate()` could never work). App launch smoke test: clean start, new shortcut parser armed (`toggle notch = ctrl+o, recording = ctrl+shift+r` in stt-debug.log), clean quit via Apple Event, no orphan shells. UI-level tab click-through not automatable here (osascript lacks assistive access on this machine) — pulse/tab behavior to be eyeballed in normal use; the kill mechanism itself is proven. Bug 1 → ✅.
- **2026-07-26** — Batch 4 landed. SessionTabBar.swift deleted (grep confirmed zero references), project regenerated. Bug 14 was real twice over: main.swift passed a [String:String] environment where SwiftTerm takes [String] KEY=value entries, and project.yml never declared the PTYTest→SwiftTerm dependency so the target could not link. Both fixed; both targets build.
- **2026-07-26** — Batch 3 landed, build green. `Settings.string()`/`setString()` added with shortcut defaults; event tap now parses the stored shortcut strings (exact-modifier match, ANSI keycode table) with settings defaults in effect: Ctrl+O toggles the notch, Ctrl+Shift+R toggles recording; shortcuts hot-reload on UserDefaults change. textBrightness scales the terminal foreground (0.9 × value/100) at creation and live in attachTerminal; notchBrightness dims the whole notch via a black overlay (@AppStorage-driven, covers the AppKit terminal too — a color filter would not). Window-resize observer debounced 400 ms. Stale 'Left Option + Cmd' debug strings corrected.
- **2026-07-26** — Batch 2 landed, build green. Tab clicks now go through `selectSession` via a custom Binding (NotchTabBar API unchanged); onAppear auto-create removed so the quick-launch grid shows on empty sessions; `[pulse]` prints stripped (completes bug 11 together with batch 1's TerminalManager prints); menu item renamed to "Send test line to active tab" and now sends an actual `echo` command instead of bare prose.
- **2026-07-26** — Batch 1 landed, build green. Notes: SwiftTerm's `keyDown` is public-not-open, so keyboard sniffing uses a local NSEvent monitor instead of an override; shell kill uses SIGHUP (interactive zsh ignores SIGTERM) via Mirror on the internal `process` property (safe: SwiftTerm pinned to 1.13.0). `noteSubmittedLine` keeps the agent command sticky so typing prompts into a running agent no longer kills tracking; bare `exit`/`/exit`/`quit` clears it. `recordOutput` now also demotes `.permissionRequired` on new output (answered prompts un-stick immediately) and no longer dispatches unless a demotion is needed. New bug 17 found+fixed (session log never written). TerminalManager prints stripped as part of the rewrite; NotchView prints remain for batch 2. Bug 1 stays 🔄 until the batch-5 empirical orphan-shell check.
