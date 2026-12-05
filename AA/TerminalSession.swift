import Foundation

enum TerminalStatus: Equatable {
    case idle
    case working
    case waitingForInput
    case permissionRequired
    case interrupted
    case taskCompleted
}

/// What a notch tab shows. Browser tabs exist only while Settings →
/// Browser is on (PLAN.md §7b).
enum TabKind: String, Codable {
    case terminal
    case browser
}

struct TerminalSession: Identifiable {
    let id: UUID
    var kind: TabKind = .terminal
    /// Browser tabs: the page last shown, restored on relaunch.
    var url: String?
    var projectName: String
    var projectPath: String?
    var workingDirectory: String
    var hasStarted: Bool
    var terminalStatus: TerminalStatus
    var generation: Int
    var hasBeenSelected: Bool
    let createdAt: Date

    init(projectName: String, projectPath: String? = nil, workingDirectory: String? = nil, started: Bool = false) {
        self.id = UUID()
        self.projectName = projectName
        self.projectPath = projectPath
        self.workingDirectory = workingDirectory ?? projectPath ?? NSHomeDirectory()
        self.hasStarted = started
        self.terminalStatus = .idle
        self.generation = 0
        self.hasBeenSelected = started
        self.createdAt = Date()
    }

    init(persisted: PersistedSession) {
        self.id = persisted.id
        self.projectName = persisted.projectName
        self.projectPath = persisted.projectPath
        self.workingDirectory = persisted.workingDirectory
        self.hasStarted = false
        self.terminalStatus = .idle
        self.generation = 0
        self.hasBeenSelected = false
        self.createdAt = Date()
        self.kind = persisted.kind ?? .terminal
        self.url = persisted.url
    }
}

struct PersistedSession: Codable {
    let id: UUID
    let projectName: String
    let projectPath: String?
    let workingDirectory: String
    /// Optional so tabs saved by older builds still load (as terminals).
    var kind: TabKind? = nil
    var url: String? = nil
}
