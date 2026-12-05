// ScreenChoice.swift
// Singularity-specific: which screen the notch belongs on (PLAN.md §22).
// Foundation + CoreGraphics only so SingularityHooksTest can cover it.

import Foundation
import CoreGraphics

/// One screen as the notch needs to know it.
struct ScreenInfo: Equatable {
    let uuid: String
    let name: String         // NSScreen.localizedName
    let frame: CGRect        // AppKit global coordinates (bottom-left origin)
    let isBuiltin: Bool
    let isMain: Bool         // the screen with the menu bar (NSScreen.screens.first)
}

/// Where the notch should live.
enum NotchScreenMode: Equatable {
    case builtin, main, followPointer
    case display(String)     // a display the user picked, by UUID

    /// Settings storage: "builtin", "main", "followPointer", "display:<uuid>".
    var storage: String {
        switch self {
        case .builtin: return "builtin"
        case .main: return "main"
        case .followPointer: return "followPointer"
        case .display(let uuid): return "display:\(uuid)"
        }
    }

    /// Unknown or empty → nil (callers use .builtin).
    init?(storage: String) {
        switch storage {
        case "builtin":
            self = .builtin
        case "main":
            self = .main
        case "followPointer":
            self = .followPointer
        default:
            guard storage.hasPrefix("display:") else { return nil }
            let uuid = String(storage.dropFirst("display:".count))
            guard !uuid.isEmpty else { return nil }
            self = .display(uuid)
        }
    }
}

enum ScreenChoice {
    /// The screen the notch belongs on.
    /// - builtin: the built-in screen; if there is none (lid closed), the main screen;
    ///   if none is marked main, the first screen.
    /// - main: the main screen; else the first.
    /// - display(uuid): that screen if connected; else the builtin rule.
    /// - followPointer: the screen whose frame contains `pointer` (use a frame
    ///   enlarged by 1 pt so the top/right edges count); if none, `current` when it is
    ///   still among `screens`, else the builtin rule.
    /// nil only when `screens` is empty.
    static func target(mode: NotchScreenMode, screens: [ScreenInfo],
                       pointer: CGPoint, current: String?) -> String? {
        guard !screens.isEmpty else { return nil }
        switch mode {
        case .builtin:
            return builtinTarget(screens)
        case .main:
            return (screens.first(where: { $0.isMain }) ?? screens[0]).uuid
        case .display(let uuid):
            if let screen = screens.first(where: { $0.uuid == uuid }) {
                return screen.uuid
            }
            return builtinTarget(screens)
        case .followPointer:
            let hit = screens.first {
                $0.frame.insetBy(dx: -1, dy: -1).contains(pointer)
            }
            if let hit { return hit.uuid }
            if let current, let screen = screens.first(where: { $0.uuid == current }) {
                return screen.uuid
            }
            return builtinTarget(screens)
        }
    }

    private static func builtinTarget(_ screens: [ScreenInfo]) -> String {
        if let builtin = screens.first(where: { $0.isBuiltin }) { return builtin.uuid }
        if let main = screens.first(where: { $0.isMain }) { return main.uuid }
        return screens[0].uuid
    }
}

extension ScreenChoice {
    /// The closed pill on a screen without a camera notch: height = `menuBarHeight`
    /// (at least 24), width = height × reference.width ÷ reference.height, rounded to whole
    /// points. `reference` nil or with zero height → 185 × 32.
    static func pretendNotchSize(menuBarHeight: CGFloat, reference: CGSize?) -> CGSize {
        let height = max(menuBarHeight, 24)
        let ratio: CGSize
        if let reference, reference.height > 0 {
            ratio = reference
        } else {
            ratio = CGSize(width: 185, height: 32)
        }
        let width = (height * ratio.width / ratio.height).rounded()
        return CGSize(width: width, height: height)
    }
}

struct ScreenFollower {
    static let dwell: TimeInterval = 0.4
    private(set) var candidate: String?
    private(set) var since: Date?

    /// Feed the latest target. Returns the uuid to move to once the same target, different
    /// from `current`, has held for `dwell`; nil otherwise. A target equal to `current`
    /// clears the candidate. Returns each move once (after returning, `candidate` clears).
    mutating func update(target: String?, current: String?, now: Date) -> String? {
        guard let target, target != current else {
            candidate = nil
            since = nil
            return nil
        }
        if candidate != target {
            candidate = target
            since = now
            return nil
        }
        guard let since else {
            self.since = now
            return nil
        }
        guard now.timeIntervalSince(since) >= Self.dwell else { return nil }
        candidate = nil
        self.since = nil
        return target
    }
}
