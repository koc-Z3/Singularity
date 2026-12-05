import AppKit
import SwiftTerm

class TerminalManager: NSObject, LocalProcessTerminalViewDelegate {
    static let shared = TerminalManager()

    private var terminals: [UUID: LocalProcessTerminalView] = [:]
    private var lastCommands: [UUID: String] = [:]
    private var lastOutputTime: [UUID: Date] = [:]
    private var idleCheckTimer: Timer?

    private let agentCommands: Set<String> = [
        "claude", "opencode", "codex", "hermes", "openclaw", "aider"
    ]
    private let idleThreshold: TimeInterval = 1.5
    /// Plain waiting (no permission prompt matched) needs a much longer
    /// quiet period: generation regularly pauses past 1.5 s while the
    /// model thinks, and flapping working↔waiting made the collapsed
    /// notch flicker (round-2 task 5). Permission prompts keep the fast
    /// `idleThreshold` path.
    private let waitingIdleThreshold: TimeInterval = 5.0

    override init() {
        super.init()
        startIdleMonitoring()
    }

    func terminal(for sessionId: UUID, workingDirectory: String) -> LocalProcessTerminalView {
        if let existing = terminals[sessionId] {
            return existing
        }

        let logURL = URL(fileURLWithPath: sessionLogPath(for: sessionId))
        let terminal = HermesTerminalView(frame: NSRect(x: 0, y: 0, width: 720, height: 460), logURL: logURL)
        terminal.sessionId = sessionId
        terminal.processDelegate = self

        terminal.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        terminal.nativeBackgroundColor = NSColor.black
        terminal.nativeForegroundColor = NSColor(white: Self.terminalForegroundWhite, alpha: 1.0)

        // SwiftTerm defaults to a 500-line scrollback, silently pruning
        // older output (the "can only scroll up a little" bug). Restore
        // the 10k history the pre-cba7b38 terminal had.
        terminal.getTerminal().changeScrollback(10_000)

        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let environment = buildEnvironment(tabId: sessionId)

        terminal.startProcess(
            executable: shell,
            args: ["--login"],
            environment: environment,
            execName: "-" + (shell as NSString).lastPathComponent
        )

        let escapedDir = shellEscape(workingDirectory)
        terminal.send(txt: "cd \(escapedDir) && clear\r")

        terminals[sessionId] = terminal
        lastOutputTime[sessionId] = Date()
        return terminal
    }

    // MARK: - LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        // §37: every resize re-wraps the history and makes the program
        // redraw; logged because that is how lost history was traced.
        AppLogger.trace("terminal: resized to \(newCols)×\(newRows)", category: AppLogger.ui)
    }

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let dir = directory,
              let terminal = source as? HermesTerminalView,
              let sessionId = terminal.sessionId else { return }
        DispatchQueue.main.async {
            SessionStore.shared.updateWorkingDirectory(sessionId, directory: dir)
        }
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        // Shell died on its own (`exit`, crash): stop tracking so the idle
        // classifier can't keep pulsing a dead terminal.
        guard let terminal = source as? HermesTerminalView,
              let sessionId = terminal.sessionId,
              terminals[sessionId] != nil else { return }
        lastCommands.removeValue(forKey: sessionId)
        DispatchQueue.main.async {
            SessionStore.shared.updateTerminalStatus(sessionId, status: .idle)
        }
    }

    func sendText(_ text: String, to sessionId: UUID) {
        guard let terminal = terminals[sessionId] else { return }
        terminal.send(txt: text)
        // Only an Enter-terminated send is a submitted command; bare text
        // must not flip the session to .working.
        if text.hasSuffix("\r") || text.hasSuffix("\n") {
            noteSubmittedLine(text, for: sessionId)
        }
    }

    /// Record an Enter-submitted line, whether typed on the keyboard
    /// (`HermesTerminalView.keyDown`) or sent programmatically (`sendText`).
    ///
    /// The last agent command is sticky: lines typed *into* a running agent
    /// (prompts, y/n answers) must not clobber it, or attention tracking
    /// would die the moment the user talks to the agent. Bare exit-style
    /// lines clear it.
    func noteSubmittedLine(_ line: String, for sessionId: UUID) {
        guard terminals[sessionId] != nil else { return }
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = trimmed.components(separatedBy: .whitespaces).first ?? ""

        if agentCommands.contains(first) {
            lastCommands[sessionId] = first
        } else if ["exit", "quit", "/exit", "/quit"].contains(trimmed) {
            lastCommands.removeValue(forKey: sessionId)
        }

        guard !trimmed.isEmpty,
              let command = lastCommands[sessionId],
              agentCommands.contains(command) else { return }
        lastOutputTime[sessionId] = Date()
        DispatchQueue.main.async {
            SessionStore.shared.updateTerminalStatus(sessionId, status: .working)
        }
    }

    /// Called on the main queue from `HermesTerminalView.dataReceived` for
    /// every output chunk. Cheap by design: no dispatch unless a waiting
    /// status actually needs demoting (heavy output like `cat` of a large
    /// file would otherwise flood the main queue with no-op blocks).
    func recordOutput(for sessionId: UUID) {
        guard terminals[sessionId] != nil else { return }
        lastOutputTime[sessionId] = Date()

        let current = SessionStore.shared.sessions
            .first { $0.id == sessionId }?.terminalStatus ?? .idle
        if current == .waitingForInput || current == .permissionRequired {
            DispatchQueue.main.async {
                SessionStore.shared.updateTerminalStatus(sessionId, status: .working)
            }
        }
    }

    func destroyTerminal(for sessionId: UUID) {
        if let terminal = terminals.removeValue(forKey: sessionId) {
            terminateShell(of: terminal)
            terminal.removeFromSuperview()
        }
        lastCommands.removeValue(forKey: sessionId)
        lastOutputTime.removeValue(forKey: sessionId)
    }

    /// Kill every live shell. Called from `applicationWillTerminate`:
    /// SwiftTerm's `LocalProcess` does NOT kill the child on deinit (its
    /// WNOHANG `waitpid` only reaps already-dead children), so quitting
    /// would otherwise orphan one shell per tab.
    func terminateAllProcesses() {
        for terminal in terminals.values {
            terminateShell(of: terminal)
        }
        terminals.removeAll()
        lastCommands.removeAll()
        lastOutputTime.removeAll()
    }

    /// SIGHUP the shell behind a terminal view — what a closing terminal
    /// emulator does. SIGTERM (SwiftTerm's own `terminate()`) is ignored
    /// by interactive zsh; SIGHUP makes it exit and propagate HUP to its
    /// jobs. `process` is public in SwiftTerm (pinned to 1.13.0), so no
    /// reflection is needed.
    private func terminateShell(of terminal: LocalProcessTerminalView) {
        guard let process = terminal.process else {
            AppLogger.error("terminateShell: terminal has no LocalProcess; shell may leak")
            return
        }
        if process.running, process.shellPid > 0 {
            kill(process.shellPid, SIGHUP)
        }
    }

    // MARK: - Idle monitoring

    private func startIdleMonitoring() {
        idleCheckTimer?.invalidate()
        idleCheckTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkIdleSessions()
            }
        }
    }

    private func checkIdleSessions() {
        let now = Date()
        for (sessionId, lastTime) in lastOutputTime {
            guard let command = lastCommands[sessionId] else { continue }
            guard agentCommands.contains(command) else { continue }

            let idleDuration = now.timeIntervalSince(lastTime)
            guard idleDuration >= idleThreshold else { continue }

            let newStatus = classifyWaitingState(for: sessionId)
            // Weak signal: generic idle only counts as "waiting" after a
            // long quiet spell, or generation pauses flap the status.
            if newStatus == .waitingForInput, idleDuration < waitingIdleThreshold {
                continue
            }
            let current = SessionStore.shared.sessions
                .first { $0.id == sessionId }?.terminalStatus ?? .idle
            if newStatus != current {
                SessionStore.shared.updateTerminalStatus(sessionId, status: newStatus)
            }
        }
    }

    private func classifyWaitingState(for sessionId: UUID) -> TerminalStatus {
        guard let terminal = terminals[sessionId] as? HermesTerminalView else { return .idle }
        let cleaned = stripAnsiCodes(terminal.getRecentOutput())
        // Only the tail can describe the *current* prompt; matching the
        // whole 8 KB buffer keeps flagging prompts answered long ago.
        let tail = String(cleaned.suffix(600))

        if matchesPermissionPrompt(tail) {
            return .permissionRequired
        }
        return .waitingForInput
    }

    private func stripAnsiCodes(_ text: String) -> String {
        text.replacingOccurrences(
            of: "\u{1B}\\[[0-9;]*[a-zA-Z]",
            with: "",
            options: .regularExpression
        ).replacingOccurrences(
            of: "\u{1B}\\][^\u{07}]*\u{07}",
            with: "",
            options: .regularExpression
        )
    }

    private func matchesPermissionPrompt(_ text: String) -> Bool {
        let patterns = [
            "(?i)\\[y/n\\]",
            "(?i)\\(y/n\\)",
            "(?i)\\[yes/no\\]",
            "(?i)\\[Y/n\\]",
            "(?i)\\[y/N\\]",
            "(?i)yes\\s*/\\s*no",
            "(?i)approve\\s+(this|the|tool)",
            "(?i)allow\\s+(this|the|tool|command|action)",
            "(?i)permission\\s+(required|needed|denied)",
            "(?i)needs?\\s+your\\s+permission",
            "(?i)do you want to (proceed|continue|run|allow)",
            "(?i)esc to cancel",
            "(?i)1\\.\\s*yes\\s+2\\.\\s*no"
        ]
        for pattern in patterns {
            if text.range(of: pattern, options: .regularExpression) != nil {
                return true
            }
        }
        return false
    }

    // MARK: - Helpers

    /// Terminal foreground white level: 0.9 at full text brightness,
    /// scaled down by the `textBrightness` setting (10–100).
    static var terminalForegroundWhite: CGFloat {
        0.9 * CGFloat(Settings.int(.textBrightness)) / 100.0
    }

    private func sessionLogPath(for sessionId: UUID) -> String {
        try? FileManager.default.createDirectory(atPath: AppDataCleanup.sessionsDir, withIntermediateDirectories: true)
        return AppDataCleanup.logPath(for: sessionId)
    }

    private func buildEnvironment(tabId: UUID) -> [String] {
        var env = ProcessInfo.processInfo.environment
        // Agents and their hooks inherit this, so the bridge can say which
        // notch tab an agent runs in (jump-to-terminal for our own tabs).
        env["SINGULARITY_TAB_ID"] = tabId.uuidString
        env["TERM"] = "xterm-256color"
        env["LANG"] = env["LANG"] ?? "en_US.UTF-8"
        return env.map { "\($0.key)=\($0.value)" }
    }

    private func shellEscape(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}