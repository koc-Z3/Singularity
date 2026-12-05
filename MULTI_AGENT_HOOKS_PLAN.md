# Multi-Agent Hooks Plan (Phase 2)

**Status (2026-11-17): complete.** All five sub-slices A–E shipped on 2026-07-26
(`29bb61a`, `ee188fa`, `7ffa4d6`, `6a5606d`, `e3b5843`). The per-item ledger and the
open follow-ups are in [HOOKS_DETAILED_PLAN.md](HOOKS_DETAILED_PLAN.md) §3. The copy
inventory below was the plan going in; far less was vendored than it lists — see the
note under that table.

Goal: the Vibe Island feature set — **Monitor / Approve / Ask / Jump** — driven by hooks
from external agent sessions (Claude Code, Codex, OpenCode, Hermes, OpenClaw), rendered
in the AskAgent notch alongside the existing embedded Hermes terminal.

Reference video features → capabilities:

| Video moment | Capability |
|---|---|
| Collapsed notch: pixel mascots + "Working…" | Monitor (ambient) |
| Session list: 3 sessions w/ agent + model + terminal badges, elapsed, live tool feed | Monitor |
| Edit diff card, Deny / Allow Once / Bypass (⌘N/⌘Y) | Approve |
| "Claude's Question" card, numbered options ⌥1/⌥2/⌥3 | Ask |
| "Done — click to jump" + summary bullets | Notify + Jump |
| `5h 9% 4h11m \| 7d 9% 6d12h` strip | Usage tracking |

## Key finding (verified 2026-07-26)

ping-island (Apache-2.0)
already implements **all of the above for all five target agents**. This phase is
vendor + strip + rename, not greenfield. Same [COPY]/[MODIFY]/[GLUE] method as the MVP.

Our slice-5 `HookSocketServer.swift` is the stripped fire-and-forget version of
ping-island's; its header comment lists exactly what we removed (BridgeEnvelope,
expectsResponse, BridgeResponse, multi-provider codegen). Phase 2 adds those back.

## Per-agent integration matrix (from ping-island `ClientProfile.swift:548-990`)

| Agent | Install target | Kind | Protocol family | Approvals? |
|---|---|---|---|---|
| Claude Code | `~/.claude/settings.json` | JSON hooks | claude | ✅ `PermissionRequest` (86 400 s timeout) |
| Codex | `~/.codex/hooks.json` | JSON hooks (Claude-style names) | codex | ✅ `PermissionRequest` |
| OpenCode | `~/.config/opencode/plugins/askagent.js` + activation entry in `~/.config/opencode/opencode.json` | JS plugin | claude (via bridge args) | ✅ via plugin permission API |
| Hermes | `~/.hermes/plugins/askagent` (already shipped in MVP) | plugin dir | claude (via bridge args) | ✅ (upgrade our plugin to request/response) |
| OpenClaw | `~/.openclaw/hooks/askagent-openclaw` + activation entry in `~/.openclaw/openclaw.json` | hook dir | claude (via bridge args) | ❌ monitor-only — its event set is lifecycle/messages (`command:new/reset/stop`, `message:received/sent`, `session:compact:*`, `session:patch`), no PermissionRequest |

Claude-protocol event set (Claude Code, and reused by most profiles): `SessionStart`,
`SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest`,
`Notification`, `Stop`, `SubagentStop`, `PreCompact`.

## Architecture

```
agent hook config ──invokes──▶ AskAgentBridge (one embedded executable,
                               protocol families: claude / codex / gemini)
        │  JSON envelope {event, session, client-kind, expectsResponse} over UDS
        ▼
HookSocketServer (~/.askagent/agent.sock)   [MODIFY: add response writing back]
        ▼
SessionStore / SessionState  ── per-session phase machine, provider matching
        ▼
NotchViewModel ▶ notch cards: session list · tool feed · approval diff · question · done
        │
        └─ responses (allow/deny/answer) ──▶ socket ──▶ blocked bridge ──▶ agent
```

The embedded PTY Hermes terminal stays as-is; external sessions render as cards in the
same expanded notch. Collapsed notch swaps "Working…"/mascot status in for idle.

## Copy inventory (ping-island → AskAgent)

| Component | Tag | Source (ping-island) |
|---|---|---|
| Bridge executable + codec + runtime config | `[MODIFY]` | `Prototype/Sources/IslandBridge`, `IslandShared/BridgeCodec.swift`, `PingIsland/Services/Hooks/BridgeRuntime{Paths,ConfigWriter}.swift`, `scripts/embed-ping-island-bridge.sh` (rename ping_island → askagent) |
| Socket server w/ envelopes + response routing | `[MODIFY]` | `Services/Hooks/HookSocketServer.swift` (2 174 ln) — merge into ours |
| Hook installer (zero-config, per-profile) | `[MODIFY]` | `Services/Hooks/HookInstaller.swift` (4 015 ln) — keep only our 5 profiles |
| Client profiles + provider matching | `[MODIFY]` | `Models/ClientProfile.swift` (1 567 ln), `Models/SessionProvider.swift` (1 169 ln) — trim to 5 agents |
| Session state machine + store | `[COPY]` | `Models/SessionState.swift`, `Services/Session/SessionStore.swift`, `RuntimeSessionRegistry.swift` |
| Tool event processing + result cards | `[COPY]` | `ToolEventProcessor.swift`, `ToolResultData.swift`, `ToolResultViews.swift`, `MCPToolFormatter.swift` |
| Approval handling + recent-response store | `[COPY]` | `ToolApprovalHandler.swift`, `RecentInterventionResponseStore.swift` |
| Question form (AskUserQuestion) | `[COPY]` | `SessionQuestionForm.swift` + `SessionMonitor` AskUserQuestion path |
| Jump-to-terminal | `[MODIFY]` | `TerminalSessionFocuser.swift`, `WindowFocuser.swift`, `TerminalAppRegistry.swift`, `ActiveWindowFrameResolver.swift` — **drop** tmux/yabai/SSH remote support |
| Usage strip (5h/7d) | `[COPY]` | `ClaudeUsage.swift`, `ClaudeTranscriptUsage.swift`, `UsageSummaryPresenter.swift`, `UsageSummaryStripView.swift` (+ `CodexUsage.swift` later) |
| Codex transcript/rollout watching | `[COPY]` | `CodexRolloutParser.swift`, `CodexAppServerMonitor.swift` (sub-slice D) |
| Mascot/collapsed status | `[COPY]` | `MascotView.swift`, `MascotStatus.swift`, `PixelNumberView.swift` |
| **Not vendored** (against reduce-code rule) | — | telemetry, IDE extensions, remote SSH, tmux/yabai, sound packs, i18n, detached island, chat history |

**What was actually vendored (2026-11-17):** the bridge (`AA-Bridge/main.swift`), the
JSON value type in `AA/BridgeProtocol.swift`, the response-routing pattern in
`HookSocketServer`, and the statusline usage loader (`ClaudeUsage`, adapted). The rest
of the table was rewritten lean for AskAgent on ping-island's patterns instead of
copied: installers (`ClaudeHookInstaller`, `PluginHookInstallers`), session model
(`AgentSession`, `AgentSessionStore`), cards and panels (`AgentSessionCardsView`,
`AttentionPanelView`), mascot (`PixelMascotView`). The OAuth usage meters
(`ClaudeOAuthUsage`) came later from OpenUsage, not ping-island. Not brought over at
all: `ToolResultViews`,
`MCPToolFormatter`, `RecentInterventionResponseStore`, `TerminalSessionFocuser`
(jump is app-level only), Codex rollout parsing.

## Sub-slices (each testable in isolation)

| # | Sub-slice | Testable artifact | Status |
|---|---|---|---|
| A | Bridge + envelope protocol; upgrade `HookSocketServer` to bidirectional | CLI: pipe a fake `PermissionRequest` through the bridge, answer from a debug button, see JSON decision on bridge stdout | ✅ `29bb61a` |
| B | Session model + Claude Code hook install; **monitor-only** notch feed (session cards, tool feed, Stop/done state) | Run `claude` in iTerm → session card appears with live tool feed, "Done" on Stop | ✅ `ee188fa` |
| C | Approve + Ask cards (diff view, Deny/Allow Once/Bypass, ⌥-shortcut option rows) | Trigger an Edit needing permission → approve from the notch, agent proceeds | ✅ `7ffa4d6` — button clicks themselves were not automatable; the reply path was exercised live |
| D | Remaining agents: Codex, OpenCode, OpenClaw, Hermes plugin unification | One session card per agent, correct badges; OpenClaw monitor-only | ✅ `6a5606d` — Codex and OpenClaw not yet seen with a live session; OpenCode and Hermes are monitor-only |
| E | Jump-to-terminal + usage strip + collapsed mascots | Click Done card → correct iTerm window/tab focused; usage % matches `claude` /status | ✅ `e3b5843` — jump activates the terminal app, not the exact tab |

Dependencies: B needs A. C needs B. D needs A–B (C optional per agent). E independent of C/D.

## Notes

- License: Apache-2.0 — keep original headers, extend `THIRD_PARTY_LICENSES.md` entry.
- Socket path stays `~/.askagent/agent.sock`; bridge name `askagent-bridge`.
- Approval buttons in notch must not steal focus from the terminal (ping-island's
  NotchWindow already handles non-activating panels — compare with our slice-6 window).
- OpenClaw runs as a gateway daemon, not in a terminal → no terminal badge, no Jump;
  card shows lifecycle + message events only.
- Gemini CLI support comes almost free (its own protocol family in the bridge) — parked
  unless wanted.
