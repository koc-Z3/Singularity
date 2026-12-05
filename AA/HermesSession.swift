import Foundation

public enum HermesSessionError: Error {
    case noActiveSession
    case terminalUnavailable
}

public final class HermesSession {
    public static let shared = HermesSession()

    private init() {}

    /// Send a line of text to the active terminal.  Appends "\n" so the
    /// shell treats it as Enter.  Throws if no session is active or the
    /// terminal for that session hasn't been created yet.
    public func send(text: String) throws {
        guard let sessionId = SessionStore.shared.activeSessionId else {
            throw HermesSessionError.noActiveSession
        }
        _ = TerminalManager.shared.terminal(
            for: sessionId,
            workingDirectory: SessionStore.shared.activeSession?.workingDirectory ?? NSHomeDirectory()
        )
        TerminalManager.shared.sendText(text + "\n", to: sessionId)
    }
}
