# Notch UX Round 2 + OpenUsage Integration — Plan

The owner's feedback round after the video-parity work (2026-07-27). Seven deliverables
(six planned, API Keys added as task 7) — **all seven done**,
worked strictly one at a time; each lands as its own commit, pushed to
github.com/koc-Z3/AskAgent after validation.

**Legend:** ⬜ not done · 🔄 in progress · ✅ done

## Ground rules

- One task per commit; build (`xcodebuild`) + the headless `AskAgentHooksTest`
  suite must pass before a task is called done.
- UI changes are verified by reasoning through every state transition touched
  (the notch popup cannot be driven by an automated clicker without assistive
  access) plus a manual smoke run of the app when the change is risky.
- Vendored code keeps its license notice; OpenUsage is MIT — attribution goes in
  `THIRD_PARTY_LICENSES.md`.

## Task 1 — ✅ Escape hatch for the pending-approval popup

**Bug.** When an agent asks for permission, `AgentSessionStore` posts
`agentAttentionBegan` → `NotchViewModel.beginAttention()` opens the notch and
sets `attentionHold`. `NotchView.handleHover(false)` refuses to close while
`attentionHold` is set, and the panel has no dismiss control — the only way out
is choosing Deny / Allow Once / Bypass.

**Fix (three parts).**
1. Hover-out closes the notch even while a decision is pending: drop the
   `attentionHold` guard from `handleHover`. The pending request is *not*
   answered — the session stays in `awaitingApproval`, and the collapsed bar
   shows the attention status so the user can come back.
2. Explicit dismiss: an `xmark` button in the attention panel's chip row (and
   Esc via `.keyboardShortcut(.cancelAction)`) collapses the notch without
   deciding.
3. Re-open on *new* requests: `notifyAttentionTransitions` currently fires only
   on 0→n. Change it to fire `agentAttentionBegan` whenever the pending count
   *increases*, so a second agent's request re-opens a popup the user dismissed,
   while the dismissed first request doesn't re-trigger.

`beginAttention`/`endAttention`/auto-close timers stay as they are —
auto-open still works, and the hold still prevents the *timer* from closing the
popup under the user's mouse; only user-driven collapse paths are unblocked.

**Validate.** Build; walk the state machine (auto-open → hover in/out → closed
with pending → reopen shows panel again; new request while collapsed → auto
re-open; decision while collapsed → attentionEnded no-ops because auto-close
requires `attentionAutoOpened && open`).

## Task 2 — ✅ Make the bottom strip legible ("what is that row?")

**Problem.** The horizontally scrolling `AgentSessionCardsView` under the
terminal has no title, hides most cards off-screen, and its purpose (external
agent sessions observed via hooks) is invisible.

**Redesign** (same file, keeps the dark-glass aesthetic):
- Section header: `AGENTS · n` caps label + a "click a row to jump to its
  terminal" hint, so the strip explains itself.
- Vertical rows instead of horizontal cards: full-width, ≤3 visible then
  vertical scroll (fixed max height). Each row: agent-colored accent bar +
  source chip, project name, phase icon, live activity line (tool feed /
  summary), elapsed, and a `terminal` jump glyph shown on hover.
- Pending rows keep inline actions (Deny / Allow / Bypass, first question's
  options) for the "Show all sessions" path; the attention panel remains the
  primary surface.

**Validate.** Build + visual pass over each phase variant (working /
awaitingApproval / awaitingAnswer / done).

## Task 3 — ✅ One mascot, left; status, right

**Problem.** The collapsed bar renders up to 4 mascots + status text crammed in
the trailing zone.

**Change.** `CollapsedStatus` reduces to `(mascotColor, icon, iconColor)`:
- Exactly one `PixelMascotView` in the *leading* zone (left of the camera
  housing). Color = highest-priority state across all sessions
  (approval red > question yellow > permission red > working accent >
  done green).
- The status indicator moves to the *trailing* zone (right of the housing).
- Zones stay equal-width so the black bar remains centered on the physical
  notch.

**Validate.** Build; check each priority case maps to one mascot + one status.

## Task 4 — ✅ Slimmer collapsed bar, icon statuses

**Problem.** Each side zone is 108 pt (216 pt added width) and the status is a
word ("Working…"), covering menu-bar icons.

**Change.**
- Side zones shrink to 30 pt each (60 pt added width total, ~72% less).
- Status words → SF Symbols at ~12 pt:
  - working: `ellipsis` with iterative variable-color symbol effect (subtle
    animated dots)
  - waiting for input: `hourglass`, yellow
  - needs approval / permission: `exclamationmark.triangle.fill`, red
  - question: `questionmark.circle.fill`, yellow
  - done (nothing else active): `checkmark.circle.fill`, green
- No active sessions → zones collapse to 0 (plain notch, exactly as before).

**Validate.** Build; confirm closed-bar width math (`closedNotchSize.width +
2×30`) stays well clear of typical menu-bar extras; hover/click targets
unchanged.

## Task 5 — ✅ Kill the collapsed-notch flicker

**Diagnosis.** Two compounding causes:
1. `triggerAttentionPulse` sets the whole closed bar's opacity to 0 and swaps
   in `closedNotchPulseShape` for ~1 s — the "notch disappears and reappears
   within a second" the user sees.
2. The idle heuristic (`TerminalManager.checkIdleSessions`) flags
   `waitingForInput` after only 1.5 s of no PTY output — which happens
   mid-generation whenever the agent thinks — and `terminalNeedsAttention`
   includes `waitingForInput`, so the pulse fires *during* generation. Output
   resumes, `recordOutput` demotes back to working, and the cycle repeats.

**Fix.**
- The pulse never hides the bar: replace the opacity swap + stand-in shape with
  an additive glow (soft shadow ring + mascot pop in the side zone) overlaid on
  the always-visible bar.
- The full pulse only fires for strong signals (hook-based approval/answer,
  text-matched permission prompt) — plain `waitingForInput` just changes the
  status icon quietly.
- `waitingForInput` needs 5 s of idle before it's reported (permission matches
  keep the fast 1.5 s path), so generation pauses stop flapping the status.

**Validate.** Build; trace the state timeline for a generation with 2–4 s
pauses (no pulse, no width change, icon stays `ellipsis`).

## Task 6 — ✅ OpenUsage v0.6.28 usage limits beside the gear

Vendored from robinebers/openusage @ v0.6.28 (MIT), `plugins/claude/plugin.js`
+ `docs/providers/claude.md`, reimplemented in Swift as `ClaudeOAuthUsage.swift`:

- **Credentials** (keychain first, file fallback — same order as OpenUsage):
  - Keychain generic password, service `Claude Code-credentials`
    (+ `-<sha256(CLAUDE_CONFIG_DIR NFC)[0..8]>` candidate first when
    `CLAUDE_CONFIG_DIR` is set), current-user account then any-account.
  - Fallback `~/.claude/.credentials.json`.
  - Payload `{"claudeAiOauth": {accessToken, refreshToken, expiresAt(ms),
    scopes, subscriptionType, rateLimitTier}}`; hex-encoded JSON tolerated.
- **Fetch** `GET https://api.anthropic.com/api/oauth/usage` with
  `Authorization: Bearer`, `anthropic-beta: oauth-2025-04-20`. Parse
  `five_hour` / `seven_day` `{utilization, resets_at}` into the existing
  `ClaudeUsageSnapshot`.
- **Discipline ported as-is:** ≥5 min between API hits, 429 → Retry-After
  backoff with cached data, refresh 5 min before `expiresAt` + retry-once on
  401/403 via `POST https://platform.claude.com/v1/oauth/token`
  (client_id `9d1c250a-…`), refreshed tokens persisted back to the same source
  (minified JSON — Claude Code chokes on `security`-hex-wrapped multiline).
- **UI:** the header strip moves next to the gear button: two mini meters
  `5h` and `7d` (capsule progress + % + reset countdown), red ≥90 %,
  yellow ≥70 %. Sources: OAuth endpoint when logged in, statusline cache as
  fallback (existing `ClaudeUsageLoader` keeps working for API-key users).
- Attribution added to `THIRD_PARTY_LICENSES.md`.

**Validate.** Headless tests for credential JSON parsing (incl. hex + service
candidates), usage response parsing, refresh-decision logic, Retry-After
parsing; live fetch smoke-tested against the real endpoint on this machine.

## Task 7 — ✅ "API Keys" settings category (Keychain-backed)

- New `KeychainStore.swift`: generic-password CRUD under service
  `com.askagent.app`, one item per key name; values never touch UserDefaults,
  files, or logs.
- New settings category **API Keys** (`key.fill` icon) with masked
  `SecureField`s + show/save/clear per key:
  - Anthropic API key
  - OpenAI API key
  - Claude OAuth token (advanced override — used by the usage fetcher when no
    Claude Code login exists, mirroring OpenUsage's `CLAUDE_CODE_OAUTH_TOKEN`)
- A footnote states exactly where keys live (macOS Keychain) and what reads
  them.

**Validate.** Headless round-trip test for `KeychainStore` (add/read/update/
delete) in the hooks-test target; build + manual settings pass.

## Status log

- **2026-11-17** — Progress review, no code change. All seven tasks stand.
  Hooks test target rebuilt at `5936008`: 106/106 checks pass. One later
  change touched this area without a plan of its own: `5936008`
  (2026-10-18) added the Hover Guard Area settings group and reorganised
  the settings categories (General folded into Notch Speed).
- **2026-07-27** — Plan written. Nothing implemented yet; tasks land one at a
  time, each with its own validated commit.
- **2026-07-27 (task 1)** — Escape hatch delivered: hover-out close unblocked,
  ✕/Esc dismiss on the panel, attention re-fires on every pending-count
  increase. App + hooks-test targets build, 70/70 tests pass. (Build note:
  local signing cert is expired, so validation builds run with
  `CODE_SIGNING_ALLOWED=NO`.)
- **2026-07-27 (task 2)** — Agent strip redesigned: AGENTS·n header with a
  jump hint, vertical full-width rows (accent bar, chip, phase, activity,
  elapsed, hover terminal glyph), >3 rows scroll at a 172 pt cap. Inline
  Deny/Allow/Bypass + question options preserved. Build green.
- **2026-07-27 (task 3)** — Single mascot in the leading zone (priority:
  approval red > question yellow > agent-accent working > embedded cyan >
  waiting yellow > done green), status in the trailing zone. Multi-mascot
  CollapsedStatusStrip deleted. Build green.
- **2026-07-27 (task 4)** — Side zones 108→30 pt (added width 216→60 pt);
  status words replaced by SF Symbols (animated ellipsis / hourglass /
  exclamation triangle / question circle / checkmark) with tooltips +
  accessibility labels. Build green.
- **2026-07-27 (task 5)** — Flicker fixed: pulse is now an additive glow +
  mascot pop on the always-visible bar (opacity-swap stand-in shape
  deleted); pulse fires only on strong signals (hook approval/question,
  text-matched permission); generic waitingForInput requires 5 s of idle
  before it's reported. Build green.
- **2026-07-27 (task 6)** — OpenUsage v0.6.28 Claude provider ported to
  ClaudeOAuthUsage.swift (creds keychain→file, 5-min throttle, 429 backoff,
  refresh+persist); 5h/7d meters render beside the gear with severity colors
  and click-to-refresh. 29 new checks (99 total, 0 fail); endpoint
  contract live-verified (401 on bad bearer). This machine has no OAuth
  login (ANTHROPIC_AUTH_TOKEN env session) and carried a dangling
  ping-island statusLine — installIfUnclaimed now repairs dead foreign
  entries so the statusline-cache fallback can start feeding the meters.
- **2026-07-27 (task 7)** — API Keys settings category shipped:
  KeychainStore (SecItem CRUD under service com.askagent.app), masked rows
  for Anthropic / OpenAI keys + Claude OAuth token (stored values never
  echoed back), and the override token now feeds the usage meters ahead of
  Claude Code credentials. 106/106 checks pass incl. a real keychain
  round-trip with cleanup.
