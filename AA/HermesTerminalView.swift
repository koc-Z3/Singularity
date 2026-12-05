import AppKit
import SwiftTerm

/// Singularity-specific thin wrapper around `LocalProcessTerminalView`.
///
/// Mirrors Notchy's `ClickThroughTerminalView` pattern: subclass the
/// terminal, override `dataReceived(slice:)` to add a side effect (log
/// writing), then call `super` to let SwiftTerm feed the slice into
/// the emulator.
///
/// Each tab gets its own `HermesTerminalView` instance, identified by
/// `sessionId`.  The view is created by `TerminalManager` and cached in
/// its `terminals` dict so it survives view teardown (tab switches,
/// notch close/reopen).
final class HermesTerminalView: LocalProcessTerminalView {
    var sessionId: UUID?
    private let logURL: URL
    private var logHandle: FileHandle?
    private var recentOutput = Data()
    private var typedLine = ""
    private static let recentBufferSize = 8192

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - Keyboard command sniffing (attention tracking)
    //
    // `TerminalManager` only learns about commands sent programmatically
    // (`sendText`); commands typed on the keyboard — the main usage path —
    // would be invisible to attention tracking. Sniff line submissions
    // via a local event monitor (SwiftTerm's `keyDown` is public but not
    // open, so it cannot be overridden). Best-effort: shell line editing
    // (arrows, tab completion) is not modelled; hooks replace this
    // heuristic with real events.

    private var keyMonitor: Any?

    private func installKeySniffer() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if let self, self.window?.firstResponder === self {
                self.sniffKeystroke(event)
            }
            return event
        }
    }

    private func sniffKeystroke(_ event: NSEvent) {
        guard let sessionId,
              let characters = event.characters, !characters.isEmpty,
              !event.modifierFlags.contains(.command) else { return }

        for scalar in characters.unicodeScalars {
            switch scalar.value {
            case 0x0d, 0x0a: // Return: line submitted
                TerminalManager.shared.noteSubmittedLine(typedLine, for: sessionId)
                typedLine = ""
            case 0x7f, 0x08: // Backspace
                if !typedLine.isEmpty { typedLine.removeLast() }
            case 0x03, 0x15, 0x1b: // Ctrl+C, Ctrl+U, Esc: line abandoned
                typedLine = ""
            case let value where value >= 0x20 && value < 0xF700: // printable
                typedLine.append(Character(scalar))
            default:
                break
            }
        }
    }

    init(frame: CGRect, logURL: URL) {
        self.logURL = logURL
        super.init(frame: frame)

        let parent = logURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(
            at: parent,
            withIntermediateDirectories: true
        )
        // FileHandle(forWritingTo:) throws for a nonexistent file, and a
        // fresh session UUID means the log never exists on first open.
        if !FileManager.default.fileExists(atPath: logURL.path) {
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            self.logHandle = handle
        }

        registerForDraggedTypes([.fileURL])
        installKeySniffer()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        try? logHandle?.close()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        return .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let items = sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] else {
            return false
        }
        let paths = items.map {
            "'" + $0.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }.joined(separator: " ")
        send(txt: paths)
        return true
    }

    override func dataReceived(slice: ArraySlice<UInt8>) {
        if let handle = logHandle {
            try? handle.write(contentsOf: Data(slice))
        }
        super.dataReceived(slice: slice)

        recentOutput.append(contentsOf: slice)
        if recentOutput.count > Self.recentBufferSize {
            recentOutput.removeFirst(recentOutput.count - Self.recentBufferSize)
        }

        if let sessionId = sessionId {
            TerminalManager.shared.recordOutput(for: sessionId)
        }
    }

    func getRecentOutput() -> String {
        String(data: recentOutput, encoding: .utf8) ?? ""
    }
}
