# Notch Video Parity Plan — permission popup, status + mascot, scrollback fix

**Goal (the owner, 2026-07-26):** match the reference video (Vibe Island demo,
`BLcZFp9U8zG9Nio_.mp4`): when an agent needs permission, the notch pops open by
itself with a proper approval window (Deny / Allow Once / Bypass, options driven
by the request); questions get numbered option rows; the collapsed notch shows
status ("Working…"/free) with pixel mascots. Plus one bug: the notch terminal
can only scroll back a limited distance.

**Method:** one task at a time, build + verify after each, statuses updated
after every step. Each task lands as its own commit and is pushed.

**Legend:** ⬜ not done · 🔄 in progress · ✅ done

## Video observations (frames extracted at 1 fps)

- **Collapsed (frame 2):** wide black bar, pixel-art mascot sprites (one per
  session, agent-colored) + monospaced "Working…" to the side of the physical
  notch area.
- **Approval popup (frame 5):** expanded notch, top row = usage strip + agent
  chips (`Claude` `Fable 5` `Cursor`); session header = mascot + `?`,
  "desktop-app · Polish the multi-agent session…", "You: <prompt>"; body =
  "⚠ Edit" + `src/components/App.tsx +2 −2` with a colored, line-numbered
  diff (− red / + green); buttons = Deny (dark) / **Allow Once** (white,
  default) / Bypass (red); "Show all 3 sessions" footer.
- **Question popup (frame 9):** "🗨 Claude's Question" header,
  "[Theme] Which theme…?" then numbered rows `1 Dark — Matches the terminal
  aesthetic`, `2 Light — …`, `3 System — …` with ⌥1/⌥2/⌥3 badges at the right.
- **Done (frame 13):** green mascot, "Done" tag at top-right, task title +
  summary bullets, chips `Codex` `GPT-5.6` `Ghostty`.

## Tasks

| # | Task | Status |
|---|---|---|
| A | **Scrollback bug**: notch terminal stops after a limited scroll distance — the `cba7b38` reconstruction lost the old `changeScrollback(10_000)` (SwiftTerm default keeps only ~500 lines). Restore a deep scrollback at terminal creation; verify empirically. | ✅ |
| B | **Auto-expand popup mechanics**: when a session enters awaiting-approval/answer and the notch is closed → open it automatically; hold it open against hover-close while a request is pending; auto-close (small delay) only if AskAgent opened it and nothing is pending. | ✅ |
| C | **Approval window, video parity**: full-width attention panel shown above the terminal when a session awaits approval — session header (mascot glyph, project = cwd last component, task = last `UserPromptSubmit` prompt, chips: agent/model/terminal), body per tool: Edit → real diff (file, +N −N counts, colored numbered lines from `old_string`/`new_string`), Bash → command block, fallback → key fields; buttons Deny (⌘N) / Allow Once (⌘Y, prominent) / Bypass (red, allow + auto-allow for the session). Store captures prompt/model/terminal names. | ✅ |
| D | **Question window, video parity**: "Claude's Question" header, `[header]`-tagged question text, numbered option rows with label + description + ⌥1…⌥9 badges (options parsed with descriptions). | ✅ |
| E | **Collapsed status + mascots**: when closed and sessions exist (or the embedded terminal agent is busy), widen the closed bar and render per-session pixel mascots (agent-colored, drawn as sprite grids; green=done, orange=waiting) + status text: "Working…", "Waiting…", "Needs OK", or "Free". Replaces the slim underline from hooks slice E. | ✅ |
| F | **Done-card summary (stretch)**: parse the tail of `transcript_path` from the Stop payload for the last assistant message → summary bullets like the video. Only if A–E land clean. | ✅ |

## Status log

- **2026-11-17** — Progress review, no code change. Plan complete (A–F). Two tasks were reworked the next day in [NOTCH_UX_ROUND2_PLAN.md](NOTCH_UX_ROUND2_PLAN.md): task B's hold-open no longer traps the notch (hover-out and ✕/Esc dismiss without deciding), and task E's per-session mascots + status words became one mascot + one status icon in 30 pt side zones.
- **2026-07-27** — Task F done — plan complete. TranscriptTail reads the last 128 KB of the Stop/SessionEnd transcript_path and extracts the final assistant text (skipping tool_use blocks); the store loads it off-main and done cards show it instead of the tool-call count. 70/70 headless tests; live smoke with a real claude -p session (SessionEnd envelope flowed, app healthy). All six tasks A–F delivered, each landed as its own pushed commit.

- **2026-07-26** — Task E done. PixelMascotView draws the classic-invader sprite on a Canvas grid (agent-colored, green when done, gentle bob); the collapsed bar widens symmetrically and shows mascots + "Working…"/"Waiting…"/"Needs OK"/"Free" in the trailing zone (right of the camera housing), fed by both hook sessions and embedded terminal tabs; the slice-E underline is gone and the pulse + open-header mascots now use the pixel sprite (AgentAttentionMascot deleted). Build green, 67/67 tests, app healthy rendering the working-state strip. Visuals are eyeball-verified by the owner (the notch window is excluded from screen capture by design).

- **2026-07-26** — Task D done. AgentQuestion now carries header + per-option descriptions; panel question body = source-titled header row ("Claude's Question"), [header]-tagged text, numbered rows with bold label + dim description + ⌥n badge, and multi-question stepping (selections accumulate, reply sent with the last answer; panel state resets per envelope id). 67/67 tests; live popup verified with the video's exact Theme question payload.

- **2026-07-26** — Task C done. AttentionPanelView takes over the notch while a session waits: chips (agent/model/terminal), header (glyph + project · prompt + You: line), Edit diff (video-style old-then-new rows, per-side numbering, +N −N badge, 4-line cap), command/url fallbacks, Deny ⌘N / Allow Once ⌘Y / Bypass buttons, Show all sessions/Show terminal footer. Reducer captures lastPrompt (UserPromptSubmit.prompt) and model when present; terminalDisplayName maps bundle ids. 6 new reducer/diff tests green (66 total). Live: popup auto-opened with the panel build, app healthy with panel up, held bridge released clean on quit. Caveat noted: bridge exit-0-with-no-output is ambiguous (connect-fail vs held-then-EOF) — always corroborate with plugin.log; one launch-race false alarm diagnosed this way. Mascot glyph is an SF Symbol until task E's pixel mascots.

- **2026-07-26** — Task B done. Store posts began/ended on pending-count transitions (bypass auto-allow ordered before the check so it never flashes); NotchViewModel.beginAttention/endAttention own auto-open, hover-close hold, and mouse-aware delayed auto-close. Verified headless via a new file trace (~/.askagent/app.log): full cycle auto-opened→auto-closed on resolution, and hold path stays open ≥6 s with a pending request, releasing cleanly on quit. Found+fixed along the way: plugin.log concurrent-append race (lines were being overwritten — serialized now); AppLogger interpolations were os_log-private and info-level (invisible to log show) — now public with notice/trace levels. Hover-close suppression is code-verified (hover not automatable headless). Note: the notch window has sharingType=.none (excluded from screenshots) — screencapture-based verification is impossible by design.

- **2026-07-26** — Task A done. `changeScrollback` exists in the pinned SwiftTerm revision (8e7a1e1, resolved as 1.13.0 — the stale DerivedData copy predates it). Fix: `getTerminal().changeScrollback(10_000)` at terminal creation. PTYTest part 3 proves it: default retains exactly 500 lines, fixed retains 1473/1500.
- **2026-07-26** — Plan created from video frames. Pushed prior work first
  (origin/main already at `e3b5843`). No tasks started.
