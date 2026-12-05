import AppKit
import SwiftUI

@Observable
class SessionStore {
    static let shared = SessionStore()

    var sessions: [TerminalSession] = []
    var activeSessionId: UUID?

    var activeSession: TerminalSession? {
        sessions.first { $0.id == activeSessionId }
    }

    private static let sessionsKey = "persistedSessions"
    private static let activeSessionKey = "activeSessionId"

    init() {
        restoreSessions()
    }

    // MARK: - Session Persistence

    private func restoreSessions() {
        guard let data = UserDefaults.standard.data(forKey: Self.sessionsKey),
              let persisted = try? JSONDecoder().decode([PersistedSession].self, from: data),
              !persisted.isEmpty else { return }
        sessions = persisted.map { TerminalSession(persisted: $0) }
        // Browser tabs only exist while the feature is switched on.
        if !Settings.bool(.browserTabsEnabled) {
            sessions.removeAll { $0.kind == .browser }
        }
        guard !sessions.isEmpty else { return }
        if let savedId = UserDefaults.standard.string(forKey: Self.activeSessionKey),
           let uuid = UUID(uuidString: savedId),
           sessions.contains(where: { $0.id == uuid }) {
            activeSessionId = uuid
        } else {
            activeSessionId = sessions.first?.id
        }
        for i in sessions.indices {
            sessions[i].hasStarted = true
            sessions[i].hasBeenSelected = true
        }
    }

    private func persistSessions() {
        let persisted = sessions.map {
            PersistedSession(id: $0.id, projectName: $0.projectName, projectPath: $0.projectPath,
                             workingDirectory: $0.workingDirectory, kind: $0.kind, url: $0.url)
        }
        if let data = try? JSONEncoder().encode(persisted) {
            UserDefaults.standard.set(data, forKey: Self.sessionsKey)
        }
        if let activeId = activeSessionId {
            UserDefaults.standard.set(activeId.uuidString, forKey: Self.activeSessionKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.activeSessionKey)
        }
    }

    func updateWorkingDirectory(_ id: UUID, directory: String) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        guard sessions[index].workingDirectory != directory else { return }
        sessions[index].workingDirectory = directory
        persistSessions()
    }

    func selectSession(_ id: UUID) {
        activeSessionId = id
        if let index = sessions.firstIndex(where: { $0.id == id }) {
            sessions[index].hasBeenSelected = true
            startSessionIfNeeded(id)
        }
        persistSessions()
    }

    func startSessionIfNeeded(_ id: UUID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        if !sessions[index].hasStarted {
            sessions[index].hasStarted = true
        }
    }

    func createQuickSession() {
        let existingNumbers = Set(sessions.compactMap { session -> Int? in
            let prefix = "Terminal "
            guard session.projectName.hasPrefix(prefix) else { return nil }
            return Int(session.projectName.dropFirst(prefix.count))
        })
        var next = 1
        while existingNumbers.contains(next) {
            next += 1
        }
        let session = TerminalSession(projectName: "Terminal \(next)", started: true)
        sessions.append(session)
        activeSessionId = session.id
        persistSessions()
    }

    /// A new browser tab (the start page unless a URL is given), made active.
    @discardableResult
    func createBrowserTab(url: URL? = nil) -> UUID {
        var session = TerminalSession(projectName: "New tab", started: true)
        session.kind = .browser
        session.url = (url ?? BrowserAddress.startPage).absoluteString
        sessions.append(session)
        activeSessionId = session.id
        persistSessions()
        return session.id
    }

    /// The page a browser tab shows changed: remember it and show its
    /// title (or host) on the tab.
    func updateBrowserPage(_ id: UUID, url: String?, title: String?) {
        guard let index = sessions.firstIndex(where: { $0.id == id }), sessions[index].kind == .browser else { return }
        let label = title.flatMap { $0.isEmpty ? nil : $0 }
            ?? url.flatMap { URL(string: $0)?.host }
            ?? sessions[index].projectName
        guard sessions[index].url != url || sessions[index].projectName != label else { return }
        sessions[index].url = url
        sessions[index].projectName = label
        persistSessions()
    }

    /// Settings → Browser switched off: close every browser tab.
    func removeBrowserTabs() {
        for session in sessions where session.kind == .browser {
            closeSession(session.id)
        }
    }

    func renameSession(_ id: UUID, to newName: String) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].projectName = newName
        persistSessions()
    }

    func updateTerminalStatus(_ id: UUID, status: TerminalStatus) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].terminalStatus = status
    }

    func restartSession(_ id: UUID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        TerminalManager.shared.destroyTerminal(for: id)
        sessions[index].terminalStatus = .idle
        sessions[index].generation += 1
    }

    func closeSession(_ id: UUID) {
        TerminalManager.shared.destroyTerminal(for: id)
        // Tabs are only closed from the UI, on the main thread.
        MainActor.assumeIsolated { BrowserManager.shared.destroy(id) }
        // Nothing reads a tab's log back, so it goes with the tab.
        try? FileManager.default.removeItem(atPath: AppDataCleanup.logPath(for: id))
        sessions.removeAll { $0.id == id }
        if activeSessionId == id {
            activeSessionId = sessions.first?.id
        }
        persistSessions()
    }
}
