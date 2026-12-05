// Singularity-specific: ported from boring.notch patterns (window sizing +
// status-driven frame adjustment).
// (GPL-3.0, https://github.com/TheBoredTeam/boring.notch).
// Original copyright retained per GPL-3.0 terms.

import AppKit
import Combine

class NotchWindowController: NSWindowController {
    let viewModel: NotchViewModel
    private var hostingController: NotchViewController!
    private var cancellables = Set<AnyCancellable>()

    init(
        screen: NSScreen,
        viewModel: NotchViewModel
    ) {
        self.viewModel = viewModel

        let notchWindow = NotchWindow(
            contentRect: NSRect(origin: .zero, size: windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        super.init(window: notchWindow)

        let hostingController = NotchViewController(viewModel: viewModel)
        self.hostingController = hostingController
        notchWindow.contentViewController = hostingController
        hostingController.view.frame = NSRect(origin: .zero, size: windowSize)
        notchWindow.setFrame(NSRect(origin: .zero, size: windowSize), display: true, animate: false)
        notchWindow.contentMinSize = windowSize
        notchWindow.contentMaxSize = windowSize

        positionWindow(notchWindow, on: screen, alpha: 0)

        AppLogger.info(
            "Notch window created: window=\(windowSize) closed=\(viewModel.closedNotchSize) open=\(openNotchSize)",
            category: AppLogger.ui
        )

        viewModel.$notchState
            .receive(on: DispatchQueue.main)
            .sink { [weak viewModel, weak notchWindow] newState in
                guard let viewModel else { return }
                viewModel.objectWillChange.send()
                switch newState {
                case .open:
                    notchWindow?.makeKey()
                case .closed:
                    notchWindow?.resignKey()
                }
            }
            .store(in: &cancellables)

        // Debounced: UserDefaults.didChangeNotification fires on every
        // keystroke in the settings TextFields; resizing immediately would
        // thrash the window through clamped intermediate values ("7" → 300)
        // while the user is still typing "700".
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .debounce(for: .milliseconds(400), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyWindowSizeIfChanged()
            }
            .store(in: &cancellables)
    }

    private func applyWindowSizeIfChanged() {
        guard let window else { return }
        let target = windowSize
        guard window.frame.size != target else { return }

        window.contentMinSize = target
        window.contentMaxSize = target

        let screen = window.screen ?? NSScreen.builtin ?? NSScreen.main
        guard let screenFrame = screen?.frame else { return }
        let origin = NSPoint(
            x: screenFrame.origin.x + (screenFrame.width / 2) - target.width / 2,
            y: screenFrame.origin.y + screenFrame.height - target.height
        )
        window.setFrame(NSRect(origin: origin, size: target), display: true, animate: false)
        viewModel.refreshGeometry()

        AppLogger.info(
            "Notch window resized: window=\(target) closed=\(viewModel.closedNotchSize)",
            category: AppLogger.ui
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func positionWindow(_ window: NSWindow, on screen: NSScreen, alpha: CGFloat) {
        window.alphaValue = alpha
        let screenFrame = screen.frame
        window.setFrameOrigin(
            NSPoint(
                x: screenFrame.origin.x + (screenFrame.width / 2) - window.frame.width / 2,
                y: screenFrame.origin.y + screenFrame.height - window.frame.height
            )
        )
        window.alphaValue = 1
        if !window.isVisible {
            window.orderFront(nil)
        }
    }
}
