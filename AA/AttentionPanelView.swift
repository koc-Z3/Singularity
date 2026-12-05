// AttentionPanelView.swift
// Singularity-specific: the video-parity popup content shown while an
// agent session waits on the user (NOTCH_VIDEO_PARITY_PLAN.md tasks
// C/D). Replaces the terminal area of the expanded notch for the first
// pending session: session header + chips, tool preview (real diff for
// Edit), and the Deny / Allow Once / Bypass row. Questions render
// numbered option rows with ⌥n shortcuts, plus "Other…" to type an
// answer that isn't listed (PLAN.md §14).

import SwiftUI

struct AttentionPanelView: View {
    let session: AgentSession
    var store: AgentSessionStore
    /// "Show all N sessions" — flips the notch back to the normal view.
    var onShowAll: () -> Void
    /// Collapse the notch without deciding — the request stays pending
    /// and the collapsed bar keeps its attention status (round-2 task 1).
    var onDismiss: () -> Void
    var sessionCount: Int

    private var accent: Color {
        switch session.source {
        case "claude": return .orange
        case "codex": return .teal
        case "hermes": return .purple
        case "opencode": return .green
        default: return .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            chipsRow
            headerRow

            if session.phase == .awaitingAnswer {
                questionBody
            } else {
                approvalBody
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                // §36: no answer here; the agent asks in its own app.
                Button("Ignore — answer in \(session.terminalDisplayName ?? "the agent's app")") {
                    store.ignore(session)
                }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                Text("·").font(.system(size: 10)).foregroundStyle(.white.opacity(0.3))
                Button(
                    sessionCount > 1 ? "Show all \(sessionCount) sessions" : "Show terminal",
                    action: onShowAll
                )
                .buttonStyle(.plain)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.45))
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Header

    private var chipsRow: some View {
        HStack(spacing: 6) {
            Spacer(minLength: 0)
            chip(session.source.capitalized, fill: accent.opacity(0.85), textColor: .black)
            if let model = session.model {
                chip(model, fill: .white.opacity(0.12), textColor: .white.opacity(0.85))
            }
            if let terminal = session.terminalDisplayName {
                chip(terminal, fill: .white.opacity(0.12), textColor: .white.opacity(0.85))
            }
            dismissButton
        }
    }

    /// Esc or ✕ hides the popup; the agent keeps waiting and the request
    /// can be answered later (reopen the notch, or from the terminal).
    private var dismissButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.65))
                .frame(width: 17, height: 17)
                .background(Circle().fill(Color.white.opacity(0.12)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .help("Hide — the request stays pending")
        .accessibilityLabel("Hide — the request stays pending")
    }

    private func chip(_ text: String, fill: Color, textColor: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(textColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(fill))
            .lineLimit(1)
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: 8) {
            phaseGlyph
            VStack(alignment: .leading, spacing: 2) {
                Text("\(session.displayName) · \(session.lastPrompt ?? session.lastEventName)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let prompt = session.lastPrompt {
                    Text("You: \(prompt)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var phaseGlyph: some View {
        Image(systemName: session.phase == .awaitingAnswer
            ? "questionmark.bubble.fill"
            : "exclamationmark.shield.fill")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(session.phase == .awaitingAnswer ? .yellow : accent)
            .frame(width: 24)
    }

    // MARK: - Approval body (task C)

    @ViewBuilder
    private var approvalBody: some View {
        let input = session.pendingToolInput

        HStack(spacing: 6) {
            Label(session.pendingTitle ?? "Permission", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.orange)
            if let file = input?["file_path"]?.stringValue {
                Text((file as NSString).lastPathComponent)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            diffCountBadge
            Spacer(minLength: 0)
        }

        toolPreview

        HStack(spacing: 8) {
            actionButton("Deny", textColor: .white.opacity(0.9), fill: .white.opacity(0.1)) {
                store.deny(session)
            }
            .keyboardShortcut("n", modifiers: .command)

            actionButton("Allow Once", textColor: .black, fill: .white) {
                store.allow(session)
            }
            .keyboardShortcut("y", modifiers: .command)

            actionButton("Bypass", textColor: .white, fill: .red.opacity(0.85)) {
                store.bypass(session)
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private var diffCountBadge: some View {
        let input = session.pendingToolInput
        if input?["old_string"] != nil || input?["new_string"] != nil {
            let diff = AgentSessionReducer.diffLines(
                oldText: input?["old_string"]?.stringValue,
                newText: input?["new_string"]?.stringValue
            )
            HStack(spacing: 4) {
                Text("+\(diff.added)")
                    .foregroundStyle(.green)
                Text("−\(diff.removed)")
                    .foregroundStyle(.red)
            }
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
        }
    }

    @ViewBuilder
    private var toolPreview: some View {
        let input = session.pendingToolInput

        if input?["old_string"] != nil || input?["new_string"] != nil {
            diffBlock
        } else if let command = input?["command"]?.stringValue {
            codeBlock("$ " + command)
        } else if let url = input?["url"]?.stringValue {
            codeBlock(url)
        } else if let detail = session.pendingToolInput.flatMap({
            AgentSessionReducer.toolDetail(.object(["tool_input": $0]))
        }) {
            codeBlock(detail)
        } else {
            codeBlock("(no preview)")
        }
    }

    private var diffBlock: some View {
        let input = session.pendingToolInput
        let diff = AgentSessionReducer.diffLines(
            oldText: input?["old_string"]?.stringValue,
            newText: input?["new_string"]?.stringValue
        )
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(diff.lines) { line in
                HStack(spacing: 6) {
                    Text("\(line.number)")
                        .frame(width: 16, alignment: .trailing)
                        .foregroundStyle(.white.opacity(0.3))
                    Text(line.kind == .removed ? "−" : "+")
                        .foregroundStyle(line.kind == .removed ? .red : .green)
                    Text(line.text)
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 10.5, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(
                    (line.kind == .removed ? Color.red : Color.green)
                        .opacity(0.16)
                )
            }
            if diff.removed > 4 || diff.added > 4 {
                Text("…")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(.horizontal, 8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func codeBlock(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.white.opacity(0.85))
            .lineLimit(3)
            .truncationMode(.middle)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))
    }

    private func actionButton(
        _ title: String,
        textColor: Color,
        fill: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(textColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Question body (task D)

    /// Multi-question requests step through one question at a time,
    /// accumulating selections; the reply goes out with the last answer.
    @State private var questionIndex = 0
    @State private var selections: [String: [String]] = [:]
    /// Options ticked so far on the current multiSelect question.
    @State private var ticked: [String] = []

    private var questionTitle: String {
        switch session.source {
        case "claude": return "Claude's Question"
        case "codex": return "Codex's Question"
        case "hermes": return "Hermes' Question"
        default: return "\(session.source.capitalized)'s Question"
        }
    }

    /// Row under the pointer (hover highlight).
    @State private var hoveredRow: Int?
    /// "Other…" turned into a text field.
    @State private var typingOther = false
    @State private var otherText = ""
    @FocusState private var otherFocused: Bool

    private var trimmedOther: String { otherText.trimmingCharacters(in: .whitespacesAndNewlines) }

    @ViewBuilder
    private var questionBody: some View {
        if session.pendingQuestions.indices.contains(questionIndex) {
            let question = session.pendingQuestions[questionIndex]

            HStack(spacing: 8) {
                Label(questionTitle, systemImage: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.orange)
                if let header = question.header, !header.isEmpty {
                    chip(header, fill: .orange.opacity(0.22), textColor: .orange)
                }
                if session.pendingQuestions.count > 1 {
                    Text("\(questionIndex + 1) of \(session.pendingQuestions.count)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }
                Spacer(minLength: 0)
            }

            Text(question.text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 6) {
                    ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                        optionRow(question: question, index: index, label: option.label, detail: option.detail)
                    }
                    otherRow(question: question, index: question.options.count)
                }
            }
            .frame(maxHeight: .infinity)

            if question.multiSelect {
                HStack(spacing: 10) {
                    Text(ticked.isEmpty && trimmedOther.isEmpty ? "Pick one or more" : "\(ticked.count + (trimmedOther.isEmpty ? 0 : 1)) picked")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer(minLength: 0)
                    let ready = !ticked.isEmpty || !trimmedOther.isEmpty
                    Button {
                        answer(question: question, choices: ticked + (trimmedOther.isEmpty ? [] : [trimmedOther]))
                    } label: {
                        Text("Submit")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ready ? .black : .white.opacity(0.35))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(ready ? Color.orange : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .disabled(!ready)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Submit (⌘↩)")
                }
            }
        } else {
            Text("Waiting for a question payload…")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private func optionRow(question: AgentQuestion, index: Int, label: String, detail: String?) -> some View {
        let isTicked = question.multiSelect && ticked.contains(label)
        return Button {
            if question.multiSelect {
                toggle(label)
            } else {
                answer(question: question, choices: [label])
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                rowBadge(index: index, multiSelect: question.multiSelect, ticked: isTicked)
                VStack(alignment: .leading, spacing: 3) {
                    Text(label)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(2)
                    if let detail, !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                shortcutHint(index)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(rowBackground(highlighted: hoveredRow == index || isTicked))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveredRow = $0 ? index : (hoveredRow == index ? nil : hoveredRow) }
        .modifier(PanelOptionShortcut(index: index))
        .accessibilityLabel(label)
        .accessibilityAddTraits(isTicked ? .isSelected : [])
    }

    /// The agent's own "Other": type an answer that isn't one of the options.
    @ViewBuilder
    private func otherRow(question: AgentQuestion, index: Int) -> some View {
        if typingOther {
            HStack(spacing: 10) {
                Image(systemName: "pencil")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.black.opacity(0.8))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.orange.opacity(0.85)))
                TextField(question.multiSelect ? "Add your own answer" : "Type your answer, then press Return",
                          text: $otherText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .focused($otherFocused)
                    .onSubmit {
                        guard !trimmedOther.isEmpty else { return }
                        if question.multiSelect {
                            answer(question: question, choices: ticked + [trimmedOther])
                        } else {
                            answer(question: question, choices: [trimmedOther])
                        }
                    }
                    .onExitCommand { typingOther = false; otherText = "" }
                    .accessibilityLabel("Your answer")
                if !question.multiSelect {
                    Button("Send") { answer(question: question, choices: [trimmedOther]) }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(trimmedOther.isEmpty ? .white.opacity(0.35) : .black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(trimmedOther.isEmpty ? Color.white.opacity(0.08) : Color.orange))
                        .disabled(trimmedOther.isEmpty)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10).stroke(Color.orange.opacity(0.6), lineWidth: 1)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07))))
        } else {
            Button {
                typingOther = true
                DispatchQueue.main.async { otherFocused = true }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.orange)
                        .frame(width: 24, height: 24)
                        .background(Circle().stroke(Color.orange.opacity(0.7), lineWidth: 1.5))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Other…")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.95))
                        Text("Type your own answer")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    shortcutHint(index)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(rowBackground(highlighted: hoveredRow == index))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hoveredRow = $0 ? index : (hoveredRow == index ? nil : hoveredRow) }
            .modifier(PanelOptionShortcut(index: index))
            .accessibilityLabel("Other — type your own answer")
        }
    }

    private func rowBadge(index: Int, multiSelect: Bool, ticked: Bool) -> some View {
        Group {
            if multiSelect {
                if ticked {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                }
            } else {
                Text("\(index + 1)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
            }
        }
        .foregroundStyle(.black.opacity(0.85))
        .frame(width: 24, height: 24)
        .background(
            multiSelect
                ? AnyShapeStyle(Color.orange.opacity(ticked ? 0.9 : 0.25))
                : AnyShapeStyle(Color.orange.opacity(0.85)),
            in: multiSelect ? AnyShape(RoundedRectangle(cornerRadius: 6)) : AnyShape(Circle())
        )
    }

    @ViewBuilder
    private func shortcutHint(_ index: Int) -> some View {
        if index < 9 {
            Text("⌥\(index + 1)")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.35))
        }
    }

    private func rowBackground(highlighted: Bool) -> some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(highlighted ? Color.orange.opacity(0.2) : Color.white.opacity(0.07))
    }

    private func toggle(_ label: String) {
        if let i = ticked.firstIndex(of: label) {
            ticked.remove(at: i)
        } else {
            ticked.append(label)
        }
    }

    private func answer(question: AgentQuestion, choices: [String]) {
        guard !choices.isEmpty else { return }
        selections[question.id] = choices
        ticked = []
        typingOther = false
        otherText = ""
        hoveredRow = nil
        if questionIndex + 1 < session.pendingQuestions.count {
            questionIndex += 1
        } else {
            store.answer(session, selections: selections)
            selections = [:]
            questionIndex = 0
        }
    }
}

/// ⌥1…⌥9 activate question options.
struct PanelOptionShortcut: ViewModifier {
    let index: Int

    func body(content: Content) -> some View {
        if index < 9, let scalar = Character("\(index + 1)").unicodeScalars.first {
            content.keyboardShortcut(KeyEquivalent(Character(scalar)), modifiers: .option)
        } else {
            content
        }
    }
}
