## Status — 2026-11-25

**What AskAgent is today:** a macOS menu-bar app that puts a tabbed terminal in the
notch. Hover the notch (or press Ctrl+O) and it expands into real shell tabs; run any
agent CLI in a tab. Agent sessions running anywhere on the Mac (Claude Code, Codex,
OpenCode, Hermes, OpenClaw) report into the notch through hooks, so you can watch
them, approve or deny tool calls, answer their questions, and jump back to their
terminal.

**Voice input is gone.** It was built (slice 4: mic capture + faster-whisper) and
removed on 2026-11-17 at the owner's request, together with the quick-launch page of agent
buttons. Everything below about STT, Whisper, the microphone, the recording hotkey and
the waveform is history, not a plan. See [PLAN.md](PLAN.md).

That is a different app from the plan below, which describes the original Hermes-only,
voice-first MVP. The plan text is kept as the design record. **Where it disagrees with
this section, this section is right.**

All work since 2026-11-17 is on branch `claude/mac-notch-terminal-progress-90b47e`,
open as [PR #1](https://github.com/koc-Z3/AskAgent/pull/1) (not merged): the voice-input
and quick-launch removal, then a bug pass over every part of the app (see "Fixed since
the 2026-11-17 review" below). Before that, the last change on `main` was `5936008`
(2026-10-18). Nothing has been released: there is no `.dmg`, no GitHub release, and
`README.md` is empty.

Checked on 2026-11-21 at `5242ff0`: the app, `askagent-bridge`, `AskAgentHooksTest`
and `AskAgentPTYTest` targets build unsigned (`CODE_SIGNING_ALLOWED=NO`) with zero
compiler warnings in our code; the hooks tests pass 588/588 on 2026-12-04 (106 on 2026-11-17); the
PTY harness passes. Xcode 27.2 needs its Metal Toolchain component for SwiftTerm's
shaders (installed 2026-11-17). Each fix was also checked in the running app, driven
through its accessibility tree (the notch window is hidden from screen capture by
design), with preferences and `~/.claude/settings.json` backed up and restored.

**Legend:** ✅ built · 🔄 built, waiting on a manual check · ⬜ not built · ✋ dropped or replaced

### Built

| Area | What exists | Tracked in |
|---|---|---|
| Notch shell | Hover-to-expand panel under the camera housing, click-through outside it, per-screen notch size detection, on any display (built-in / main / follow the pointer / a picked one; notch-shaped pill on screens without a notch), full-screen edge-reveal strip, tunable hover guard zones (sideways and below) | slices 6, 7b, 7c; [NOTCH_HOVER_FIX_PLAN.md](NOTCH_HOVER_FIX_PLAN.md); `5936008` |
| Terminal | Real login shells in tabs (SwiftTerm `LocalProcess`), tabs restored on relaunch, 10 000-line scrollback, one log per open tab at `~/.askagent/sessions/<uuid>.log` (deleted when the tab closes; orphans pruned at launch), shells killed on tab close and on quit, a "Press + for a new terminal" hint when no tab is open, close button always shown on the active tab | `cba7b38`; [BUG_SWEEP_PLAN.md](BUG_SWEEP_PLAN.md); [TERMINAL_TYPING_FIX_PLAN.md](TERMINAL_TYPING_FIX_PLAN.md) |
| Settings | In-notch settings behind the gear: Notch Size, Notch Speed (hover, animation, hover guard), Font Size, Shortcut Keys (toggle notch; the recorder needs ⌃/⌘/⌥ and cancels on Esc), Display, API Keys (Return saves), plus reset to defaults. Values are clamped on read, and number fields snap to the allowed range on Return or focus loss | slice 7a; [SLICE_4_UI_MIGRATION_PLAN.md](SLICE_4_UI_MIGRATION_PLAN.md) |
| Agent hooks | `askagent-bridge` helper, two-way socket at `~/.askagent/agent.sock`, hook installers for five agents, per-session rows, approval panel (Deny / Allow Once / Bypass with diff preview), decisions pop up in the agents bar (notch collapses after 3 s, or 2 s after the pointer leaves the bar), question panel (⌥1…⌥9, multi-select with Submit, "Other…" typed answers; also answers OpenCode questions/permissions, and Hermes approvals behind a Settings → Agents switch), done summaries from the transcript, jump to the hosting terminal app — or to the exact notch tab for agents started in one | [MULTI_AGENT_HOOKS_PLAN.md](MULTI_AGENT_HOOKS_PLAN.md); [HOOKS_DETAILED_PLAN.md](HOOKS_DETAILED_PLAN.md); [NOTCH_VIDEO_PARITY_PLAN.md](NOTCH_VIDEO_PARITY_PLAN.md) |
| Collapsed bar | One pixel mascot left of the camera housing, one status icon right of it, glow pulse for approvals and questions; "Claude done · 4m 12s" finish chips (optional sound); artwork + animated bars while music plays and no agent is busy | [NOTCH_UX_ROUND2_PLAN.md](NOTCH_UX_ROUND2_PLAN.md) |
| Browser tabs (optional) | Settings → Browser switch, off by default. Globe button next to the terminal button opens a WebKit (WKWebView) tab with back / forward / reload and one address field (URL or Google search); tabs and their page restored on relaunch; System / Light / Dark page appearance; extensions (macOS 15.4+): Chrome-style puzzle-piece menu (run, pin, on/off), import from Chrome/Brave/other Chromium browsers, or add from a folder, .zip or .crx; pinned ones get toolbar buttons with popups; bookmarks bar (star, folders, import from Chrome/Brave); zoom (⌘= / ⌘- / ⌘0, remembered per site) | [PLAN.md](PLAN.md) §7b, §8, §9, §15 |
| File shelf | Drop files on the notch's top row to keep them; drag out to apps or onto a terminal tab (types the path) | [PLAN.md](PLAN.md) §12 |
| Top bar | Open notch's top row, either side of the camera: now playing from any app (via mediaremote-adapter, as Boring Notch does) with play/pause/prev/next, next calendar event, battery; dropdowns: month calendar with per-day event cards, media player with a Players list; Settings → Top Bar switches | [PLAN.md](PLAN.md) §10, §16 |
| API keys | Anthropic and OpenAI keys stored in the macOS Keychain (not used by any feature yet) | [NOTCH_UX_ROUND2_PLAN.md](NOTCH_UX_ROUND2_PLAN.md) task 7 |
| Tests | `AskAgentHooksTest` headless harness (588 checks, all passing 2026-12-04) and `AskAgentPTYTest` (passes) | — |

### Removed

| Item | Note |
|---|---|
| ✋ Voice input | Removed 2026-11-17: `AudioRecordingService`, `STTBridge`, `STTEnvironment`, `STTError`, `stt_transcribe.py`, the recording bar and waveform, the "Start recording" shortcut, the microphone permission string, and the KeyboardShortcuts package (nothing else used it). Since 2026-11-19 launch also deletes the leftover `~/.askagent/stt-venv/` and `stt-debug.log` |
| ✋ Claude usage meters (5h / 7d) | Removed 2026-11-25 with the OAuth token row and the Claude Code statusLine AskAgent installed for them; launch removes AskAgent's own statusLine entry and script (`c6d5ba1`) |
| ✋ Quick-launch page | Removed 2026-11-17: the "Choose an agent to start" grid (Claude Code / Codex / Hermes / Openclaw buttons). Start an agent by typing its command in a tab |

### Not built

| Item | Note |
|---|---|
| 🔄 `.dmg` packaging and a GitHub release | `scripts/build-dmg.sh` builds an unsigned `AskAgent-<version>.dmg` (2026-11-21). No release has been published, and there is no Developer ID, so users must use "Open Anyway" |
| ⬜ README | File exists but is empty |
| ⬜ App icon | `AppIcon.appiconset` has no images |
| ⬜ Notification sound when an agent finishes | Nothing plays audio. "Done" shows as a green mascot and a done row instead |
| ⬜ First-run onboarding | Hermes presence is checked and logged only; there is no missing-Hermes prompt, no custom-path field, no permissions welcome screen |
| ⬜ Launch at login, menu-bar Settings item, detached settings window | Settings are reachable only from the gear inside the open notch |
| ⬜ Settings for display choice, full-screen behaviour, Hermes path | Listed in [SLICE_4_UI_MIGRATION_PLAN.md](SLICE_4_UI_MIGRATION_PLAN.md) §1.2, never added |
| ⬜ Pan gesture to open/close | Slice 7d, optional |
| ⬜ Detach a tab into its own window | From "Possible Development" below |
| ⬜ Hooks follow-ups | Codex rollout watcher for sessions that predate the app, approving OpenCode requests from the notch, exact-tab jump in terminal apps other than Terminal.app and iTerm2 (those two, and notch tabs, are done; the Terminal/iTerm click is untested live), a recent-response cache. Full list in [HOOKS_DETAILED_PLAN.md](HOOKS_DETAILED_PLAN.md) §3 |
| ⬜ Dead-plugin watchdog ("no events for N seconds") | Deferred in the original plan, still deferred |

### Waiting on a manual check

| Item | Note |
|---|---|
| 🔄 Hover-expand on a real notch | Fix landed 2026-07-26; confirmation never logged ([NOTCH_HOVER_FIX_PLAN.md](NOTCH_HOVER_FIX_PLAN.md) item 6) |
| 🔄 Codex hooks with a live session | Installer is tested; the local Codex pointed at a model server that was down |
| 🔄 OpenClaw hooks with a live session | No `openclaw` on the dev machine. Its handler used to run Bun-only code on Node and send nothing; fixed in `239bf8e` and checked under Node and Bun with a fake bridge |
| 🔄 Hermes jump-to-terminal with a live session | Plugin 1.2.0 sends the jump hints; checked by loading the generated plugin in Hermes's Python, not with a live Hermes session |
| 🔄 Display-change handling | The new screen fingerprint is unit-tested; not exercised by actually plugging in or rearranging a monitor |

### Where the plan below is out of date

| The plan says | What happened |
|---|---|
| Hermes-only; one session at a time; concurrent sessions out of scope | Any CLI runs in a tab, several tabs at once, and five agents are observed through hooks |
| Swift PTY harness written by hand with `posix_spawn` + `forkpty` | Replaced by SwiftTerm's `LocalProcess` in `cba7b38`. `AskAgentPTYTest` now tests shell teardown, not a harness |
| One `~/.askagent/current_session.log`, wiped per conversation, re-read from byte 0 on hover | One log per tab under `~/.askagent/sessions/`. The terminal view stays alive, so there is no stream-on-demand wake/sleep |
| Hotkey is Left Option + Cmd, hold-to-talk, hardcoded | Ctrl+O toggles the notch (editable in Settings). There is no recording hotkey any more |
| Notch prompts "resume or new session" from Hermes's session directories | Not built. Tabs do this job |
| Typed-input text field in the notch | Replaced by typing straight into the terminal |
| boring.notch is reference-only, never copied; project licence TBD (MIT or Apache-2.0) | Slice 6b ported boring.notch's notch shell, so the project is **GPL-3.0** (`LICENSE`). Attributions live in `THIRD_PARTY_LICENSES.md`, not a `NOTICE` file |
| Settings UI, mascot, OpenClaw support and the tab bar are future work | All four are built (OpenClaw is monitor-only) |
| Completion is signalled by the Hermes plugin's `Stop` event plus a sound | `Stop` / `SessionEnd` from any agent's hooks marks the session done. No sound |
| Minimal entitlements: audio-input + network.client | The entitlements file is empty. With voice input removed the app no longer needs the microphone |
| Voice-driven ask flow is Feature 1 of the MVP | Removed 2026-11-17 |

### Plan documents

| File | Covers | State |
|---|---|---|
| `AskAgentPlan.md` (this file) | Original MVP design, slices 1–7 | Slices 1–6 built (slice 4's voice input since removed); slice 7 partly built, partly replaced |
| [PLAN.md](PLAN.md) | Removal of voice input and the quick-launch page, the 2026-11-18 review follow-ups, next features (§6) and the meters removal + browser tabs (§7) | Complete except §5 d (done later, 2026-11-19) |
| [SLICE_4_UI_MIGRATION_PLAN.md](SLICE_4_UI_MIGRATION_PLAN.md) | Settings UI, notch geometry, edge-reveal, pan gesture | 7a–7c built, 7d not started |
| [NOTCH_HOVER_FIX_PLAN.md](NOTCH_HOVER_FIX_PLAN.md) | Hover-expand hardening | Built, manual check open |
| [TERMINAL_TYPING_FIX_PLAN.md](TERMINAL_TYPING_FIX_PLAN.md) | Double-typed letters | Complete (checked 2026-11-18) |
| [BUG_SWEEP_PLAN.md](BUG_SWEEP_PLAN.md) | 17-bug sweep after `cba7b38` | Complete (16 fixed, 1 deliberately left) |
| [MULTI_AGENT_HOOKS_PLAN.md](MULTI_AGENT_HOOKS_PLAN.md) | Hooks phase overview, sub-slices A–E | Complete |
| [HOOKS_DETAILED_PLAN.md](HOOKS_DETAILED_PLAN.md) | Hooks mechanics and ledger | Complete, follow-ups listed in its §3 |
| [NOTCH_VIDEO_PARITY_PLAN.md](NOTCH_VIDEO_PARITY_PLAN.md) | Approval/question popup, mascots, scrollback | Complete |
| [NOTCH_UX_ROUND2_PLAN.md](NOTCH_UX_ROUND2_PLAN.md) | Round-2 notch UX, usage meters, API keys | Complete (the usage meters were removed 2026-11-25) |

The hover guard work in `5936008` (2026-10-18) had no plan document of its own; it is
recorded in the status logs of the hover-fix and settings plans.

### Fixed since the 2026-11-17 review (all on PR #1)

| Area | Fix | Commit |
|---|---|---|
| Security | Refreshed Claude OAuth tokens no longer pass through `security`'s command line (readable by `ps`) | `a865048` |
| Security | `~/.askagent` is `0700` and its socket `0600`; before, other local accounts could read the tab logs and inject fake approvals | `08010d5` |
| Privacy | `plugin.log` records metadata only (it used to dump full prompts and tool output) and rolls over at 5 MB | `96dcf70` |
| Other tools' configs | Enabling the Hermes plugin no longer turns `enabled: []` into YAML Hermes can't load | `f547e7b` |
| Other tools' configs | Config and credential writes follow symlinks (dotfiles links survive) and stop escaping every `/` | `86caaee` |
| Other tools' configs | Hook commands and the usage statusline work when the home folder has a space | `291e19f` |
| Agents | OpenClaw events reach the notch at all (handler ran Bun-only code on Node) | `239bf8e`, `950ae68` |
| Agents | Agents in a notch tab show as "AskAgent" and jump to that exact tab; Hermes sessions can jump too | `88aed1a`, `2ec8e82` |
| Agents | A pending approval isn't pruned after 6 h while the agent still waits; a newer request releases the one it replaces | `d617f17`, `c57524b` |
| Agents | Multi-select questions can be answered; the agent list no longer answers only the first of several questions | `c127d14` |
| Agents | Bridge updates are atomic; a stalled socket client is dropped after 10 s | `b06e508`, `423e4a5` |
| Settings | Number fields show the value actually used; the shortcut recorder stops after a capture and refuses bare keys | `02b45eb`, `b8d70d2` |
| Settings | API keys save on Return; a failed Remove says so | `7076375` |
| UI | Accessibility labels on the tab bar, gear and popup close; active tab's close button reachable without hovering; elapsed times tick | `6ab501b`, `d2a5e50`, `5242ff0` |
| Platform | Display-change check no longer relies on a macOS 15-only API (app targets 14); mirrored screens counted; zero compiler warnings | `3ca1b1c`, `a8a1dbd` |
| Housekeeping | Closed tabs' logs deleted (73 orphans, 58 MB on the dev Mac); dead settings and reflection removed | `ab90ead`, `79804d6`, `c7e5eb8` |

---

## Software Project Planning Template

*REMEMBER, WE ARE TRYING TO REDUCE THE CODE WE WRITE DUE TO HIGH EFFORT AND TIMELY MAINTAINANCE. CHOSE TO WRITE CODE IF IT IS NECESSARY AND SPECIFIC FOR OUR PROJECT. WE WRITE CODE TO "GLUE" THESE PRE-BUILT PARTS AND MODULES TOGETHER IN THESE REPOS. WE CHOSE TO REFERENCE THESE REPORSITORIES THAT HAS BEEN FINISHED, AND WE COPY CODE FROM THERE.* 

*REFERENCE REPOSITORIES:*
These two projects have a good prebuilt notch. Especially boring notch as the main reference. There are some functions in ping island that is also good to implement. 
	1. [boring.notch](https://github.com/TheBoredTeam/boring.notch) — **REFERENCE ONLY, GPL-3.0, never copy or link**
	2. https://github.com/erha19/ping-island — **Apache-2.0, primary source for notch UI + Hermes plugin protocol**
This repo is SYSTRAN/faster-whisper, an optimized reimplementation of OpenAI's Whisper model using CTranslate2 for INT8 quantisation:  
	3. https://github.com/SYSTRAN/faster-whisper — **MIT, Python dependency for on-device STT**
This repos is an actual product of TTS recoding app using wisperkit, including the hotkey/keybind/shortcut key settings, with a recording mic indication on screen:
	4. https://github.com/karansinghgit/speaktype — **MIT, primary source for mic pipeline, hotkey handling**


## Annotation Legend

Throughout this document, every feature is tagged with one of these markers:

| Tag                | Meaning                                                                                             | Source                                         |
| ------------------ | --------------------------------------------------------------------------------------------------- | ---------------------------------------------- |
| `[COPY]`           | Copy file verbatim (or near-verbatim) from a reference repo. Keep original license header.          | ping-island (Apache-2.0), speaktype (MIT)      |
| `[MODIFY]`         | Copy file from reference repo, then strip / rename / rewire parts specific to other agents or apps. | ping-island, speaktype                         |
| `[GLUE]`           | Write fresh code in AskAgent. Keep minimal — only what's specific to this project's wiring.         | AskAgent                                       |
| `[PYTHON]`         | Install via `pip` into user's Python or a managed venv; model auto-downloads from HuggingFace.      | faster-whisper |
| `[SWIFTPM]`        | Add as a SwiftPM dependency; do not vendor.                                                         | KeyboardShortcuts, SwiftTerm |
| `[REFERENCE-ONLY]` | Read for design ideas; do NOT copy code (license or entanglement reasons).                          | boring.notch (GPL-3.0)                         |
| `[FUTURE]`         | Deferred to Phase 2.                                                                                | —                                              |
| `[HUGGINGFACE]`    | Model weights auto-downloaded from Hugging Face Hub on first run.                                   | guillaumekln/faster-whisper-medium |

## Code Inventory at a Glance

What AskAgent ships with, and where each piece comes from:

| Component | Tag | Source |
|---|---|---|
| Notch panel + window controller + click-through | `[COPY]` | ping-island `NotchPanel.swift`, `NotchViewController.swift`, `NotchWindowController.swift` |
| Notch geometry + SwiftUI shape | `[COPY]` | ping-island `NotchGeometry.swift`, `ScreenNotchMetrics.swift`, `Ext+NSScreen.swift`, `NotchShape.swift` |
| Notch state machine | `[MODIFY]` | ping-island `NotchViewModel.swift` (strip Claude/Codex/Gemini branches) |
| Hermes plugin generator + manifest | `[MODIFY]` | ping-island `HookInstaller.swift` Hermes section (rename `ping_island` → `askagent`) |
| Hermes hook receiver | `[MODIFY]` | ping-island `HookSocketServer.swift` (strip non-Hermes parsing, repoint debug log) |
| Global hotkey machinery (key combos + Fn/Globe + terminal exclusion + F19 emoji suppress) | `[MODIFY]` | speaktype `AppDelegate.swift` (redirect notifications to `NotchViewModel`) |
| Mic capture pipeline (16 kHz mono 16-bit PCM WAV, temp WAV file on disk) | `[COPY]` | speaktype `AudioRecordingService.swift` |
| Mic waveform drawing snippet | `[MODIFY]` | speaktype `MiniRecorderView.swift` `Canvas` snippet |
| STT Python subprocess bridge (spawns faster-whisper, pipes WAV in, receives text out) | `[GLUE]` | AskAgent — Swift wraps faster-whisper as a subprocess |
| STT engine + model download | `[PYTHON]` | faster-whisper (SYSTRAN/faster-whisper, MIT) — `pip install faster-whisper` |
| Whisper model weights | `[HUGGINGFACE]` | `guillaumekln/faster-whisper-medium` (INT8, multilingual, ~1.5 GB VRAM, auto-downloaded via `huggingface_hub`) |
| Entitlements | `[REFERENCE-ONLY]` | speaktype `speaktype.entitlements` — informational only; we write our own minimal entitlements (audio-input, network.client) |
| Standard key combo capture | `[SWIFTPM]` | sindresorhus `KeyboardShortcuts` |
| Terminal renderer | `[SWIFTPM]` | `SwiftTerm` |
| **SwiftUI notch content views** (transcript, tool cards, "thinking" shimmer, mic waveform embed, typed-input field, session chooser, error views) | `[GLUE]` | AskAgent |
| **Swift PTY harness** (spawn shell via `Darwin.posix_spawn` + `forkpty`, pipe text in, mirror stdout to log) | `[GLUE]` | AskAgent |
| **Swift UDS server** (accept plugin events from the Hermes plugin subprocess; the only socket listener) | `[GLUE]` | AskAgent |
| **Hermes presence check** (`which hermes` first; if missing but `~/.hermes/` exists, prompt user for custom path inline; if both missing, error) | `[GLUE]` | AskAgent |
| **Stream-on-demand wake/sleep** (SwiftTerm reads `current_session.log` from byte 0 on hover, holds in memory, clears on collapse) | `[GLUE]` | AskAgent |
| ~~Settings UI~~ (hotkey picker, Hermes executable path, launch-at-login) | `[FUTURE]` | Phase 2 — MVP uses hardcoded defaults |
| **`.dmg` packaging script** (build + create-dmg; no codesign, no notarization) | `[GLUE]` | AskAgent |
| **App quit handler** — broadcast interrupt signal down to spawned PTY process descriptor; no orphan processes | `[GLUE]` | AskAgent |
| **App icon + asset catalog** | `[FUTURE]` | Phase 2 (placeholder for MVP) |
| **Info.plist + bundle identifier** | `[GLUE]` | AskAgent |
| **LICENSE + NOTICE** file (our license + upstream attributions) | `[GLUE]` | AskAgent |
| **Minimal entitlements file** (audio-input + network.client only — NOT a copy of speaktype's) | `[GLUE]` | AskAgent |
| Boring.notch (GPL-3.0) | `[REFERENCE-ONLY]` | design inspiration only |

**AskAgent-written glue:** everything else in this table. Everything above it is copied, modified, or a SwiftPM dependency. **All glue is Swift** — the Hermes plugin is the only Python in the project (it lives inside Hermes's runtime, not ours). We will measure the actual line count after MVP ships and compare to this inventory.

**Why this works:** every feature above already exists somewhere, we're stitching them. The hotkey + mic pipeline (speaktype) is production-tested. The notch UI (ping-island) is production-tested. The Hermes plugin protocol (ping-island) is production-tested. faster-whisper is a maintained Python library. The risk surface of AskAgent-specific code is small: SwiftUI views, the PTY harness, the UDS protocol, the STT bridge, and a few gluing lines.

For user installation (Keep adding):
- Python Version?
- homebrew?
- MacOS? 
- Apple Silicon only.
### 1. Project Overview

- **Project Name:** [Name of the software]
	    AskAgent
- **Problem Statement:** What specific problem does this software solve?
     This software solves the redundant act of opening a terminal to ask the Hermes agent a question or to preform a task. (OpenClaw support deferred to future development.)

- **Target Audience:** Who are the primary users of this software?
	    Users that uses the Hermes AI agent. (OpenClaw users will be supported in a future phase.)
- **Core Value:** Why will people use this instead of existing solutions?
	    There are not much existing solutions. 
		Users do not have to constantly swapping tabs and type to ask agent a question or to preform a task. 

- **Core Goal:**
		You are taking a raw, powerful developer tool (the terminal agent) and wrapping it inside a modern, seamless macOS user experience (the screen notch) driven by your voice.

### 2. Scope & Features

Define exactly what the software will and will not do to avoid scope creep.

- **Minimum Viable Product (MVP) Features:** (The absolute baseline features needed to launch)

    - Feature 1: Voice-driven ask flow `[MIXED — see breakdown]`
	    - Press short cut key, dynamic island under the notch pops up. — `[COPY]` ping-island `NotchWindowController.swift`
	    - Swift records microphone audio to a temp WAV file (16 kHz mono 16-bit PCM). — `[COPY]` speaktype `AudioRecordingService.swift`
	    - On hotkey release, Swift spawns faster-whisper Python subprocess → transcribes audio → text returned via stdout. — `[GLUE]` AskAgent STT bridge + `[PYTHON]` faster-whisper
	    - The transcribed text appears in the notch text input field and is entered into the terminal with the agent preloaded. — `[GLUE]` text written directly into the Swift PTY harness (no UDS hop needed — same process)
	    - Dynamic island minimises/shrinks back under the notch. — `[COPY]` ping-island `NotchViewModel.swift` (hover/idle state machine)
	    - Once the final response comes out, a notification sound notifies the user. — `[MODIFY]` ping-island notification assets: replace Claude/Codex-specific `notification.wav` with our own (or reuse a generic one); wire trigger to `Stop` event from Hermes plugin instead of Claude's `Stop`
	    - If the user is in a meeting, hovering the cursor under the notch expands the Dynamic Island and reveals a text input field. Typing into this field sends text directly to the Backend PTY. — `[COPY]` ping-island hover-to-expand; `[GLUE]` text field SwiftUI view (notch content layout is ours)
	    - Session selection: On shortcut key press, prompt the user to choose between resuming an old session or starting a new one. Default action is a new session. Sessions can be swapped between inside the notch. — `[GLUE]` session list SwiftUI view + selection state. **Session chooser data source: read Hermes's historical output directories directly from the filesystem** (no copy of ping-island's `SessionStore`). We avoid pulling in ping-island's Claude/Codex/Gemini-entangled store; instead we run a low-overhead directory scan against Hermes's session output paths (location TBD after a quick check against Hermes's storage layout — likely under `~/.hermes/sessions/` or similar) and render the result.


    - Feature 2: Hover-to-expand notch `[COPY + GLUE]`
	    - Manual cursor hover under the notch on the monitor will expand the notch. — `[COPY]` ping-island `NotchViewModel.swift` (hover detection) + `[COPY]` ping-island `NotchPanel.swift` (click-through panel) + `[GLUE]` our SwiftUI content rendered inside the expanded panel.

    - Feature 3: Live terminal reasoning view `[MIXED]`
	    - SwiftTerm renders `~/.askagent/current_session.log` inside the expanded notch on hover. — `[COPY]` SwiftTerm (SwiftPM); `[GLUE]` stream-on-demand wake/sleep protocol over UDS (see Notch Rendering Approach below).

- **Future Features (Phase 2):** (Good ideas to implement later)

    - Features: [e.g., Dark mode]
	    - **Settings UI** — hotkey picker, Hermes executable path, launch-at-login (MVP uses hardcoded defaults; Hermes path defaults to whatever `which hermes` returns; launch-at-login is off) — **✅ built (2026-07), except the Hermes path and launch-at-login settings**
	    - **Mascot animation on agent completion** — `[MODIFY]` ping-island mascot assets (`HermesLogo.imageset` courier-fox as a starting point) + `[GLUE]` SwiftUI animation triggered by `Stop` event from Hermes plugin — **✅ built differently: an AskAgent-drawn pixel mascot (`PixelMascotView`) that turns green on done**
	    - **Notification sound library** — `[MODIFY]` ping-island `notification.wav` (or per-agent sounds under `Assets.xcassets/Sounds/`) + `[GLUE]` hook the sound trigger to the `Stop` event from the Hermes plugin instead of Claude's — **⬜ not built**
	    - OpenClaw agent support — **✅ built, monitor-only (its hooks have no permission event); not yet tried against a live OpenClaw**
	    - Cloud STT (off-device Whisper or alternative)
	    - Whisper model-size switching (MVP hardcodes `medium` multilingual INT8)
	    - Multilingual Whisper (swap `small.en` → `small`)
	    - Wake-word / always-listening mode (openWakeWord via CoreML)
	    - Streaming token-by-token rendering (replaces full-buffer reveal on hover)
	    - New session (in-notch switcher is MVP, full session management UI here)
	    - Find sessions
	    - modify thinking
	    - show reasoning

- **Possible Development:** (Features to consider after MVP, not yet committed)

    - **Status (2026-11-17):** the tab bar is ✅ built (`NotchTabBar` + `SessionStore` + `TerminalManager`, one shell and one log per tab; drag-to-reorder is not). Detach-to-window, session browser/search/export and collaborative sessions are ⬜ not built.
    - **Chrome-like tab bar at bottom of expanded notch** — `[GLUE]` Tab bar at bottom of expanded notch, each tab represents a Hermes session. Tabs are reorderable via drag-and-drop, new tabs spawn new sessions, close tab terminates session. Tab bar collapses when only one tab exists. Each tab = one independent PTY session with its own log file.
	    - TabManager class (ObservableObject) manages tabs array, selectedTabID, create/close/select/detach/reorder methods.
	    - TabBarView (SwiftUI HStack with tab items + `+` button), semi-transparent dark material.
	    - TabItemView (session title editable, close button, loading indicator).
    - **Detach-tab to new terminal window** — `[GLUE]` Pull tab out of notch tab bar → creates new standalone terminal window (`NSWindow`) with full scrollback logs copied from original session. New window has its own PTY harness, receives past logs, and can receive new input. Original tab continues in notch.
	    - Fresh shell with log replay: new window shows old logs + starts fresh shell. User sees history but starts a new session.
	    - Alternative (future): Fork existing PTY's slave FD to new window using `TIOCSTI` ioctl for true session continuity.
	    - DetachedTerminalWindow (NSWindow subclass), DetachedTerminalViewModel, SessionLogCopier utility.
    - **Multi-session management** — Full session history preserved on disk, session browser, session search, session export/import.
    - **Collaborative sessions** — Share session with other users, real-time collaboration.

### Onboarding / First-Run Flow

The MVP first-run sequence (each step is tagged with its source):

1. **Hermes presence check** — `[GLUE]` ~50 lines. Flow:
   1. Run `which hermes` via `Process`.
   2. If found: proceed to next step.
   3. If `which hermes` fails but `~/.hermes/` exists (user has a custom install): notch shows an inline onboarding alert — *"Hermes wasn't found in your standard executable PATH. Paste your custom path below:"* — with a text field. Save the user's choice to `UserDefaults` and proceed. The path is used for the next `hermes` spawn.
   4. If `which hermes` fails AND `~/.hermes/` is absent: notch shows *"Hermes is not installed. Please install Hermes Agent from <link> and restart AskAgent."* Exit early.
   5. (We do NOT install Hermes ourselves.)
2. **Permissions prompts** (one-time, all batched into a single welcome screen) — `[GLUE]` SwiftUI buttons that trigger `AVCaptureDevice.requestAccess(for: .audio)`, `AXIsProcessTrusted()`, and the Input Monitoring prompt; `[COPY]` speaktype's `entitlements` as the starting set of entitlements.
3. **faster-whisper venv + model setup** — `[GLUE]` Swift spawns `python3 -m venv ~/.askagent/stt-venv/` and `pip install faster-whisper` on first launch. Model weights auto-download from `guillaumekln/faster-whisper-medium` (INT8, ~1.5 GB) on first transcription request. Progress is shown inline in the notch as a status message. Cached for subsequent runs.
4. **Hermes plugin install** — `[MODIFY]` ping-island `HookInstaller.swift` (strip all non-Hermes profiles, rename `ping_island` → `askagent` in `BRIDGE_ARGS`, repoint binary path); reuse `writeManagedPluginDirectory` to create `~/.hermes/plugins/askagent/{plugin.yaml, __init__.py}` with `FileManager.createDirectory(withIntermediateDirectories: true)`.
5. **Ready state** — `[GLUE]` notch collapses; first prompt is "Press [hotkey] to ask Hermes."


- **Out of Scope:** (Features you explicitly decide _not_ to build right now)
	    - Future Features listed above
	    - Intel Mac support (Apple Silicon only)
	    - Multi-user accounts (single-user local install, single Mac)
	    - Multi-Mac sync (each install is independent; no cloud, no account)
	    - macOS App Store distribution (use unsigned `.dmg` distributed via GitHub Releases; users approve via System Settings → Privacy & Security → Open Anyway)
	    - Notarization (no Apple Developer Program subscription; users accept unsigned app via one-time security override)
	    - Concurrent parallel Hermes sessions (Hermes is a single-process CLI; AskAgent wraps one session at a time)

### 3. Technical Requirements

Establish the tools, platforms, and infrastructure required to build the software.

- **Platform:** [e.g., Web browser, iOS, Android, Windows]
	    macOS only (Apple Silicon required, Intel not supported). The "Dynamic Island" on macOS is implemented as a notch UI overlay at the top of the screen, around the camera cutout. Cursor movement into the region under the notch enters the overlay and the island expands.
- **Frontend (User Interface):** [e.g., HTML/CSS/JavaScript, React]
	    Swift (native macOS menu bar app positioning its window centered under the MacBook camera notch). Runs faster-whisper (Python subprocess) for on-device STT. **Borrow the notch panel + state machine from ping-island** (Apache-2.0). **Borrow the global hotkey + mic pipeline from speaktype** (MIT). **Do NOT link boring.notch** — it is GPL-3.0; we read it for design reference only.
- **Backend (Server/Logic):** [e.g., Python, Node.js]
	    **Swift + Python (STT only).** PTY harness is implemented in Swift using `Darwin.posix_spawn` + `forkpty`. STT runs via a Python faster-whisper subprocess managed by the Swift app. The Hermes plugin is the only other Python in the project, and it runs inside Hermes's own Python runtime — not ours.
	    - Swift manages: PTY session (spawn shell, preload Hermes, pipe transcribed text in, listen for output), UDS server (listens for plugin events from the Hermes subprocess), STT bridge (spawns faster-whisper subprocess, pipes WAV in, receives text out).
	    - **Borrow the Hermes plugin protocol from ping-island** (`HookInstaller.swift` Hermes section + `HookSocketServer.swift`): ping-island already implements the `~/.hermes/plugins/<name>/` plugin format with `on_session_start`, `pre_llm_call`, `pre_tool_call`, `post_tool_call`, `post_llm_call`, `on_session_end`, `on_session_finalize`, `on_session_reset` hooks over a local Unix socket. We copy that file, rename the bridge from `ping_island` to `askagent`.
	    Architecture: [Swift Frontend (UI + STT bridge + Swift PTY + Hermes hook receiver)] <--Unix domain socket--> [Hermes plugin subprocess (Python, runs inside Hermes)] <---> [PTY / Terminal (Hermes)]
- **Database:** [e.g., PostgreSQL, MongoDB]
		N/A
- **Third-Party Integrations:** [e.g., Stripe for payments, SendEmail for emails]
	    - Hermes (wrapped via local PTY + Hermes plugin protocol, no agent modification required)
	    - OpenClaw (deferred to future development)
	    - SwiftTerm (terminal rendering engine inside Swift)
	    - faster-whisper (SYSTRAN/faster-whisper, MIT) — Python subprocess for on-device STT, INT8 medium multilingual model
	    - KeyboardShortcuts (sindresorhus, MIT) — global hotkey capture for standard key combos
	    - ping-island (Apache-2.0) — copy/adapt notch panel, state machine, geometry helpers, and Hermes plugin protocol implementation
	    - speaktype (MIT) — copy/adapt mic audio pipeline, hotkey handling (including Fn/Globe key support via CGEvent tap), and the recording mic indicator UI

### Reuse Strategy (Glue, Don't Rewrite)

We follow a strict policy: **minimize custom code**. We only write glue that stitches pre-built pieces together. Source files we copy retain their original MIT/Apache-2.0 license headers and attributions.

**From ping-island (Apache-2.0) — `[COPY]` or `[MODIFY]`:**
- `PingIsland/UI/Window/NotchPanel.swift` — `[COPY]` borderless NSPanel with click-through toggle + CGEvent replay
- `PingIsland/UI/Window/NotchViewController.swift` — `[COPY]` PassThroughHostingView that accepts hits only inside a custom rect
- `PingIsland/UI/Window/NotchWindowController.swift` — `[COPY]` drives open/closed state via the view model
- `PingIsland/Core/NotchGeometry.swift` — `[COPY]` pure geometry helpers (~55 lines)
- `PingIsland/Core/NotchViewModel.swift` — `[MODIFY]` open/close/hover/idle/fullscreen state machine; strip the Claude/Codex/Gemini branches; keep only the parts we need
- `PingIsland/Core/ScreenNotchMetrics.swift` + `Core/Ext+NSScreen.swift` — `[COPY]` notch size detection from `safeAreaInsets` + `auxiliaryTopLeftArea`/`auxiliaryTopRightArea`
- `PingIsland/UI/Components/NotchShape.swift` — `[COPY]` SwiftUI Shape for the notch silhouette
- `PingIsland/Services/Hooks/HookInstaller.swift` (Hermes section, ~lines 2628–3032) — `[MODIFY]` generates `~/.hermes/plugins/askagent/{plugin.yaml, __init__.py}`; rename `ping_island` → `askagent` in `BRIDGE_ARGS` and plugin name; strip all non-Hermes `ManagedHookClientProfile` entries
- `PingIsland/Services/Hooks/HookSocketServer.swift` — `[MODIFY]` Unix-domain socket server that receives Hermes plugin events; strip Claude/Codex/Gemini parsing branches; keep Hermes schema + `HermesHookDebugStore`
- `PingIsland/Assets.xcassets/HermesLogo.imageset/` — `[FUTURE]` mascot reference for Phase 2 animation; Hermes gold courier-fox as a starting palette

**From speaktype (MIT) — `[COPY]` or `[MODIFY]`:**
- `speaktype/App/AppDelegate.swift` — `[MODIFY]` global hotkey machinery (two-layer: `KeyboardShortcuts.onKeyDown` + `CGEvent.tapCreate(.cgSessionEventTap, ...)`); `[GLUE]` redirect its notification handlers (`recordingStartRequested`, `recordingStopRequested`, `recordingCancelRequested`) to our `NotchViewModel` instead of `MiniRecorderWindowController`
- `speaktype/Constants/Shortcuts+Extensions.swift` — `[COPY]` shortcut definitions + notification names
- `speaktype/Services/AudioRecordingService.swift` — `[COPY]` full mic capture pipeline (`AVCaptureSession` + dual `AVAssetWriter`s, 16 kHz mono 16-bit PCM WAV)
- `speaktype/Services/WhisperService.swift` — `[REFERENCE-ONLY]` faster-whisper replaces speaktype's WhisperKit wrapper; we do not copy `WhisperService.swift`. Instead, we write `[GLUE]` a Swift bridge that spawns a Python faster-whisper subprocess.
- `speaktype/Services/ModelDownloadService.swift` — `[REFERENCE-ONLY]` faster-whisper handles model download automatically from Hugging Face on first use; no download service needed.
- `speaktype/Controllers/MiniRecorderWindowController.swift` — `[REFERENCE-ONLY]` panel config is informative but we don't ship a separate mic panel (the mic indicator lives inside the notch content view instead, see Feature 1)
- `speaktype/Views/Overlays/MiniRecorderView.swift` — `[MODIFY]` keep only the `Canvas` waveform drawing code (~25 lines) and the `VisualEffectBlur` helper; drop the rest; embed inside our notch content
- `speaktype/Resources/speaktype.entitlements` — `[REFERENCE-ONLY]` informational. We write our own minimal entitlements: `com.apple.security.device.audio-input` (mic), `com.apple.security.network.client` (model download from Hugging Face). We do NOT enable `automation.apple-events` or `files.user-selected.read-write` — AskAgent needs neither.

**From SYSTRAN/faster-whisper (MIT) — `[PYTHON]`:**
- `faster-whisper` Python package — STT engine. Uses CTranslate2 for INT8 quantized inference. API: `model = WhisperModel("medium", device="cpu", compute_type="int8")` then `segments, info = model.transcribe("audio.wav", language="en")`. Accepts 16 kHz mono WAV on disk. Model weights auto-downloaded from Hugging Face Hub on first use.

**Other SwiftPM deps — `[SWIFTPM]`:**
- `KeyboardShortcuts` (sindresorhus, MIT) — standard key combo capture
- `SwiftTerm` (MIT) — terminal rendering engine

**`[REFERENCE-ONLY]` — boring.notch (GPL-3.0).** Read for design ideas (fullscreen-hide, multi-display, SkyLight lock-screen overlay) but never copy or link. All algorithms we need are also implemented in ping-island under a permissive license.

### License Compatibility

| Source | License | Compatible |
|---|---|---|
| ping-island source | Apache-2.0 | Yes (attribution) |
| speaktype source | MIT | Yes (attribution) |
| faster-whisper (SYSTRAN) | MIT | Yes |
| KeyboardShortcuts | MIT | Yes |
| boring.notch | GPL-3.0 | No — never link or copy |

### Architecture Layers

The Core Development Roadmap - three clear technical layers:

**Resolution of "agent done" signal:** single source of truth = the Hermes plugin's `Stop` event delivered over the Unix domain socket to Swift. The Python PTY harness does NOT decide completion. When the plugin fires `Stop` (after a `Notification{assistant_message}` in the same session), Swift plays the notification sound. This applies to *all* agents uniformly — same trigger pattern as ping-island's multi-agent notification system. Resolution of memory question: Swift holds the entire session log in memory while the notch is open. A typical session log is under a few MB. We clear the buffer only when the notch collapses back to hidden. No paging, no on-disk reads after wake_up.

**Resolution of socket ownership:** Swift runs the Unix domain socket server. The Hermes Python plugin connects to Swift as a client and pushes structured event data. Swift listens, the plugin talks.

The three cooperating mechanisms (PTY mirror, Hermes plugin, UDS) all funnel through Swift as the central coordinator.

**Layer 1: The Voice Input (STT)** — `[COPY + PYTHON + GLUE]`
- `[PYTHON]` faster-whisper (SYSTRAN/faster-whisper, MIT) running as a Python subprocess spawned by the Swift app. Uses INT8 quantized Whisper medium (multilingual, ~1.5 GB VRAM). Model weights auto-download from Hugging Face (`guillaumekln/faster-whisper-medium`) on first run.
- `[COPY]` from speaktype (MIT): `AudioRecordingService.swift` handles mic capture (AVCaptureSession, 16 kHz mono 16-bit PCM WAV written to a temp file).
- `[GLUE]` AskAgent Swift code: on hotkey press → start recording to temp WAV file on disk. On hotkey release → stop recording → spawn `python3` subprocess running a bundled faster-whisper script → pass temp WAV path → receive transcribed text via stdout pipe → inject into notch text input field → proceed to Layer 2.
- `[MODIFY]` speaktype's `AppDelegate.swift`: hotkey handling — `KeyboardShortcuts.onKeyDown` for standard combos + `CGEvent.tapCreate(.cgSessionEventTap, ...)` for `Fn`/Globe keys. Includes terminal-app exclusion list (Terminal, iTerm2, Ghostty, VS Code, Cursor, etc.).
- `[MODIFY]` speaktype's `MiniRecorderView.swift`: keep only the `Canvas` waveform drawing snippet (~25 lines) + `VisualEffectBlur`; render inside our ping-island-derived notch content view (no separate `NSPanel`).
- Flow: user holds hotkey → Swift records mic to temp WAV → notch expands, shows live waveform → user releases hotkey → Swift stops recording → spawns faster-whisper subprocess → subprocess transcribes audio → text returned to Swift via stdout → notch displays transcribed text → text injected into PTY for Hermes.
- The Python subprocess script is bundled inside AskAgent.app (e.g., `AskAgent.app/Contents/Resources/stt_transcribe.py`). On first launch, it auto-installs faster-whisper and huggingface_hub into a managed venv at `~/.askagent/stt-venv/`. Subsequent launches reuse the cached venv and cached model weights.
- Model weights are cached at `~/.cache/huggingface/hub/` (Hugging Face default) or `~/.askagent/models/` if redirected.

**Layer 2: The Terminal Wrap (PTY + Hermes plugin)** — `[MODIFY + GLUE]`
- We make a Hermes plugin because ping-island does, for the same reason: we need a deterministic signal for "Hermes finished responding" without modifying Hermes itself. The plugin is Hermes's documented extension point — we register handlers on `ctx` and forward events to our Swift app over a socket. Without the plugin we'd be reverse-engineering PTY output to detect completion, which is fragile.
- Two cooperating mechanisms:
  1. **PTY harness (Swift)** — `[GLUE]`: spawn invisible shell via `Darwin.posix_spawn` + `forkpty`, preload Hermes, pipe transcribed text in, mirror stdout to `~/.askagent/current_session.log`. **No reference repo has a Swift PTY harness — we write it ourselves.** This eliminates the Python distribution question: the AskAgent `.dmg` ships zero Python.
  2. **Hermes plugin (Python, installed into `~/.hermes/plugins/askagent/`)** — `[MODIFY]` from ping-island's `HookInstaller.swift` Hermes section: rename `ping_island` → `askagent` in `BRIDGE_ARGS` and `plugin.yaml` `name:`. plugin registers 8 Hermes hook handlers on `ctx`, which forward events over the UDS to Swift. **Real Hermes callback signatures** (verified — see "Hermes Plugin Contract" section below):
     - `on_session_start(session_id, model, platform)` → emit `SessionStart`
     - `pre_llm_call(session_id, user_message, conversation_history, is_first_turn, model, platform)` → emit `UserPromptSubmit`
     - `pre_tool_call(tool_name, args, task_id)` → emit `PreToolUse`
     - `post_tool_call(tool_name, args, result, task_id, duration_ms)` → emit `PostToolUse` (or `PostToolUseFailure` on error result)
     - `post_llm_call(session_id, user_message, assistant_response, conversation_history, model, platform)` → emit `Notification{notification_type="assistant_message", message=assistant_response}`
     - `on_session_end(session_id, completed, interrupted, model, platform)` → emit `Stop`. **Note: real Hermes callback does NOT include `last_assistant_message`** — ping-island fabricates that field by caching the most recent `post_llm_call` reply locally. We do the same in our copy.
     - `on_session_finalize(session_id, platform)` → emit `SessionEnd`
     - `on_session_reset(session_id, platform)` → re-emit `SessionStart` idempotently
- `[MODIFY]` ping-island's `HookSocketServer.swift`: Swift side consumes the events. Strip Claude/Codex/Gemini parsing branches; keep Hermes schema + `HermesHookDebugStore` (we'll repoint its log dir to `~/.askagent/plugin-debug/`).
- `[GLUE]` add visibility layer on top of the silent `_emit`: log every emission attempt to `~/.askagent/plugin.log`. (Dead-plugin watchdog deferred to a future release; not an MVP concern.)
- `[GLUE]` edit `~/.hermes/config.yaml` on first launch to add `askagent` to `plugins.enabled` (Hermes plugins are opt-in — see Hermes Plugin Contract below).
- **How we detect "Hermes finished responding":** single source of truth = the plugin's `Stop` event delivered over the UDS to Swift. ping-island reconstructs this signal as a *conjunction* of two events: `post_llm_call` (→ `Notification{assistant_message}`) carries the reply text but is *not* a turn-end by itself; it is followed by `on_session_end` (→ `Stop`, status: `idle`) for non-Codex providers. Our notification sound + "agent done" indicator should fire on the `Stop` event after a `Notification{assistant_message}` has been received in the same session. `on_session_finalize` (→ `SessionEnd`) is the harder "session closed" signal (status: ended) — different UI affordance. **The Swift PTY harness does NOT participate in completion detection.** All event handling happens in Swift via the socket server it owns.

**Layer 3: The Notch Interface (Swift Dropdown)** — `[COPY + MODIFY + GLUE]`
- `[COPY]` ping-island's notch panel + state machine (Apache-2.0): `NotchPanel.swift`, `NotchViewController.swift`, `NotchWindowController.swift`, `NotchGeometry.swift`, `NotchShape.swift`, `ScreenNotchMetrics.swift`, `Ext+NSScreen.swift`.
- `[MODIFY]` ping-island's `NotchViewModel.swift`: open/close/hover/idle/fullscreen state machine; strip Claude/Codex/Gemini branches; keep only Hermes-aware paths.
- `[GLUE]` SwiftUI content rendered inside the expanded panel — our AskAgent-specific views (transcript, tool-call cards, "thinking" shimmer, mic waveform, typed-input fallback field, session chooser). All visual content is ours.
- Window centered under the MacBook camera notch; notch geometry derived from `safeAreaInsets` + `auxiliaryTopLeftArea`/`auxiliaryTopRightArea` (via the `[COPY]` metrics file).
- While hidden: stays collapsed, listens for the `Stop` event (conjunction with `Notification{assistant_message}`) from the Hermes plugin, then plays the notification sound (`[FUTURE]` Phase 2: mascot animation on top, using ping-island's `HermesLogo` assets as starting reference).
- While hovered: expands downward, wakes up the connection, uses `[SWIFTPM]` SwiftTerm to paint `current_session.log` onto the screen so the user sees the agent's live reasoning grid. Full session scrollback is preserved (no truncation).
- The recording mic indicator (when user is dictating) is rendered inside the notch content view using `[MODIFY]` speaktype's `Canvas` waveform drawing code — no separate `NSPanel` needed.

### Terminal Integration Method

**Dual-channel approach: PTY mirror + Hermes plugin**

1. **PTY mirror (for raw terminal output):** the Swift PTY harness spawns an invisible shell via `forkpty`, preloads Hermes, pipes transcribed text into it, and mirrors stdout to `~/.askagent/current_session.log`. SwiftTerm in Swift renders this log on hover. No modifications to Hermes required; ANSI colors and formatting preserved.
2. **Hermes plugin (for structured events):** ping-island already implements Hermes's plugin protocol in `HookInstaller.swift`. We copy that file, rename the bridge from `ping_island` to `askagent`, and install `~/.hermes/plugins/askagent/{plugin.yaml, __init__.py}` on first launch. The plugin sends `pre_llm_call` / `post_llm_call` / `pre_tool_call` / `post_tool_call` / `on_session_*` events over a local Unix domain socket. Swift receives them via the reused `HookSocketServer.swift`.
3. **Why both?** The PTY gives us full visual fidelity (colors, spinners, tool-call output) without reimplementing Hermes's UI. The plugin gives us deterministic, structured events (especially `post_llm_call` for completion detection, and `pre_tool_call` for permission prompts). Together they cover what a raw-PTY wrapper would have to reverse-engineer.

**Pros:** zero modifications to Hermes, full visual fidelity, deterministic event signals, completion detection via `post_llm_call` (no idle heuristic).
**Cons:** the AskAgent bundle ships the Swift app + the Hermes plugin subprocess (Python, lives inside Hermes). The PTY stream is still messy; we keep SwiftTerm for rendering.

### Notch Rendering Approach: Stream-on-Demand — `[GLUE]`

Since the Dynamic Island stays entirely hidden under the notch while the agent runs, nothing is rendered visually during the "thinking" phase. The app stays prepared for the moment the user hovers. **This entire protocol is AskAgent-written glue** — no reference repo covers it.

Swift ↔ Hermes-plugin transport: **Unix domain socket** (e.g. `~/.askagent/agent.sock`). **Swift owns the socket and runs the server.** The Hermes Python plugin connects as a client and pushes structured event data (the 8 hook events). Line-delimited JSON framing sits on top. The socket carries only structured Hermes plugin events (plugin → Swift). Text input flows Swift → Swift PTY harness directly (no IPC). Terminal log streaming happens via the on-disk file (`~/.askagent/current_session.log`) — SwiftTerm reads it directly when the user hovers. Audio stays in-process inside Swift (no IPC).

**Memory policy:** Swift holds the entire session log in memory while the notch is open. A typical session is under a few MB. The buffer is cleared only when the notch collapses back to hidden. No paging, no on-disk re-reads after wake_up.

**Step 1: While the Notch is Hidden** — `[GLUE]` Swift PTY harness
- Hermes runs inside the Swift PTY harness.
- The Swift PTY harness writes live terminal output to a temporary raw text log file on disk (e.g. `~/.askagent/current_session.log`) in UTF-8, line-buffered, with escape codes preserved as-is.
- The Swift PTY harness sends nothing to itself while hidden. Swift memory usage stays near zero.

**Step 2: When the User Hovers (Wake-Up Phase)** — `[GLUE]` Swift side + `[COPY]` ping-island hover detection
- `[COPY]` Swift detects the hover event under the notch (ping-island `NotchViewModel.swift`) and plays the dropdown expansion animation.
- `[SWIFTPM]` SwiftTerm reads `~/.askagent/current_session.log` from byte 0 in one pass, renders the full history instantly, then continues tailing the file for new lines as long as the window stays open.

**Step 3: When the Cursor Leaves (Sleep Phase)** — `[GLUE]` Swift side
- `[COPY]` Dropdown closes (ping-island state machine).
- `[GLUE]` Swift clears the SwiftTerm text buffer from memory, freeing resources.

Result: zero memory overhead while hidden, instant full-history terminal view the moment the user hovers, with no arbitrary scrollback truncation and no socket round-trips for the log stream itself.

### Distribution

- **Unsigned `.dmg` via GitHub Releases.** No Apple Developer Program subscription needed. No notarization. No App Store.
- Packaging is a simple `[GLUE]` script: build via `xcodebuild`, package into `.dmg` via `create-dmg` or `hdiutil`. No `codesign --deep --options=runtime`, no `xcrun notarytool`.
- **User install flow:** download `.dmg`, drag app to `/Applications`, launch. macOS blocks unsigned apps by default. User goes to **System Settings → Privacy & Security → scroll to "AskAgent was blocked from opening" → click Open Anyway → confirm.**
- Trade-off: users see a one-time Gatekeeper warning. No expiry, no recurring prompts. This is acceptable for a developer tool distributed outside the App Store.
- Bundle ID: `com.askagent.app` (already set in `project.yml`).
- Published on GitHub Releases when MVP ships.
- No auto-updater in MVP (Sparkle deferred to Phase 2).

### Python Distribution (RESOLVED: option 3, Swift-only PTY harness)

macOS does not ship Python 3 since 3.12.3. **Resolution: option 3 — Swift-only PTY harness.** The AskAgent app bundle ships zero Python. The PTY is spawned directly from Swift using `Darwin.pospos_spawn` + `forkpty`. The Hermes plugin is the only Python in the project, and it lives inside Hermes's Python runtime (not ours). This means:
- No Python distribution question (no brew, no vendoring, no interpreter).
- The Hermes presence check still applies (Hermes itself ships Python as a runtime dependency; we just don't).
- The "UDS server in Python" inventory entry collapses — Swift is the only socket listener. The plugin subprocess connects to Swift.

### Project LICENSE

- Our license: TBD (MIT or Apache-2.0 recommended; both are compatible with the upstream Apache-2.0 / MIT code we vendor).
- A `NOTICE` file lists upstream projects and their licenses: ping-island (Apache-2.0), speaktype (MIT), faster-whisper (MIT), KeyboardShortcuts (MIT), SwiftTerm (MIT).
- All copied source files retain their original copyright + license headers per Apache-2.0 §4 / MIT terms.

### Log File Encoding

- `~/.askagent/current_session.log` is **UTF-8, line-buffered, escape codes preserved as-is**.
- Swift PTY harness writes raw bytes from the PTY's stdout without decoding.
- Swift opens with `String(data:encoding: .utf8)` or streams line-by-line; SwiftTerm parses ANSI escapes natively.

### Log File Rotation

- **Rotate per session start.** Every time the user holds Left Option + Cmd and starts a brand-new conversation with Hermes, the Swift PTY harness wipes `current_session.log` and starts writing the new one from scratch.
- Rationale: keeps the file small so SwiftTerm can instantly read and render the entire history without pagination or chunked loading; prevents unbounded growth over weeks of use.
- Old sessions are not preserved on disk. (Long-term session history is a Phase 2 item; MVP is single-session-only.)

### Resolved Design Decisions

Decisions made in this planning round, all locked:

| Question | Resolution |
|---|---|
| Python distribution | **Vendored STT bridge with managed venv.** AskAgent `.dmg` ships `stt_transcribe.py` inside the app bundle. On first run, Swift spawns `python3 -m venv ~/.askagent/stt-venv/` and `pip install faster-whisper` into it. Subsequent runs use the cached venv. Model weights auto-download to Hugging Face cache. The PTY harness remains Swift-only (no Python needed for that). |
| Hermes presence check | Run `which hermes`. If found, proceed. If missing but `~/.hermes/` exists, show inline notch dialog: *"Paste your custom path below"*; save to `UserDefaults`. If both missing, hard error directing to installer. |
| Hotkey default | **Left Option + Cmd**, hold-to-talk. Customization deferred to Phase 2 Settings UI. |
| STT model location | `~/.cache/huggingface/hub/` (Hugging Face default) — medium INT8 ~1.5 GB. Alternatively can be redirected to `~/.askagent/models/` via env var. |
| Single-user / single-Mac | Confirmed. No accounts, no cloud, no cross-device sync. Plugin installs per-user; `.dmg` installs per-user to `/Applications`. |
| Session chooser data | Read Hermes's session output directories directly from the filesystem. No copy of ping-island's `SessionStore`. |
| App teardown | Quit → broadcast interrupt signal down to spawned PTY process descriptor. No orphan processes. |
| Notifications | Follow ping-island's notification system. |
| Distribution model | Unsigned `.dmg` on GitHub Releases. No notarization, no App Store. Users approve via System Settings → Privacy & Security → Open Anyway. |
| App icon, Sparkle auto-update, telemetry | All deferred to Phase 2. |
| Concurrent parallel Hermes sessions | Out of scope. AskAgent wraps one Hermes session at a time. |
| Log file rotation | Rotate per session start. `current_session.log` is wiped whenever the user starts a new conversation. Old sessions not preserved. |
| MVP done criterion | See end-to-end test checklist below. |

### 4. User Flow & Structure

Map out how a user navigates through the application.

- **Main Screens/Pages:**

    1. Dynamic island shrinks beneath the notch
		- Hidden state: stays collapsed, listening for the Hermes plugin's `Stop` event. The Swift PTY harness writes agent output to `current_session.log` only; no UDS traffic is generated for the log stream itself.

	2. Dynamic island expands on hover or shortcut
		- Shows the input question (from STT or typed text) and the agent's live reasoning grid rendered by SwiftTerm from `current_session.log`.
		- Data flow when expanded:
			- Swift (Frontend) → Writes transcribed or typed text directly into the Swift PTY harness (same process, no UDS hop).
			- Swift PTY harness → Forwards text to the invisible shell running Hermes.
			- Shell → Streams live output back to Swift PTY harness → Written to `current_session.log` → SwiftTerm reads from byte 0 on hover → renders.

- **Key User Steps:** [e.g., User lands on home page -> Clicks sign up -> Completes profile -> Arrives at dashboard]
	    - User presses the global hotkey. — `[MODIFY]` speaktype `AppDelegate.swift` (hotkey machinery, terminal-app exclusion)
	    - Notch prompts: continue previous session or start new one? Default = new session. — `[GLUE]` session chooser SwiftUI view (state from `[MODIFY]` ping-island `HookSocketServer.swift` events)
	    - Dynamic island pops up under the notch. — `[COPY]` ping-island `NotchWindowController.swift`
	    - Swift records microphone audio to a temp WAV file (16 kHz mono 16-bit PCM). — `[COPY]` speaktype `AudioRecordingService.swift`; live waveform drawn via `[MODIFY]` speaktype `MiniRecorderView.swift` `Canvas` snippet embedded in our notch content view.
	    - Alternatively, the user hovers the cursor under the notch to expand the island and type directly into the text field. — `[GLUE]` typed-input SwiftUI view; `[COPY]` ping-island hover-to-expand
	    - Transcribed/typed text is written directly into the Swift PTY harness (same process). — `[GLUE]` Swift PTY harness (`write`)
	    - Dynamic island collapses back under the notch. — `[COPY]` ping-island `NotchViewModel.swift` (idle state machine)
	    - The Hermes plugin fires `Stop` over the UDS when Hermes finishes responding (deterministic signal — no idle heuristic). — `[MODIFY]` ping-island `HookInstaller.swift` (Hermes section, renamed `askagent`)
	    - Notification sound plays (and in future, mascot blinks) to alert the user. — `[MODIFY]` ping-island notification asset (sound) + `[FUTURE]` ping-island mascot asset (`HermesLogo`) animated on top
	    - User hovers under the notch → Dynamic Island expands → SwiftTerm instantly paints the full session log from byte 0 + continues live stream. User can scroll back through the entire session history. — `[SWIFTPM]` SwiftTerm + `[GLUE]` stream-on-demand wake/sleep protocol over UDS

### Global Hotkey

- Implemented via speaktype's two-layer approach: `KeyboardShortcuts.onKeyDown` for standard combos + `CGEvent.tapCreate(.cgSessionEventTap, ...)` for `Fn`/Globe keys.
- **Default: Left Option + Cmd, hold-to-talk.** Recording starts on key-down, stops on key-up. Final behavior is hardcoded for MVP; user customization is a Phase 2 (Settings UI) item.
- Includes the terminal-bundle-id exclusion list copied from speaktype (Terminal, iTerm2, Ghostty, VS Code, Cursor, etc.) so we don't capture keystrokes when the user is typing in a real terminal.

### macOS Permissions Required

- Microphone access (for Whisper recording).
- Accessibility (needed for global hotkey capture, since the shortcut is intercepted at the OS level). This is **not** required for PTY injection — see below.
- Input Monitoring (often needed alongside Accessibility for global hotkey listeners on macOS).
- File system access to `~/.askagent/` (sandboxed apps would need an entitlement; non-sandboxed .dmg does not).

**PTY injection does NOT require Accessibility (AXAPI).**
Because the Python backend spawns its own background process (the shell running Hermes) directly under its own control, using `pty.write()` or the process's standard input streams is entirely legal within the standard macOS app sandbox. No TCC permission is needed for the injection path itself. We therefore do **not** ship with Automation or AppleScript permission prompts in MVP.
### 5. Timeline & Milestones

Break the development process into manageable phases with estimated completion dates.

| **Phase**                     | **Description**                                              | **Estimated Target Date** |
| ----------------------------- | ------------------------------------------------------------ | ------------------------- |
| **Phase 1: Design**           | Wireframes, UI design, and database schema layout.           | [Date]                    |
| **Phase 2: Core Development** | Building the backend logic and primary frontend screens.     | [Date]                    |
| **Phase 3: Integration**      | Connecting the frontend to the backend and adding databases. | [Date]                    |
| **Phase 4: Testing & Fixes**  | Bug tracking, user testing, and performance optimization.    | [Date]                    |
| **Phase 5: Deployment**       | Launching the software to a live server.                     | [Date]                    |

### MVP Done — End-to-End Acceptance Test

The MVP is officially complete when the following end-to-end test passes successfully on a clean install on Apple Silicon:

- [ ] **First Run:** The app launches, checks for Hermes, and successfully creates the `~/.hermes/plugins/askagent/` directory structure (`plugin.yaml` + `__init__.py`).
- [ ] **Trigger:** The user holds Left Option + Cmd; the notch instantly drops down and displays a moving microphone audio waveform view.
- [ ] **Transcription:** The user speaks a prompt (e.g., "What files are in this directory?") and releases the keys; the faster-whisper engine cleanly translates the speech to text.
- [ ] **Execution:** Swift pipes that text directly into the interactive background shell PTY, and the notch view smoothly collapses back to its hidden state.
- [ ] **Completion Alert:** The background Hermes plugin detects the end of the turn and sends a `Stop` event over the local Unix socket; AskAgent immediately catches this signal and plays the native ping-island notification audio alert.
- [ ] **Review:** The user hovers their mouse cursor under the camera notch, causing the dropdown panel to expand and show the complete terminal reasoning history rendered accurately with ANSI colors.

If all six boxes pass, MVP ships. Anything beyond this is Phase 2.

**Where the six stand (2026-11-17).** The boxes stay unticked because this test has
never been run end to end on a clean install, and four of them no longer match the app:

| # | Check | State |
|---|---|---|
| 1 | First Run | ✅ built — plugin directory is written and enabled in `~/.hermes/config.yaml` on every launch |
| 2 | Trigger | ✋ removed — voice input was taken out on 2026-11-17 |
| 3 | Transcription | ✋ removed with voice input |
| 4 | Execution | ✋ removed with voice input — you type into the terminal tab directly |
| 5 | Completion Alert | ⬜ half — the `Stop` event arrives and marks the session done; no sound plays |
| 6 | Review | ✅ built — live SwiftTerm view with 10 000 lines of scrollback |

The checklist needs rewriting for the tabbed-terminal app before it can gate a release.

### Build Slice Order (1 → 7 → MVP)

The MVP is built incrementally across 7 slices. Each slice produces something small, reviewable, and testable in isolation before the next slice begins. The slice order does **not** match the MVP acceptance test order — slice 3 (Swift PTY harness) is built before slice 2 (Hermes plugin) because the PTY is the highest-risk single unknown and is de-risked first.

| # | Slice | Tag | Testable artifact |
|---|---|---|---|
| 1 | **Hello-world menu-bar app + SwiftPM wiring** — bootstrap Xcode project, wire 3 pinned SwiftPM deps, ship a bootable menu-bar icon with Quit. **DONE.** | `[GLUE]` | App launches, menu-bar icon visible, Quit works. |
| 2 | **Vendor + strip the Hermes plugin generator** — copy `HookInstaller.swift` Hermes section from ping-island; rename `ping_island` → `askagent`; strip non-Hermes profiles. Writes `~/.hermes/plugins/askagent/{plugin.yaml, __init__.py}`. | `[MODIFY]` | `cat ~/.hermes/plugins/askagent/plugin.yaml` matches the verified contract. |
| 3 | **Standalone Swift PTY harness** — spawn shell via `Darwin.posix_spawn` + `forkpty`, pipe text in, mirror stdout to `~/.askagent/current_session.log`. Built as a separate executable target inside the Xcode project for testability. | `[GLUE]` | CLI smoke test: `AskAgentPTYTest` spawns a shell, types input, reads back output. Hardest single unknown proven before UI work. |
| 4 | **Vendor speaktype's mic + hotkey files** — copy `AudioRecordingService.swift` and `AppDelegate.swift` from speaktype; redirect notification handlers to our `NotchViewModel`. Write `[GLUE]` STT bridge: Swift records mic to temp WAV, then spawns Python faster-whisper subprocess for transcription. Hardcoded Left Option + Cmd hotkey, hold-to-talk. | `[MODIFY]` + `[COPY]` + `[GLUE]` | Hold hotkey, speak, see transcribed text in notch. No PTY yet. |
| 5 | **Vendor + strip `HookSocketServer.swift`** — Swift UDS server listens at `~/.askagent/agent.sock`; Hermes plugin from slice 2 connects as a client and pushes events. Log every emission to `~/.askagent/plugin.log`. | `[MODIFY]` | Boot Hermes once with our plugin installed; tail `~/.askagent/plugin.log` and confirm all 8 hook events fire in real time. **Real Hermes integration proven before any UI work.** |
| 6 | **Vendor notch UI files from ping-island** — `NotchPanel.swift`, `NotchViewController.swift`, `NotchWindowController.swift`, `NotchGeometry.swift`, `NotchShape.swift`, `ScreenNotchMetrics.swift`, `Ext+NSScreen.swift`, and a stripped `NotchViewModel.swift` (Claude/Codex/Gemini branches removed). | `[COPY]` + `[MODIFY]` | Notch appears under the camera cutout, hover expands it with the 0.24s delay ping-island uses, click-through works outside the panel shape. No mic, no PTY yet — pure UI. |
| 7 | **Glue everything end-to-end** — SwiftUI notch content views (transcript, mic waveform embed, typed-input fallback, session chooser), notification sound wired to `Stop` event, app quit handler that interrupts the PTY, session chooser reading Hermes's session directories directly from the filesystem. | `[GLUE]` | All 6 items in the MVP Done checklist pass. **MVP ships.** |

**Slice status (2026-11-17):**

| # | State | Note |
|---|---|---|
| 1 | ✅ | Menu-bar app with Open Notch, a test-line sender and Quit |
| 2 | ✅ | `HermesPluginInstaller` + `HermesConfigEditor`; plugin is now v1.1.0 and wraps events in the bridge envelope |
| 3 | ✋ | Built, then replaced by SwiftTerm's `LocalProcess` in `cba7b38`. `~/.askagent/current_session.log` no longer exists |
| 4 | ✋ | Built (mic pipeline, STT bridge, waveform), then removed on 2026-11-17 — voice input is no longer wanted. Only the hotkey event tap survives, for toggle-notch |
| 5 | ✅ | `HookSocketServer` at `~/.askagent/agent.sock`, later upgraded to two-way for approvals |
| 6 | ✅ | Notch shell shipped, but as a boring.notch port (6b) rather than ping-island's; hover open delay is now 20 ms |
| 7 | 🔄 | Built: quit handler that kills the shells (the waveform embed was built and removed with voice input). Replaced: transcript view, typed-input field and session chooser (the terminal tabs cover them). Not built: notification sound, `.dmg` script. The MVP as written here never shipped |

**Slice dependencies:** 2, 3, 4 are independent and could be done in any order. 5 depends on 2 (needs the plugin to exist). 6 depends on nothing (pure UI). 7 depends on all of 1–6.

**Why slice 3 before slice 2:** the Swift PTY harness is the only piece of code in the entire project for which we have **zero reference implementations** (none of ping-island, speaktype, or our other dependencies has a Swift PTY harness). Proving `forkpty` works on Apple Silicon before we wire 5,000 lines of vendored code on top of it lets us catch the riskiest unknown first.

### 6. Risk Management & Constraints

Identify potential roadblocks before they happen.

- **Technical Risks:** [e.g., Learning a new programming language might slow down development]
	- Hermes plugin protocol (ping-island-derived) gives us a deterministic `post_llm_call` + `Stop` completion signal — the earlier 1.5s idle heuristic concern is **resolved**. — `[MODIFY]` ping-island
	- SwiftTerm rendering with ANSI escapes / colors must match the live PTY output byte-for-byte, or formatting will look wrong on hover. — `[SWIFTPM]` SwiftTerm + `[GLUE]` Swift PTY harness feeds raw bytes through unchanged
	- faster-whisper medium INT8 model size (~1.5 GB VRAM) vs. latency tradeoff on Apple Silicon. The INT8 quantized medium model runs efficiently on Apple Silicon via CTranslate2 (CPU + optional Metal). On first run, the model auto-downloads from Hugging Face (~1.5 GB). Subsequent runs use the cached weights. — `[PYTHON]` faster-whisper + `[HUGGINGFACE]` guillaumekln/faster-whisper-medium
	- faster-whisper requires Python with `pip install faster-whisper` to be available. The app manages a venv at `~/.askagent/stt-venv/` and auto-installs on first launch. If the user's system Python lacks compatible NumPy/CTranslate2 wheels (Apple Silicon), installation falls back to a clear error message. No Python in the app bundle itself — the Python runtime is the system or Homebrew Python.
	- faster-whisper requires macOS 12.0+ (CTranslate2 system requirement). Apple Silicon is strongly recommended for INT8 performance.
	- Apple Silicon-only requirement limits the addressable user base. — `[GLUE]` build setting
	- Streaming the full session log from byte 0 on wake_up could be heavy for very long sessions; SwiftTerm must handle large scrollback efficiently and bound memory. — `[GLUE]` + `[SWIFTPM]` SwiftTerm
	- `[MODIFY]` ping-island's `NotchViewModel.swift` is ~1000 lines and entangled with Claude/Codex/Gemini branches; carefully strip the unrelated agent code without breaking the state machine.
	- `[MODIFY]` ping-island's `HookInstaller.swift` Hermes section hard-codes the bridge binary path and plugin name as `ping_island`; we must rename to `askagent` and repoint at our helper.
	- `[MODIFY]` speaktype's `AppDelegate.swift` is tied to its `MiniRecorderWindowController`; we need to redirect its notification handlers to our notch view model.
	- ~~Hermes plugin discovery path unverified~~ — verified against [Hermes docs](https://hermes-agent.nousresearch.com/docs/user-guide/features/plugins): path is `~/.hermes/plugins/<name>/`, manifest is `plugin.yaml` with `provides_tools:` + `provides_hooks:` lists, `__init__.py` must define `register(ctx)`. All 8 hook names ping-island registers exist in the real API.

### Hermes Plugin Contract (verified against official docs)

Source: https://hermes-agent.nousresearch.com/docs/user-guide/features/plugins and https://hermes-agent.nousresearch.com/docs/user-guide/features/hooks

**Manifest (`~/.hermes/plugins/askagent/plugin.yaml`):**
```yaml
name: askagent
version: 1.0.0
description: Forward Hermes Agent plugin hooks to AskAgent over a Unix socket
provides_hooks:
  - on_session_start
  - pre_llm_call
  - pre_tool_call
  - post_tool_call
  - post_llm_call
  - on_session_end
  - on_session_finalize
  - on_session_reset
```
(No `provides_tools:` because AskAgent registers hooks only.)

**`__init__.py`** must define `def register(ctx):` and call `ctx.register_hook(name, callback)`. `register` runs once at Hermes startup.

**Real callback signatures** (from Hermes docs — supersedes ping-island's assumed names):

| Hook | Signature |
|---|---|
| `pre_tool_call` | `(tool_name: str, args: dict, task_id: str, **kwargs)` |
| `post_tool_call` | `(tool_name: str, args: dict, result: str, task_id: str, duration_ms: int, **kwargs)` |
| `pre_llm_call` | `(session_id: str, user_message: str, conversation_history: list, is_first_turn: bool, model: str, platform: str, **kwargs)` — return `{"context": str}` to inject |
| `post_llm_call` | `(session_id: str, user_message: str, assistant_response: str, conversation_history: list, model: str, platform: str, **kwargs)` — return ignored |
| `on_session_start` | `(session_id: str, model: str, platform: str, **kwargs)` |
| `on_session_end` | `(session_id: str, completed: bool, interrupted: bool, model: str, platform: str, **kwargs)` — **no `last_assistant_message` field, despite ping-island fabricating one** |
| `on_session_finalize` | `(session_id: str \| None, platform: str, **kwargs)` |
| `on_session_reset` | `(session_id: str, platform: str, **kwargs)` |

**All callbacks must accept `**kwargs` for forward compatibility** (per Hermes docs).

**Opt-in requirement:** general plugins are disabled by default. After dropping files into `~/.hermes/plugins/askagent/`, we must also add `askagent` to `plugins.enabled` in `~/.hermes/config.yaml`. ping-island's `HookInstaller.swift` already does this; we keep that step.

**Plugin process model:** the plugin's `register()` runs inside Hermes's Python process at startup. ping-island's bridge pattern (spawning a subprocess via `subprocess.Popen(bridge_args, stdin=PIPE)`) is a *bridge* layered on top of the in-process `register()` — the bridge subprocess pushes events to Swift over the socket. We copy that pattern.

**Discovery paths we use vs. paths we don't:**
- `~/.hermes/plugins/<name>/` — user plugins ✓
- `~/.hermes/hooks/<name>/` — gateway hooks only, **will not fire in Hermes CLI**. Do not use.
- `.hermes/plugins/<name>/` — project-local, requires `HERMES_ENABLE_PROJECT_PLUGINS=true`. Not used.
	- Hermes plugin emission is fire-and-forget: ping-island's `_emit` swallows `subprocess.Popen` exceptions silently. We must add our own visibility — `[GLUE]` log to `~/.askagent/plugin.log` on every emission attempt. (Dead-plugin watchdog deferred to a future release; not an MVP concern.)
	- faster-whisper first-run model download (~1.5 GB on first launch) — auto-downloaded by faster-whisper from Hugging Face `guillaumekln/faster-whisper-medium` on first transcription request. Progress is shown inline in the notch. Subsequent runs use cached weights. — `[PYTHON]` faster-whisper + `[HUGGINGFACE]` hub
	- speaktype's `AppDelegate.swift` is tightly coupled to its own `MiniRecorderWindowController` (its notification handlers call directly into that controller). For AskAgent we redirect those notifications to our ping-island-derived `NotchViewModel` instead. This is glue code, not a rewrite — we just swap the receiver.

- **Resource Constraints:** [e.g., Limited budget, limited time per week]

- **Dependencies:** [e.g., Waiting on approval for a specific third-party API tool]
	- **The Hermes CLI must already be installed by the user.** AskAgent does NOT install Hermes. On startup we run a presence check; if missing we surface a friendly first-run error and exit. If Hermes disappears mid-session, the PTY exits non-zero and the error shows verbatim.
	- macOS will prompt the user to grant Microphone, Accessibility, and Input Monitoring permissions on first use; without these the app cannot function. PTY injection does not require any additional TCC permission.
	- **First-time setup** writes `~/.hermes/plugins/askagent/{plugin.yaml, __init__.py}` automatically (ping-island's `writeManagedPluginDirectory` pattern). The plugin is templated, not validated against a live Hermes instance; if Hermes changes its `ctx.register_hook()` semantics in a future version, our plugin may silently stop emitting events. Detection = "no events received for N seconds."
	- We depend on the speaktype, ping-island, and faster-whisper repos continuing to ship the bits we copy. If any of these are abandoned or restructure their files, we own the integration code thereafter.

- **Error Handling Strategy:**
	- Since AskAgent is a thin wrapper around the terminal, agent errors (crash, network failure, missing binary, permission denied inside the shell) are surfaced to the user verbatim from the PTY output, rather than translated into custom error UI.
	- **Hermes must already be installed by the user.** AskAgent does NOT install Hermes. On startup, the Swift app runs a `which hermes` (or checks `/opt/homebrew/bin/hermes`, `/usr/local/bin/hermes`) and if missing, surfaces a friendly first-run error in the notch directing the user to install Hermes. The same check runs before spawning the PTY; if Hermes disappears mid-session, the helper exits non-zero and the error is shown verbatim from the PTY output. — `[GLUE]` ~30 lines in Swift.
	- The Hermes plugin install path (`~/.hermes/plugins/askagent/`) IS automatic — `[MODIFY]` ping-island's `writeManagedPluginDirectory` (reuses `FileManager.createDirectory(withIntermediateDirectories: true)`). We copy that helper and run it once on first launch. We do NOT install or manage Hermes itself.
	- We do NOT verify plugin validity against a live Hermes instance; we trust the templated `plugin.yaml` + `__init__.py`. If the user's Hermes version changes its `ctx.register_hook()` semantics, the plugin will silently stop emitting events — we surface this as "no events received for N seconds, check Hermes logs" rather than crashing. — `[GLUE]` watchdog timer in `HookSocketServer` or `NotchViewModel`.

### Code Signing & Distribution Constraints (added during slice 5 verification)

- **The hotkey does NOT actually need an Accessibility TCC grant to fire.** The slice-4
  hotkey router uses `NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged)` (the
  global monitor path), which only requires that the process can read events from the
  WindowServer. That works without Accessibility TCC. The `CGEvent.tapCreate(...,
  .cgSessionEventTap, ...)` event-tap path (used for the suppression tap that hides
  modifier events from terminal apps) **does** need Accessibility, but its failure is
  non-fatal — we log and continue. Verified: with no Accessibility grant for
  `com.askagent.app` in TCC.db, the global monitor still fires on Left Option+Cmd. This
  is why the earlier `StartAskAgent.command` Terminal-inheritance workaround was not
  strictly necessary for slice-4 verification.

- **`AXIsProcessTrustedWithOptions` was added in commit `225fe24` and removed after
  verifying it solved a non-problem.** The call was returning `true` via a stale Allowed
  TCC entry from earlier manual testing. We removed it because:
  1. The hotkey works without it.
  2. macOS's "anchor apple" prompt path with Apple Development cert (no anti-malware OID)
     produces an invisible `Denied (System Set)` TCC entry that is hard to clean up.
  3. End users would still hit the same prompt issue even if we re-added it.

- **System Settings `+` button behavior** (manually adding AskAgent.app to Accessibility):
  was failing because the bundle had empty entitlements (`<dict/>`) embedded in the
  signature due to ad-hoc signing. Switched to Apple Development signing
  (`project.yml`: `CODE_SIGN_IDENTITY: "Apple Development"`, `DEVELOPMENT_TEAM: <team ID>`)
  in commit `850922a`. The bundle now embeds `audio-input`, `network.client`, and
  `get-task-allow` entitlements, so LaunchServices can register it as a code-signed
  bundle. The `+` button should now register the bundle instead of opening it.

- **End-user shipping still requires Developer ID Application cert.** The notarized
  `.dmg` distribution path in the plan implicitly assumes Developer ID. Apple
  Development certs work for local development and verification on the developer's Mac
  but cannot ship to other users. We should:
  1. Add the `.dmg` packaging pipeline (slice 7 or 8) so it is ready to go.
  2. Document in `README.md` that end-user distribution requires Developer ID.
  3. Defer the actual `.dmg` build until Developer ID is acquired.

- **Bundle path instability.** Every rebuild of the Debug build changes the DerivedData
  hash, which changes the bundle's path. While the hotkey works regardless of path, any
  TCC grant the user manually gave (e.g. Microphone) gets keyed to the bundle path and
  breaks when the path changes. The fix: install the `.app` to a stable location
  (`/Applications/AskAgent.app`) **before** the user grants TCC permissions. A
  `postBuildScripts` step in `project.yml` can automate this for the developer, but it
  was removed during the slice-5 cleanup. We will add it back when slice 7 ships.

### Hermes Interactive UI Rendering (added during slice 5 cleanup)

- The user's interactive Hermes session occasionally shows literal `\n` characters in
  the model's output where line breaks should appear. Verified to be a Hermes TUI
  rendering bug, not our plugin:
  - `hermes -z "..."` (non-interactive mode) renders output cleanly with no escape literals
  - Only the interactive chat UI shows the bug
  - Our plugin code does not control Hermes's output rendering
  - The Hermes model also occasionally enters a loop of failed `exec` and `read_file`
    tool calls during plugin introspection. The CLI command `hermes plugins list`
    works reliably and is the canonical way to enumerate plugins.
- **Diagnostic command** when in doubt: `python3 -m py_compile ~/.hermes/plugins/askagent/__init__.py`
  confirms syntax; `hermes plugins list | grep askagent` confirms registration.

### Hermes Interactive TUI Tag Leak (clarified)

The user's interactive Hermes session showed literal `<tool_call>`, `</tool_call>`,
`<system-reminder>`, and `\n` characters leaking through to the visible output.

**Root cause**: Hermes's streaming code in `cli.py` strips reasoning tags
(`<think>`, `<reasoning>`, etc.) during streaming, but does NOT strip `<tool_call>`
tool-call tags. The tag-stripping regex in `_strip_reasoning_tags` (cli.py:194) only
runs on the final response, by which time the user has already seen the raw tags.

The bug surfaces when:
1. Hermes's tool-calling infrastructure returns empty/error results mid-session
2. The model emits raw `<tool_call>` tags while trying to recover
3. The interactive Ink-style TUI renders the malformed output literally

**Verified not caused by our plugin**:
- Our plugin emits clean JSON over a UDS — no `print()`, no markup
- Our app uses `os.Logger` only, no stdout/stderr writes
- Disabling our plugin does not fix the rendering bug
- `hermes -z "..."` (non-interactive) renders cleanly every time

**Workaround for AskAgent verification**: use non-interactive mode for all Hermes
end-to-end tests. The interactive TUI bug is upstream and not a slice-5 deliverable
issue.

**Fix path for the user**: `hermes update` to grab upstream fixes, or manually update
to `v2026.3.23` or newer (we're on v0.17.0).
