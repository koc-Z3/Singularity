// Singularity-specific: vendored from ping-island (Apache-2.0, https://github.com/erha19/ping-island)
// Original copyright retained per Apache-2.0 §4.
// Modification for slice 6b step 2: minimal compile-only stub.
//   - Strip AppLocalizedRootView wrapper (we have no localization)
//   - Strip SessionMonitor dep (not needed in 6b)
//   - Use placeholder NotchView (added in step 7)

import AppKit
import SwiftUI

class PassThroughHostingView<Content: View>: NSHostingView<Content> {
    var hitTestRect: () -> CGRect = { .zero }

    override var isOpaque: Bool { true }

    required init(rootView: Content) {
        super.init(rootView: rootView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard hitTestRect().contains(point) else {
            return nil
        }
        return super.hitTest(point)
    }
}

class NotchViewController: NSViewController {
    private let viewModel: NotchViewModel
    private var hostingView: PassThroughHostingView<NotchView>!

    init(viewModel: NotchViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        hostingView = PassThroughHostingView(
            rootView: NotchView(viewModel: viewModel)
        )
        hostingView.hitTestRect = { [weak hostingView] in
            hostingView?.bounds ?? .zero
        }
        hostingView.autoresizingMask = [.width, .height]
        self.view = hostingView
    }
}
