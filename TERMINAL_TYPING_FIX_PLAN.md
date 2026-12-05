# Terminal Typing Duplication Fix Plan

**Symptom (reported 2026-07-26):** typing in the notch terminal duplicates some letters
(e.g. `ls` renders `llss`).

**Legend:** ⬜ not done · 🔄 in progress · ✅ done · ❌ blocked

## Root cause (confirmed)

Commit `4dba3b8` added **local echo** in the SwiftTerm delegate
([TerminalViewRepresentable.swift:107-117](AA/TerminalViewRepresentable.swift)): any
single printable ASCII byte (0x20–0x7E) is `feed()`-ed straight into the terminal view
*and* written to the PTY. The shell's termios has `ECHO` enabled, so the shell echoes
the same byte back through the PTY output subscription → the character renders twice.

Why only "some" letters: control bytes (Enter, arrows, backspace) and multi-byte
input (UTF-8 non-ASCII, pastes, STT text ≥ 2 bytes) skip the local-echo branch, and
full-screen TUIs disable termios echo — so duplication shows exactly at plain shell
prompts, on plain ASCII, typed one key at a time.

The original motivation ("characters appear instantly during slow shell prompts") is
already served by the same commit's PTY-output QoS bump to `.userInteractive`; true
predictive echo needs mosh-style reconciliation and is not worth the complexity.

## Fix checklist

| # | Fix | File(s) | Status |
|---|---|---|---|
| 1 | Remove the local-echo branch from `Coordinator.send()` (keep the OSC/DCS/APC response swallowing and the PTY write) | `AA/TerminalViewRepresentable.swift` | ✅ |
| 2 | Build passes | — | ✅ ad-hoc signed |
| 3 | Relaunch the running app so the fix is live | — | ✅ |
| 4 | Typing is clean at a shell prompt | — | ✅ 2026-11-18 (synthetic key events; the owner's own eyeball check still welcome) |

## Status log

- **2026-11-18** — Item 4 checked in the running app: typed `echo askagent-typing-check` into a fresh tab via key events sent to the app; the session log shows the command echoed once and its output once, no doubled letters. These were synthetic key events through SwiftTerm's normal key handling, not a physical keyboard.
- **2026-11-17** — Progress review, no code change. The local-echo branch is still gone from `TerminalViewRepresentable.swift`. Item 4 stays ⬜ only because the owner's confirmation was never recorded; no duplicate-typing report has come up in the later rounds.
- **2026-07-26** — Root cause confirmed in code. Fix not started.
- **2026-07-26** — Fix 1 applied (local-echo branch removed, 6 lines deleted). Building.
- **2026-07-26** — Build succeeded (ad-hoc signed). Old instance killed, new build launched and running. Item 4 (typing check) is with the user.
