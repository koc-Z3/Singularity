// ScreenSignature.swift
// Singularity-specific: a comparable fingerprint of the connected screens,
// used to decide whether a display change needs a notch geometry refresh.
// Foundation-only so SingularityHooksTest can cover it.

import CoreGraphics
import Foundation

enum ScreenSignature {
    /// One "uuid|x,y,w,h" entry per screen, sorted. A sorted array rather
    /// than a Set so two identical entries (mirrored screens without a
    /// UUID) still count twice, and plain strings because CGRect is only
    /// Hashable from macOS 15.
    static func make(_ screens: [(uuid: String?, frame: CGRect)]) -> [String] {
        screens.map { screen in
            let f = screen.frame
            return "\(screen.uuid ?? "?")|\(f.origin.x),\(f.origin.y),\(f.size.width),\(f.size.height)"
        }.sorted()
    }
}
