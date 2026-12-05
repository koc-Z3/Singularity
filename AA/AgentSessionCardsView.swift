// AgentSessionCardsView.swift
// Singularity-specific: monitor UI for external agent sessions observed via
// hooks (HOOKS_DETAILED_PLAN.md §2.5), rendered below the embedded
// terminal in the expanded notch. Round-2 task 2 turned the old
// horizontally-scrolling cards into a vertical strip; since 2026-11-25 it
// is folded into one summary pill by default and the rows unfold on
// click. Slice C actions (Approve/Ask) stay inline in the rows.

import AppKit
import SwiftUI

struct AgentSessionCardsView: View {
    var store: AgentSessionStore
    /// The bar's frame in global (window) space, for the §17 pop-up timer.
    var onFrame: (CGRect) -> Void = { _ in }

    /// Folded by default: the strip is one small summary pill, and the
    /// full rows unfold only when asked (kept across launches).
    @AppStorage("agentsStripExpanded") private var expanded = false

    /// Rows beyond this scroll vertically instead of growing the notch.
    private static let visibleRowLimit = 3

    private var pendingCount: Int {
        store.sessions.filter { $0.phase == .awaitingApproval || $0.phase == .awaitingAnswer }.count
    }
    private var workingCount: Int { store.sessions.filter { $0.phase == .working }.count }

    /// §17: a pending decision unfolds the bar without touching the saved
    /// choice; it folds back once nothing is pending.
    /// §36: a session handed back with "Ignore" still wants an answer (in
    /// its own app), so its row stays visible too.
    private var showRows: Bool { expanded || pendingCount > 0 || store.sessions.contains { $0.waitingInApp } }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            summaryPill
            if showRows {
                if store.sessions.count > Self.visibleRowLimit {
                    ScrollView(.vertical, showsIndicators: false) { rows }
                        .frame(maxHeight: 172)
                } else {
                    rows
                }
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onFrame($0) }
        .animation(.easeOut(duration: 0.18), value: pendingCount > 0)
    }

    /// "3 agents · 1 needs OK · 2 working ▾" — one line; click to fold or
    /// unfold the rows.
    private var summaryPill: some View {
        Button {
            withAnimation(.easeOut(duration: 0.18)) { expanded.toggle() }
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(pendingCount > 0 ? Color.red : (workingCount > 0 ? Color.orange : Color.green))
                    .frame(width: 5, height: 5)
                Text(store.sessions.count == 1 ? "1 agent" : "\(store.sessions.count) agents")
                    .foregroundStyle(.white.opacity(0.7))
                if pendingCount > 0 {
                    Text("· \(pendingCount) needs OK")
                        .foregroundStyle(.red.opacity(0.9))
                }
                if workingCount > 0 {
                    Text("· \(workingCount) working")
                        .foregroundStyle(.white.opacity(0.45))
                }
                Image(systemName: showRows ? "chevron.up" : "chevron.down")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .font(.system(size: 9, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(0.07)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(expanded ? "Hide the agent list" : "Show the agent list — click a row to jump to its terminal")
        .accessibilityLabel(showRows ? "Hide agents" : "Show agents")
    }

    private var rows: some View {
        VStack(spacing: 5) {
            // Sessions waiting on a decision first.
            ForEach(store.sessions.filter(\.isWaitingOnUser) + store.sessions.filter { !$0.isWaitingOnUser }) { session in
                AgentSessionRow(session: session, store: store)
            }
        }
    }
}

private struct AgentSessionRow: View {
    let session: AgentSession
    var store: AgentSessionStore
    @State private var hovering = false

    private var accent: Color {
        switch session.source {
        case "claude": return .orange
        case "codex": return .teal
        case "hermes": return .purple
        case "opencode": return .green
        default: return .gray
        }
    }

    private var canJump: Bool { session.terminalBundleId != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                // Agent-colored accent bar: the row's "who" at a glance.
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(accent)
                    .frame(width: 3, height: 20)

                Text(session.source)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.black.opacity(0.85))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(accent.opacity(0.9)))

                Text(session.displayName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)

                phaseBadge

                Spacer(minLength: 4)

                if session.phase == .working, session.currentTool != nil {
                    TabSpinner()
                        .frame(width: 8, height: 8)
                }

                // Ticks once a second while the session runs; the label
                // would otherwise freeze between hook events (an agent
                // thinking quietly showed the same "12s" for minutes).
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(elapsedText(now: context.date))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.35))
                }

                if canJump, session.phase == .awaitingApproval || session.phase == .awaitingAnswer || session.waitingInApp {
                    // §23: while a choice waits, say where the jump goes.
                    Button(action: jumpToTerminal) {
                        Text(jumpLabel)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(accent.opacity(0.95))
                            .lineLimit(1)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(accent.opacity(0.18)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(jumpLabel)
                    .accessibilityLabel(jumpLabel)
                } else if canJump {
                    Image(systemName: "terminal")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(hovering ? 0.85 : 0.3))
                        .help("Jump to \(session.terminalDisplayName ?? "terminal")")
                }
            }

            Text(feedLine)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(session.phase == .done ? 2 : 1)
                .truncationMode(.middle)
                .padding(.leading, 10)

            if session.phase == .awaitingApproval {
                approvalPanel
                    .padding(.leading, 10)
            } else if session.phase == .awaitingAnswer {
                questionPanel
                    .padding(.leading, 10)
                actionButton("Ignore", tint: .gray) { store.ignore(session) }
                    .help("No answer here: collapse and answer it in \(session.terminalDisplayName ?? "the agent's app")")
                    .padding(.leading, 10)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(hovering ? 0.075 : 0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(borderColor, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onHover { hovering = $0 }
        .onTapGesture { jumpToTerminal() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(canJump ? .isButton : [])
        .accessibilityAction { jumpToTerminal() }
    }

    /// "Jump to iTerm" / "Jump to tab" (§23).
    private var jumpLabel: String {
        if session.terminalBundleId == Bundle.main.bundleIdentifier { return "Jump to tab" }
        return "Jump to \(session.terminalDisplayName ?? "terminal")"
    }

    /// Slice E: clicking a row focuses the terminal app hosting the
    /// agent (app-level focus; OpenClaw runs as a gateway → no target).
    private func jumpToTerminal() {
        guard let bundleId = session.terminalBundleId else { return }
        // The agent runs in one of our own tabs: activating Singularity would
        // do nothing visible, so switch to the tab instead.
        if bundleId == Bundle.main.bundleIdentifier {
            selectOwnTab()
            return
        }
        // Terminal.app / iTerm2: bring forward the exact tab by its tty.
        // macOS asks once per app for permission; on refusal or no match
        // this falls through to activating the app (the old behaviour).
        if let tty = session.tty,
           let source = TerminalTabScript.source(bundleId: bundleId, tty: tty),
           let script = NSAppleScript(source: source) {
            var error: NSDictionary?
            let result = script.executeAndReturnError(&error)
            if error == nil, result.stringValue == "ok" { return }
            let detail = error.map { "\($0)" } ?? result.stringValue ?? "nil"
            AppLogger.trace("jump: exact-tab script for \(bundleId) gave \(detail); activating the app instead")
        }
        guard let app = NSRunningApplication
                  .runningApplications(withBundleIdentifier: bundleId)
                  .first else { return }
        app.activate()
    }

    /// Pick the notch tab the agent runs in: the exact tab when its hooks
    /// carried SINGULARITY_TAB_ID, else a tab whose working directory matches
    /// (tabs learn it from OSC 7, which not every shell sends), else the
    /// only tab there is. With no match the current tab stays.
    private func selectOwnTab() {
        let tabs = SessionStore.shared.sessions
        let cwd = session.cwd.map { ($0 as NSString).standardizingPath }
        let byId = session.singularityTabId.flatMap { id in tabs.first { $0.id.uuidString == id } }
        let match = byId ?? tabs.first { tab in
            cwd != nil && (tab.workingDirectory as NSString).standardizingPath == cwd
        } ?? (tabs.count == 1 ? tabs.first : nil)
        if let match {
            SessionStore.shared.selectSession(match.id)
        }
    }

    // MARK: - Approve (slice C)

    private var approvalPanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(previewLines, id: \.self) { line in
                Text(line)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            HStack(spacing: 6) {
                actionButton("Deny", tint: .red) { store.deny(session) }
                    .keyboardShortcut("n", modifiers: .command)
                actionButton("Allow Once", tint: .green) { store.allow(session) }
                    .keyboardShortcut("y", modifiers: .command)
                actionButton("Bypass", tint: .orange) { store.bypass(session) }
                actionButton("Ignore", tint: .gray) { store.ignore(session) }
                    .help("No answer here: collapse and answer it in \(session.terminalDisplayName ?? "the agent's app")")
            }
        }
        .padding(.top, 2)
    }

    /// Compact tool preview from the pending tool_input: the command,
    /// the file plus old→new snippets for edits, or the first string field.
    private var previewLines: [String] {
        guard let input = session.pendingToolInput else { return [] }
        var lines: [String] = []
        if let command = input["command"]?.stringValue {
            lines.append("$ " + command.prefix(70))
        }
        if let file = input["file_path"]?.stringValue {
            lines.append((file as NSString).lastPathComponent)
        }
        if let old = input["old_string"]?.stringValue {
            lines.append("− " + old.replacingOccurrences(of: "\n", with: "⏎").prefix(60))
        }
        if let new = input["new_string"]?.stringValue {
            lines.append("+ " + new.replacingOccurrences(of: "\n", with: "⏎").prefix(60))
        }
        if lines.isEmpty, let url = input["url"]?.stringValue {
            lines.append(url)
        }
        return Array(lines.prefix(3))
    }

    // MARK: - Ask (slice C)

    private var questionPanel: some View {
        VStack(alignment: .leading, spacing: 5) {
            if session.pendingQuestions.count > 1
                || session.pendingQuestions.first?.multiSelect == true {
                // Several questions, or pick-several: answering from here
                // would send a partial reply. Hand over to the full panel.
                Text(session.pendingQuestions.first?.text ?? "")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(3)
                actionButton(
                    session.pendingQuestions.count > 1
                        ? "Answer \(session.pendingQuestions.count) questions…"
                        : "Answer in panel…",
                    tint: .orange
                ) {
                    NotificationCenter.default.post(name: .showAttentionPanel, object: nil)
                }
            } else if let question = session.pendingQuestions.first {
                Text(question.text)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    Button {
                        store.answer(session, selections: [question.id: [option.label]])
                    } label: {
                        HStack(spacing: 8) {
                            Text("\(index + 1)")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.black.opacity(0.85))
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(Color.orange.opacity(0.85)))
                            Text(option.label)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(2)
                            Spacer(minLength: 0)
                            Text("⌥\(index + 1)")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.35))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.07)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .modifier(OptionShortcut(index: index))
                }
                // Typing needs room: "Other…" opens the full panel.
                actionButton("Other… type your own answer", tint: .orange) {
                    NotificationCenter.default.post(name: .showAttentionPanel, object: nil)
                }
            } else {
                actionButton("Dismiss", tint: .gray) { store.allow(session) }
            }
        }
        .padding(.top, 2)
    }

    private func actionButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(tint.opacity(0.15)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var phaseBadge: some View {
        switch session.phase {
        case .working where session.waitingInApp:
            // §36: handed back with "Ignore".
            Label("answer in \(session.terminalDisplayName ?? "its app")", systemImage: "arrow.uturn.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.orange.opacity(0.9))
        case .working:
            Text("working")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.cyan.opacity(0.8))
        case .awaitingApproval:
            Label("needs approval", systemImage: "lock.shield.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.red)
        case .awaitingAnswer:
            Label("question", systemImage: "questionmark.circle.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.yellow)
        case .done:
            Label("done", systemImage: "checkmark.circle.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.green)
        }
    }

    private var feedLine: String {
        if session.phase == .awaitingApproval {
            return "wants: \(session.pendingTitle ?? "permission")"
        }
        if session.phase == .done {
            if let summary = session.summary {
                return summary.replacingOccurrences(of: "\n", with: " · ")
            }
            return "finished · \(session.toolFeed.count) tool calls"
        }
        if let entry = session.toolFeed.last {
            if let detail = entry.detail {
                return "\(entry.tool) · \(detail)"
            }
            return entry.tool
        }
        return session.lastEventName
    }

    private var borderColor: Color {
        switch session.phase {
        case .awaitingApproval: return .red.opacity(0.5)
        case .awaitingAnswer: return .yellow.opacity(0.5)
        default: return .white.opacity(0.08)
        }
    }

    private func elapsedText(now: Date) -> String {
        let reference = session.endedAt ?? now
        let seconds = Int(reference.timeIntervalSince(session.startedAt))
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3600 { return "\(seconds / 60)m \(seconds % 60)s" }
        return "\(seconds / 3600)h \((seconds % 3600) / 60)m"
    }
}

/// ⌥1…⌥9 activate question options (§2.5). Applied only for the first
/// nine options; later ones stay click-only.
private struct OptionShortcut: ViewModifier {
    let index: Int

    func body(content: Content) -> some View {
        if index < 9, let character = Character("\(index + 1)").unicodeScalars.first {
            content.keyboardShortcut(KeyEquivalent(Character(character)), modifiers: .option)
        } else {
            content
        }
    }
}

private struct TabSpinner: View {
    @State private var isAnimating = false

    var body: some View {
        Circle()
            .trim(from: 0.05, to: 0.8)
            .stroke(Color.cyan.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            .rotationEffect(.degrees(isAnimating ? 360 : 0))
            .animation(.linear(duration: 0.8).repeatForever(autoreverses: false), value: isAnimating)
            .onAppear { isAnimating = true }
    }
}

private extension AgentSession {
    var isWaitingOnUser: Bool { phase == .awaitingApproval || phase == .awaitingAnswer }
}
