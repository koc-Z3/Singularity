// Reconstructed for the NotchTabBar session layer (cba7b38): bridges the
// active TerminalSession to TerminalManager's cached HermesTerminalView,
// swapping the hosted terminal when the tab or generation changes.
// §37: the terminal's size is owned by TerminalContainerView, which only
// passes on real, settled sizes — every resize re-wraps the history and
// makes the program inside redraw, so transient ones lost the top of it.

import SwiftUI
import SwiftTerm

struct TerminalViewRepresentable: NSViewRepresentable {
    let sessionId: UUID
    let workingDirectory: String
    let generation: Int

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> TerminalContainerView {
        let container = TerminalContainerView(frame: .zero)
        attachTerminal(to: container, coordinator: context.coordinator)
        return container
    }

    func updateNSView(_ nsView: TerminalContainerView, context: Context) {
        attachTerminal(to: nsView, coordinator: context.coordinator)
    }

    private func attachTerminal(to container: TerminalContainerView, coordinator: Coordinator) {
        let key = AttachKey(sessionId: sessionId, generation: generation)
        let terminal = TerminalManager.shared.terminal(
            for: sessionId,
            workingDirectory: workingDirectory
        )

        let fontSize = CGFloat(Settings.int(.terminalFontSize))
        if abs(terminal.font.pointSize - fontSize) > 0.1 {
            terminal.font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        }

        // Sync textBrightness. Setting nativeForegroundColor re-renders the
        // whole buffer, so only touch it when the value actually changed.
        let targetWhite = TerminalManager.terminalForegroundWhite
        let currentWhite = terminal.nativeForegroundColor
            .usingColorSpace(.genericGray)?.whiteComponent ?? -1
        if abs(currentWhite - targetWhite) > 0.005 {
            terminal.nativeForegroundColor = NSColor(white: targetWhite, alpha: 1.0)
        }

        guard coordinator.attachedKey != key || terminal.superview !== container else { return }
        coordinator.attachedKey = key

        // §37: never set the terminal's frame here — the new container is
        // still 0 × 0 (that gave a 2-column resize); the container applies
        // its size once layout has settled.
        container.host(terminal)

        DispatchQueue.main.async {
            terminal.window?.makeFirstResponder(terminal)
        }
    }

    struct AttachKey: Equatable {
        let sessionId: UUID
        let generation: Int
    }

    final class Coordinator {
        var attachedKey: AttachKey?
    }
}

/// §37: hosts the terminal and owns its frame. A size reaches the terminal
/// only when it is real (at least ~20 columns × 5 rows) and has stayed the
/// same for a moment, so a new container's 0 × 0 start, the notch's open /
/// close animation and brief layout passes never resize it. Re-expanding the
/// notch at the same size then doesn't resize the terminal at all.
final class TerminalContainerView: NSView {
    static let settleDelay: TimeInterval = 0.12
    static let minimumSize = CGSize(width: 160, height: 60)

    private weak var terminal: NSView?
    private var pendingApply: DispatchWorkItem?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true   // a briefly larger terminal stays inside
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    /// Show `terminal` here without touching its size.
    func host(_ terminal: NSView) {
        subviews.filter { $0 !== terminal }.forEach { $0.removeFromSuperview() }
        self.terminal = terminal
        terminal.autoresizingMask = []
        if terminal.superview !== self { addSubview(terminal) }
        terminal.setFrameOrigin(.zero)
        scheduleApply()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        scheduleApply()
    }

    override func layout() {
        super.layout()
        scheduleApply()
    }

    private func scheduleApply() {
        pendingApply?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.applySize() }
        pendingApply = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay, execute: work)
    }

    private func applySize() {
        guard let terminal, terminal.superview === self else { return }
        let size = bounds.size
        guard size.width >= Self.minimumSize.width, size.height >= Self.minimumSize.height else { return }
        if terminal.frame.size != size {
            terminal.frame = NSRect(origin: .zero, size: size)
        } else if terminal.frame.origin != .zero {
            terminal.setFrameOrigin(.zero)
        }
    }
}
