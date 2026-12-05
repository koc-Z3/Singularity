// AgentSession.swift
// Singularity-specific: session phase model + reducer for external agent
// sessions observed via hook envelopes (HOOKS_DETAILED_PLAN.md §2.5).
// Named AgentSession* — `SessionStore`/`TerminalSession` are the notch
// terminal tabs, a different thing entirely.
//
// Foundation-only on purpose: compiled into both the app target and the
// SingularityHooksTest tool target.

import Foundation

/// §2.5 phase table: what a session's card shows.
enum AgentSessionPhase: Equatable {
    case working
    case awaitingApproval
    case awaitingAnswer
    case done
}

struct AgentToolEvent: Identifiable, Equatable {
    let id: UUID
    let tool: String
    let detail: String?
    let at: Date
}

/// One AskUserQuestion entry parsed from a PermissionRequest payload.
struct AgentQuestion: Identifiable, Equatable {
    let id: String
    let text: String
    /// Short chip like "Theme" — rendered as the video's "[Theme]" tag.
    let header: String?
    let options: [AgentQuestionOption]
    /// AskUserQuestion's multiSelect: the user may pick several options.
    var multiSelect: Bool = false
}

struct AgentQuestionOption: Equatable {
    let label: String
    let detail: String?
}

struct AgentSession: Identifiable, Equatable {
    /// "\(source):\(sessionId)"
    let id: String
    let source: String
    let sessionId: String
    var cwd: String?
    var phase: AgentSessionPhase
    var lastEventName: String
    var currentTool: String?
    var toolFeed: [AgentToolEvent]
    /// Envelope held by HookSocketServer awaiting a decision (slice C).
    var pendingEnvelopeId: UUID?
    var pendingTitle: String?
    /// tool_input of the pending request: preview + answer reconstruction.
    var pendingToolInput: JSONValue?
    /// Parsed AskUserQuestion questions when phase == .awaitingAnswer.
    var pendingQuestions: [AgentQuestion]
    /// "Bypass": auto-allow subsequent approvals for this session.
    var bypassApprovals: Bool
    /// §36 "Ignore": the request was handed back to the agent's own app
    /// (no decision); cleared by the agent's next event.
    var waitingInApp: Bool = false
    /// Terminal app hosting the agent, for jump-to-terminal (slice E).
    var terminalBundleId: String?
    /// The notch tab hosting the agent, when it runs in one (jump target).
    var singularityTabId: String?
    /// The agent's terminal device, e.g. /dev/ttys003 (exact-tab jump).
    var tty: String?
    /// Last submitted prompt (UserPromptSubmit payload) — the "You: …"
    /// line on the attention panel.
    var lastPrompt: String?
    /// Model name when the agent's payloads carry one.
    var model: String?
    /// Last assistant text from the transcript tail (done-card summary).
    var summary: String?
    let startedAt: Date
    var updatedAt: Date
    var endedAt: Date?

    var displayName: String {
        if let cwd, !cwd.isEmpty {
            return (cwd as NSString).lastPathComponent
        }
        return String(sessionId.prefix(8))
    }

    /// Friendly name of the hosting terminal app for the chips row.
    var terminalDisplayName: String? {
        switch terminalBundleId {
        // Agents started in one of the notch's own tabs inherit the
        // app's __CFBundleIdentifier, which the bridge reports as-is.
        case "io.github.koc-z3.singularity": return "Singularity"
        case "com.googlecode.iterm2": return "iTerm"
        case "com.apple.Terminal": return "Terminal"
        case "com.mitchellh.ghostty": return "Ghostty"
        case "dev.warp.Warp-Stable": return "Warp"
        case "com.microsoft.VSCode": return "VS Code"
        case "com.todesktop.230313mzl4w4u92": return "Cursor"
        case "com.github.wez.wezterm": return "WezTerm"
        case "net.kovidgoyal.kitty": return "kitty"
        case "com.anthropic.claudefordesktop": return "Claude"
        case .some(let other): return (other.components(separatedBy: ".").last ?? other)
        case nil: return nil
        }
    }
}

enum AgentSessionReducer {
    static let maxFeedEntries = 20

    /// §39 D6: a request that waits for an answer but did not become a
    /// visible pending decision (no session_id, or an event the reducer
    /// does not show). The store releases it at once, so the agent asks in
    /// its own app instead of waiting up to the hook's 24 h timeout.
    static func isUnshownRequest(_ envelope: BridgeEnvelope, in sessions: [AgentSession]) -> Bool {
        envelope.expectsResponse && !sessions.contains { $0.pendingEnvelopeId == envelope.id }
    }

    /// Fold one envelope into the session list. Pure with respect to
    /// everything except the injected `now`.
    static func apply(
        _ envelope: BridgeEnvelope,
        to sessions: inout [AgentSession],
        now: Date = Date()
    ) {
        guard let sessionId = envelope.sessionId, !sessionId.isEmpty else { return }
        let key = "\(envelope.source):\(sessionId)"

        var session = sessions.first { $0.id == key } ?? AgentSession(
            id: key,
            source: envelope.source,
            sessionId: sessionId,
            cwd: envelope.cwd,
            phase: .working,
            lastEventName: envelope.event,
            currentTool: nil,
            toolFeed: [],
            pendingEnvelopeId: nil,
            pendingTitle: nil,
            pendingToolInput: nil,
            pendingQuestions: [],
            bypassApprovals: false,
            terminalBundleId: nil,
            singularityTabId: nil,
            tty: nil,
            lastPrompt: nil,
            model: nil,
            summary: nil,
            startedAt: now,
            updatedAt: now,
            endedAt: nil
        )
        session.updatedAt = now
        session.lastEventName = envelope.event
        if let cwd = envelope.cwd, !cwd.isEmpty {
            session.cwd = cwd
        }
        if let terminal = envelope.terminalBundleId, !terminal.isEmpty {
            session.terminalBundleId = terminal
        }
        if let tab = envelope.singularityTabId, !tab.isEmpty {
            session.singularityTabId = tab
        }
        if let tty = envelope.tty, !tty.isEmpty {
            session.tty = tty
        }
        if let model = envelope.payload["model"]?.stringValue, !model.isEmpty {
            session.model = model
        }

        // §36: any real step from the agent ends "answer in its app"; the
        // notification it sends when showing its own prompt does not.
        if envelope.event != "Notification" {
            session.waitingInApp = false
        }

        switch envelope.event {
        case "SessionStart", "UserPromptSubmit":
            session.phase = .working
            session.endedAt = nil
            clearPending(&session)
            if envelope.event == "UserPromptSubmit",
               let prompt = envelope.payload["prompt"]?.stringValue, !prompt.isEmpty {
                session.lastPrompt = String(prompt.prefix(160))
            }
        case "PreToolUse":
            session.phase = .working
            session.endedAt = nil
            clearPending(&session)
            let tool = envelope.payload["tool_name"]?.stringValue ?? "tool"
            session.currentTool = tool
            session.toolFeed.append(AgentToolEvent(
                id: UUID(),
                tool: tool,
                detail: toolDetail(envelope.payload),
                at: now
            ))
            if session.toolFeed.count > maxFeedEntries {
                session.toolFeed.removeFirst(session.toolFeed.count - maxFeedEntries)
            }
        case "PostToolUse":
            session.phase = .working
            session.endedAt = nil
            session.currentTool = nil
            clearPending(&session)
        case "PermissionRequest":
            let tool = envelope.payload["tool_name"]?.stringValue
            session.pendingEnvelopeId = envelope.id
            session.pendingTitle = tool
            session.pendingToolInput = envelope.payload["tool_input"]
            if tool == "AskUserQuestion" {
                session.phase = .awaitingAnswer
                session.pendingQuestions = parseQuestions(envelope.payload["tool_input"])
            } else {
                session.phase = .awaitingApproval
                session.pendingQuestions = []
            }
        case "Stop", "SessionEnd":
            session.phase = .done
            session.endedAt = now
            session.currentTool = nil
            clearPending(&session)
        default:
            // SubagentStop, Notification, PreCompact: activity only.
            break
        }

        if let index = sessions.firstIndex(where: { $0.id == key }) {
            sessions[index] = session
        } else {
            sessions.append(session)
        }
    }

    /// The held request a new PermissionRequest will replace in its session,
    /// if any: the session can show only one, so the caller frees the older
    /// bridge rather than leave it blocked with nothing to answer it.
    static func supersededEnvelopeId(by envelope: BridgeEnvelope, in sessions: [AgentSession]) -> UUID? {
        guard envelope.event == "PermissionRequest", let sessionId = envelope.sessionId else { return nil }
        let key = "\(envelope.source):\(sessionId)"
        guard let current = sessions.first(where: { $0.id == key })?.pendingEnvelopeId,
              current != envelope.id else { return nil }
        return current
    }

    /// Drop finished and dead sessions. A session still waiting on the
    /// user is kept for as long as its bridge can be held open
    /// (BridgeTimeouts.response): pruning it sooner would hide the only
    /// way to answer while the agent is still blocked on it.
    static func prune(
        _ sessions: inout [AgentSession],
        now: Date = Date(),
        doneLinger: TimeInterval = 300,
        staleCutoff: TimeInterval = 6 * 3600,
        pendingCutoff: TimeInterval = BridgeTimeouts.response
    ) {
        sessions.removeAll { session in
            let idle = now.timeIntervalSince(session.updatedAt)
            switch session.phase {
            case .done: return idle > doneLinger
            case .awaitingApproval, .awaitingAnswer: return idle > pendingCutoff
            default: return idle > staleCutoff
            }
        }
    }

    /// A decision went out for this envelope: leave the waiting phase.
    /// §36 "Ignore": the request was let go without a decision so the
    /// agent asks in its own app; the session waits there, not here.
    static func markIgnored(
        envelopeId: UUID,
        in sessions: inout [AgentSession],
        now: Date = Date()
    ) {
        guard let index = sessions.firstIndex(where: { $0.pendingEnvelopeId == envelopeId }) else {
            return
        }
        clearPending(&sessions[index])
        sessions[index].phase = .working
        sessions[index].waitingInApp = true
        sessions[index].updatedAt = now
    }

    static func markResponded(
        envelopeId: UUID,
        in sessions: inout [AgentSession],
        now: Date = Date()
    ) {
        guard let index = sessions.firstIndex(where: { $0.pendingEnvelopeId == envelopeId }) else {
            return
        }
        clearPending(&sessions[index])
        sessions[index].phase = .working
        sessions[index].updatedAt = now
    }

    private static func clearPending(_ session: inout AgentSession) {
        session.pendingEnvelopeId = nil
        session.pendingTitle = nil
        session.pendingToolInput = nil
        session.pendingQuestions = []
    }

    /// AskUserQuestion tool_input → question list. Payload shape:
    /// {"questions":[{"question": "...", "header": "...",
    ///   "options":[{"label": "...", "description": "..."} | "..."]}]}
    static func parseQuestions(_ toolInput: JSONValue?) -> [AgentQuestion] {
        guard case .array(let rawQuestions)? = toolInput?["questions"] else { return [] }
        return rawQuestions.enumerated().compactMap { index, raw in
            let text = raw["question"]?.stringValue
                ?? raw["prompt"]?.stringValue
                ?? ""
            guard !text.isEmpty else { return nil }
            var options: [AgentQuestionOption] = []
            if case .array(let rawOptions)? = raw["options"] {
                options = rawOptions.compactMap { option in
                    if let plain = option.stringValue {
                        return AgentQuestionOption(label: plain, detail: nil)
                    }
                    guard let label = option["label"]?.stringValue else { return nil }
                    return AgentQuestionOption(
                        label: label,
                        detail: option["description"]?.stringValue
                    )
                }
            }
            let id = raw["id"]?.stringValue ?? "\(index)"
            return AgentQuestion(
                id: id,
                text: text,
                header: raw["header"]?.stringValue,
                options: options,
                multiSelect: {
                    if case .bool(let flag)? = raw["multiSelect"] { return flag }
                    return false
                }()
            )
        }
    }

    /// Build the answer reply payload: the original tool_input plus an
    /// "answers" object keyed by question text (ping-island's verified
    /// contract for Claude Code's AskUserQuestion): a string for a
    /// single-choice question, an array of labels for a multiSelect one.
    /// `selections` maps question id → chosen labels. The bridge emits it
    /// as decision.updatedInput.
    static func answerPayload(
        toolInput: JSONValue?,
        questions: [AgentQuestion],
        selections: [String: [String]]
    ) -> JSONValue {
        var root: [String: JSONValue]
        if case .object(let object)? = toolInput {
            root = object
        } else {
            root = [:]
        }
        var answers: [String: JSONValue] = [:]
        for question in questions {
            guard let chosen = selections[question.id], let first = chosen.first else { continue }
            answers[question.text] = question.multiSelect
                ? .array(chosen.map(JSONValue.string))
                : .string(first)
        }
        root["answers"] = .object(answers)
        return .object(root)
    }

    /// One row of the attention panel's Edit preview, video-style:
    /// every old line (−, red) then every new line (+, green), each
    /// side numbered from 1.
    struct DiffLine: Equatable, Identifiable {
        enum Kind: Equatable { case removed, added }
        let id: Int
        let kind: Kind
        let number: Int
        let text: String
    }

    /// Build the video-style diff rows from an Edit tool_input. Returns
    /// the (possibly capped) rows plus the true removed/added counts
    /// for the "+N −N" badge.
    static func diffLines(
        oldText: String?,
        newText: String?,
        capPerSide: Int = 4
    ) -> (lines: [DiffLine], removed: Int, added: Int) {
        let oldLines = (oldText?.isEmpty == false) ? oldText!.components(separatedBy: "\n") : []
        let newLines = (newText?.isEmpty == false) ? newText!.components(separatedBy: "\n") : []
        var rows: [DiffLine] = []
        var id = 0
        for (index, line) in oldLines.prefix(capPerSide).enumerated() {
            rows.append(DiffLine(id: id, kind: .removed, number: index + 1, text: line))
            id += 1
        }
        for (index, line) in newLines.prefix(capPerSide).enumerated() {
            rows.append(DiffLine(id: id, kind: .added, number: index + 1, text: line))
            id += 1
        }
        return (rows, oldLines.count, newLines.count)
    }

    /// First human-meaningful field of a tool_input, for the feed line.
    static func toolDetail(_ payload: JSONValue) -> String? {
        guard let input = payload["tool_input"] else { return nil }
        for key in ["command", "file_path", "pattern", "url", "prompt", "description"] {
            if let value = input[key]?.stringValue, !value.isEmpty {
                return String(value.prefix(80))
            }
        }
        return nil
    }
}
