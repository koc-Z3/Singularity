# Hooks — Detailed Usage Plan

How AskAgent uses agent hooks: what is installed where, what flows over the wire,
how events become notch UI, and how responses flow back. Companion to
[MULTI_AGENT_HOOKS_PLAN.md](MULTI_AGENT_HOOKS_PLAN.md) (the phased overview); this
document is the mechanics + the live done/not-done ledger.

**Legend:** ⬜ not done · 🔄 in progress · ✅ done

**Status (2026-11-17):** everything in this document is built (sub-slices A–E, shipped
2026-07-26). Sections 2.1–2.6 were written as a forward plan; they have been corrected
below where the build ended up different. The open follow-ups and two live-fire
checks are listed under "Still open" in §3.

## 1. What "hooks" mean here

Every supported agent has a callback mechanism that runs an external program (or
loads a plugin) on lifecycle events — session start, prompt submitted, tool about to
run, permission needed, agent stopped. AskAgent uses those callbacks to pipe events
into the notch, and (where the agent's protocol allows) to send decisions back —
approve/deny a tool call, answer a question — without the user touching the terminal.

```
agent process ──hook/plugin──▶ askagent-bridge ──UDS envelope──▶ HookSocketServer
                                     ▲                                  │
                                     │ stdout JSON decision             ▼
                                     └––––––––– response ––––– SessionStore ▶ notch UI
```

## 2. Pipeline stages, in detail

### 2.1 Hook installation (zero-config, on app launch)

The installers (`ClaudeHookInstaller.swift`, `PluginHookInstallers.swift`,
`HermesPluginInstaller.swift` — written for AskAgent on ping-island's pattern rather
than vendored whole) write AskAgent-managed entries into each agent's own config,
preserving any non-AskAgent hooks already present. Codex, OpenCode and OpenClaw are
installed only when that agent's config directory exists. Per agent:

| Agent | File(s) written | Format | Status |
|---|---|---|---|
| Hermes | `~/.hermes/plugins/askagent/` + enable entry via `HermesConfigEditor` | Python plugin directory | ✅ plugin 1.1.0, sends bridge envelopes (monitor-only) |
| Claude Code | `~/.claude/settings.json` → `hooks` section | JSON hooks, matcher `*` templates, `timeout: 86400` on `PermissionRequest` | ✅ live-verified |
| Codex | `~/.codex/hooks.json` | JSON hooks, Claude-style event names | ✅ installer tested; 🔄 no live session yet |
| OpenCode | `~/.config/opencode/plugins/askagent.js` + activation entry in `~/.config/opencode/opencode.json` | JS plugin | ✅ live-verified, monitor-only |
| OpenClaw | `~/.openclaw/hooks/askagent-openclaw/` + activation entry `askagent-openclaw` in `~/.openclaw/openclaw.json` | hook directory | ✅ file-level tested; 🔄 no live session yet |

Claude-style JSON hook entry we write (one per event):

```json
"PreToolUse": [
  { "matcher": "*",
    "hooks": [ { "type": "command",
                 "command": "~/.askagent/bin/askagent-bridge --source claude --event PreToolUse" } ] }
]
```

### 2.2 Events we subscribe to, per agent

| Agent | Approvals | Notifications | Lifecycle | Activity |
|---|---|---|---|---|
| Claude Code | `PreToolUse`, `PermissionRequest` | `Notification`, `UserPromptSubmit` | `SessionStart`, `SessionEnd`, `Stop`, `SubagentStop` | `PostToolUse`, `PreCompact` |
| Codex | `PreToolUse`, `PermissionRequest` | `UserPromptSubmit` | `SessionStart`, `Stop` | `PostToolUse` |
| OpenCode | permission API via plugin | prompt events via plugin | session events via plugin | tool events via plugin |
| Hermes | **none** (Hermes's plugin API has no blocking decision channel, so the plugin stays fire-and-forget) | prompt/reply events | session start/stop | tool events |
| OpenClaw | **none** (protocol has no permission hook) | `message:received`, `message:sent` | `command:new`, `command:reset`, `command:stop` | `session:compact:before/after`, `session:patch` |

Consequence: OpenClaw sessions are monitor-only cards (no Approve/Ask buttons, no
terminal to jump to — it runs as a gateway daemon).

### 2.3 The bridge (`askagent-bridge`)

One small executable, embedded in `AskAgent.app` and copied to `~/.askagent/bin/` on
launch (stable path — hook configs survive the .app moving). Vendored from
ping-island's `IslandBridge` + `BridgeCodec`. Responsibilities:

1. Read the hook payload JSON from stdin (or argv for OpenClaw-style hooks).
2. Wrap it in an envelope and write it to the UDS at `~/.askagent/agent.sock`.
3. Fire-and-forget events: exit 0 immediately.
4. Response events (`PermissionRequest`, `PreToolUse` when gating, questions): keep
   the socket open and **block** until the app replies (the hook's own `timeout:
   86400` bounds this; if the app is not running, detect connect failure and exit 0
   fast so agents never hang because AskAgent is closed).
5. Translate the app's reply into the agent's expected stdout JSON, e.g. for Claude
   Code: `{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}` (ping-island's field-tested shape; the earlier `permissionDecision` sketch was wrong).

Envelope (as finalized in Slice A — `AA/BridgeProtocol.swift`):

```json
{ "v": 1, "id": "<uuid>", "source": "claude", "clientKind": "claude",
  "event": "PermissionRequest", "expectsResponse": true,
  "cwd": "/path/to/project", "payload": { /* original hook JSON, verbatim */ } }
```

App → bridge reply: `{ "id": "<uuid>", "decision": "allow" | "deny" | "answer", "payload": { } }`

### 2.4 Socket server upgrade

✅ Done in Slice A. The slice-5 `HookSocketServer` was read-log-publish only; it now
parses envelopes, keeps the client fd open when `expectsResponse`, routes replies back
by envelope `id`, and times out after 24 h. Non-envelope legacy payloads (pre-1.1.0
Hermes plugin) are still accepted.

### 2.5 Session model → notch UI

Envelopes update `AgentSessionStore` (not `SessionStore`, which is the terminal-tab
store), keyed `source:sessionId`. Each session's phase drives its card:

| Phase | Set by | Card |
|---|---|---|
| working | `SessionStart`, `UserPromptSubmit`, `PreToolUse`/`PostToolUse` | live tool feed, elapsed time, agent badge |
| awaiting-approval | `PermissionRequest` (or gating `PreToolUse`) | diff/tool preview + Deny / Allow Once / Bypass |
| awaiting-answer | question payloads (AskUserQuestion-style) | numbered options, ⌥1/⌥2/⌥3 |
| done | `Stop` / `SessionEnd` / `command:stop` | summary + "click to jump" |

As built: the collapsed notch shows one pixel mascot and one status icon when any
session is active ([NOTCH_UX_ROUND2_PLAN.md](NOTCH_UX_ROUND2_PLAN.md) tasks 3–4). In
the expanded notch the terminal tabs sit on top and the `AGENTS · n` rows below; a
pending approval or question takes over the notch with the attention panel
([NOTCH_VIDEO_PARITY_PLAN.md](NOTCH_VIDEO_PARITY_PLAN.md) tasks C–D).

### 2.6 Response path (Approve / Ask)

Card and panel buttons call `AgentSessionStore.respond` → serialize reply → socket
write to the still-connected bridge fd → bridge prints the agent-native JSON → agent
proceeds. ping-island's `ToolApprovalHandler` and `RecentInterventionResponseStore`
were not vendored: ⬜ there is no cache of recent responses, so a hook re-sent after an
app restart prompts again.

## 3. Done / not-done ledger

### Done (✅)
- ✅ UDS server at `~/.askagent/agent.sock`, event log at `~/.askagent/plugin.log` (MVP slice 5 — fire-and-forget only)
- ✅ Hermes plugin generator + installer + config enable (`HermesPluginInstaller`, `HermesConfigEditor`) — events flow from Hermes today
- ✅ Reference architecture verified in ping-island (Apache-2.0, local clone): profiles for all five agents, bridge, response routing, session store, approval/question UI, usage strip, jump-to-terminal (verified 2026-07-26)
- ✅ Phased overview written: [MULTI_AGENT_HOOKS_PLAN.md](MULTI_AGENT_HOOKS_PLAN.md) (sub-slices A–E)
- ✅ This detailed spec
- ✅ Unrelated-but-blocking UI bugs fixed while starting this phase: hover-expand hardening ([NOTCH_HOVER_FIX_PLAN.md](NOTCH_HOVER_FIX_PLAN.md)), terminal double-typing ([TERMINAL_TYPING_FIX_PLAN.md](TERMINAL_TYPING_FIX_PLAN.md))

### Sub-slices A–E — all done (this list was the original "not done" list)
- ✅ **A** `askagent-bridge` executable + envelope protocol (`BridgeProtocol.swift`, shared source in both targets) + embed (postBuild copy into app Resources) + `BridgeInstaller` copy-to-`~/.askagent/bin` on launch
- ✅ **A** `HookSocketServer` bidirectional upgrade (envelope parse, held connections keyed by envelope id, `respond(to:decision:payload:)`, 24 h timeout, close-all on stop, legacy Hermes path preserved)
- ✅ **B** `AgentSession`/`AgentSessionReducer` phase machine (Foundation-only, headless-tested) + `AgentSessionStore` observable shell; sessions keyed `source:sessionId`
- ✅ **B** Claude Code hook installation — `ClaudeHookInstaller` writes marker-identified managed entries for all 10 events (matcher only on tool events, 86 400 s timeout on PermissionRequest), preserves foreign hooks/settings, refuses unparseable files, byte-stable idempotent; `uninstall()` included
- ✅ **B** Monitor UI: `AgentSessionCardsView` — per-session card (agent badge, cwd, phase, last tool feed line, elapsed) below the embedded terminal
- ✅ **C** Approval cards — compact tool preview (command / file / −old +new snippets), Deny (⌘N) / Allow Once (⌘Y) / Bypass buttons; Bypass = allow + app-side auto-allow for that session's future approvals (questions still surface)
- ✅ **C** Question cards — AskUserQuestion detected in PermissionRequest, options rendered with ⌥1…⌥9 shortcuts; answer reply = original tool_input + `answers` keyed by question text (ping-island's verified Claude contract), emitted as `decision.updatedInput`
- ✅ **D** Codex hooks — `CodexHookInstaller` (shared `JSONHookInstaller` core, 6 Claude-style events, installs only when `~/.codex` exists). Live-fire unverified: local codex points at a down model server (127.0.0.1:57321). Rollout/transcript watcher (pre-existing/app-server sessions) deferred — separate feature, not part of the hook pipeline
- ✅ **D** OpenCode JS plugin + activation — monitor-grade Bun plugin (session/message/tool/permission events → bridge), coexists with foreign plugins in `opencode.json`. LIVE-verified: real `opencode run` streamed UserPromptSubmit envelopes through the pipeline. Remote-reply (approve from notch via OpenCode's internal HTTP API) is a noted follow-up
- ✅ **D** OpenClaw hook directory + activation — HOOK.md + handler.ts mapping `type:action` events onto the phase machine (message loop = UserPromptSubmit→Stop, revives per message). File-level verified only: no openclaw binary on this machine
- ✅ **D** Hermes plugin 1.1.0 — `_spawn_bridge` wraps payloads in the v1 envelope (source=hermes, expectsResponse=false: Hermes's plugin API has no blocking decision channel), so Hermes sessions now get real cards instead of log-only. Wire format live-verified against the server; legacy path retained for pre-upgrade plugins
- ✅ **E** Jump-to-terminal — bridge detects the hosting terminal app (__CFBundleIdentifier / TERM_PROGRAM map) into the envelope; card click activates it. App-level focus, deliberately not exact-tab (that needs per-terminal AX/AppleScript machinery — ping-island's full TerminalSessionFocuser stays unvendored per the reduce-code rule)
- ✅ **E** Usage strip — `ClaudeUsageLoader` + header strip "5h 9% 4h11m | 7d 9% 6d12h"; fed by an AskAgent statusLine script that caches `.rate_limits`, installed ONLY when no foreign statusLine exists; otherwise reads ping-island's cache (same schema). The owner's ping-island statusline verified untouched
- ✅ **E** Collapsed-notch status — slim cyan underline at the closed bar's bottom edge (visible below the physical notch) while any external agent works; awaiting-approval/answer feed the existing attention pulse (red/yellow mascot). Full pixel-mascot sprites deliberately not vendored. **Superseded 2026-07-26/27:** the underline was replaced by an AskAgent-drawn pixel mascot plus a status icon ([NOTCH_VIDEO_PARITY_PLAN.md](NOTCH_VIDEO_PARITY_PLAN.md) task E, [NOTCH_UX_ROUND2_PLAN.md](NOTCH_UX_ROUND2_PLAN.md) tasks 3–5)
- ✅ Uninstall path: per-agent `uninstall()` on all four installers (Claude/Codex JSON strip, OpenCode plugin+activation removal, OpenClaw dir+entry removal), all headless-tested

Later additions on top of this pipeline, tracked in their own plans: auto-opening
approval and question panel, done summaries from the transcript tail
([NOTCH_VIDEO_PARITY_PLAN.md](NOTCH_VIDEO_PARITY_PLAN.md)); dismissable popup, `AGENTS`
rows, OAuth usage meters ([NOTCH_UX_ROUND2_PLAN.md](NOTCH_UX_ROUND2_PLAN.md)).

### Still open (as of 2026-11-17)
- ⬜ Codex rollout/transcript watcher, so Codex sessions that started before AskAgent show up
- ⬜ OpenCode remote reply — approve or deny from the notch through OpenCode's HTTP API (today OpenCode is monitor-only)
- 🔄 Exact-tab jump — ✅ notch tabs (`ASKAGENT_TAB_ID`, `88aed1a`); 🔄 Terminal.app and iTerm2 via the agent's tty and AppleScript (PLAN.md §6a, built 2026-11-21, live click untested); ⬜ other terminal apps, which still only activate the app
- ⬜ Recent-response cache, so a hook re-sent after an app restart does not prompt twice
- ⬜ Dead-plugin watchdog ("no events for N seconds")
- 🔄 Codex live-fire test — blocked at the time by a local model server that was down
- 🔄 OpenClaw live-fire test — needs a machine with the `openclaw` binary. Note: until `239bf8e` the handler called `Bun.spawn` under Node and sent nothing; now runtime-neutral and checked under Node and Bun with a fake bridge
- `debugAutoApproveHooks` (the Slice A test flag in `AppDelegate`) is still in the app; it only acts when that default is set by hand

## 4. Status log

- **2026-11-21** — Bug pass over the hook pipeline (PR #1): OpenClaw handler fixed for Node (`239bf8e`); Hermes plugin 1.2.0 sends jump hints (`2ec8e82`); pending approvals survive pruning until the 24 h bridge timeout (`d617f17`); a newer PermissionRequest releases the one it replaces (`c57524b`); multi-select questions (`c127d14`); socket private to the user and read-timeout on clients (`08010d5`, `423e4a5`); atomic bridge updates (`b06e508`); plugin.log metadata-only (`96dcf70`); hook commands quoted for spaced home paths (`291e19f`). Hooks tests 178/178.
- **2026-11-17** — Progress review, no code change. Stale forward-looking text in §2 corrected to match the build (installer names, per-agent status table, `AgentSessionStore`, collapsed-bar mascot, response path). Open items gathered under "Still open" in §3. Hooks test target rebuilt at `5936008`: 106/106 checks pass.
- **2026-07-26** — Document created. Architecture verified against ping-island; nothing from sub-slices A–E implemented yet. Current shipped hook surface = Hermes fire-and-forget only.
- **2026-07-26 (slice E — DELIVERY COMPLETE)** — Jump, usage strip, collapsed status landed. 60/60 hooks tests + 11/11 bridge tests. Live: terminalBundleId flows from hook env through the real bridge; app refreshed the installed bridge on launch; foreign (ping-island) statusLine untouched in the real settings.json. All sub-slices A–E of MULTI_AGENT_HOOKS_PLAN.md are now shipped; remaining known follow-ups are recorded inline above (Codex rollout watcher, OpenCode remote-reply, exact-tab jump).
- **2026-07-26 (slice D)** — All four remaining agents integrated. 51/51 headless tests. Real-machine install verified for all four (incl. preservation of pre-existing ping-island entries in codex/opencode configs — the coexistence design working in production). Live event flow proven for OpenCode; Hermes proven at wire level; codex/openclaw blocked by environment (down model server / no binary) and noted per-item.
- **2026-07-26 (slice C)** — Approve/Ask cards + response path delivered. Reducer: AskUserQuestion → awaiting-answer with parsed questions (dict- and string-form options), approvals carry tool_input for preview, stale pending state clears when the prompt is resolved terminal-side. Store: allow/deny/bypass/answer APIs over the held-envelope respond path. 36/36 logic tests + 11/11 bridge protocol tests (incl. answer→updatedInput) green; live loop re-verified through the rebuilt app. Not automatable here: literal button clicks (needs assistive access) — the buttons call the exact store.respond path the live test exercised.
- **2026-07-26 (slice B)** — Session model + Claude install + monitor cards delivered. 29/29 headless tests green in the new `AskAgentHooksTest` target (installer: fresh/idempotent/preserve-foreign/unparseable-guard/uninstall; reducer: full phase lifecycle, feed cap, revive-on-new-prompt). Live verification with real sessions: headless `claude -p` produced SessionStart→UserPromptSubmit→SessionEnd envelopes end-to-end through the installed hooks, and the interactive Claude Code session on this machine streamed live PreToolUse/PostToolUse into the store while the app ran (no crash, settings.json intact after quit). Note: `-p` mode emits SessionEnd without Stop — reducer maps both to done.
- **2026-07-26 (slice A)** — Bridge + bidirectional socket delivered. Envelope schema finalized per §2.3: thin bridge, hook payload verbatim in `payload`, only `sessionId`/`cwd`/`tty` lifted for routing; interpretation is app-side (slice B). Response events = `PermissionRequest` for now; PreToolUse gating stays fire-and-forget. Verified: 10/10 protocol tests against a mock UDS server (fire-and-forget exit-0-fast, verbatim payload, allow/deny translation incl. reason escaping, app-closed fast-exit) + full loop through the real app (`debugAutoApproveHooks` defaults flag = the slice-A "debug button", scriptable) + legacy Hermes payload regression. Claude reply shape corrected to `decision.behavior` per ping-island.
- **2026-07-26 (later)** — The owner pushed `cba7b38`: tabbed multi-session terminals (`NotchTabBar`, `SessionStore`, `TerminalManager` on SwiftTerm `LocalProcessTerminalView`) + a heuristic attention pulse that text-scrapes permission prompts. Two notes for this plan: (1) the repo now has its own `SessionStore` for terminal tabs — the hooks-side store from Slice B must use a different name (proposal: `AgentSessionStore`); (2) the pulse/heuristic detection (`TerminalManager.classifyWaitingState`) is exactly what Slices B–C replace with real hook events. Push was missing the updated `TerminalViewRepresentable.swift` (build broke); reconstructed locally, uncommitted — the owner to push the original from their machine or approve the reconstruction.
