// TopBarStore.swift
// Singularity-specific: the saved top-bar layout (PLAN.md §27) — which items
// show, on which side of the camera, in what order. Rules (room, moves)
// are in TopBarLayout.swift. The old per-item on/off settings are kept in
// step, because other code (monitors, closed-notch music) reads them.

import Combine
import Foundation

@MainActor
final class TopBarStore: ObservableObject {
    static let shared = TopBarStore()

    @Published private(set) var layout: TopBarLayout

    private init() {
        let saved = UserDefaults.standard.string(forKey: SettingsKey.topBarLayout.rawValue)
        layout = saved.flatMap(TopBarLayout.decode) ?? TopBarLayout.migrated(
            media: Settings.bool(.topBarMedia),
            calendar: Settings.bool(.topBarCalendar),
            battery: Settings.bool(.topBarBattery))
    }

    /// Room each side of the camera for the current open notch.
    static func room(_ side: TopBarSide, closedWidth: CGFloat) -> CGFloat {
        TopBarLayout.roomOn(side, openWidth: openNotchSize.width, closedWidth: closedWidth)
    }

    func canEnable(_ item: TopBarItem, on side: TopBarSide, closedWidth: CGFloat) -> Bool {
        layout.canEnable(item, on: side, room: Self.room(side, closedWidth: closedWidth))
    }

    @discardableResult
    func enable(_ item: TopBarItem, on side: TopBarSide, closedWidth: CGFloat) -> Bool {
        guard let next = layout.enabling(item, on: side, room: Self.room(side, closedWidth: closedWidth)) else { return false }
        save(next)
        return true
    }

    func disable(_ item: TopBarItem) { save(layout.disabling(item)) }

    @discardableResult
    func move(_ item: TopBarItem, to side: TopBarSide, index: Int, closedWidth: CGFloat) -> Bool {
        guard let next = layout.moving(item, to: side, index: index,
                                       room: Self.room(side, closedWidth: closedWidth)) else { return false }
        save(next)
        return true
    }

    /// The notch got narrower (Display settings, another screen): drop what
    /// no longer fits from the end of each side.
    func fit(closedWidth: CGFloat) {
        let next = layout.fitted(left: Self.room(.left, closedWidth: closedWidth),
                                 right: Self.room(.right, closedWidth: closedWidth))
        if next != layout { save(next) }
    }

    private func save(_ next: TopBarLayout) {
        layout = next
        UserDefaults.standard.set(next.encoded(), forKey: SettingsKey.topBarLayout.rawValue)
        Settings.setBool(next.isOn(.media), for: .topBarMedia)
        Settings.setBool(next.isOn(.calendar), for: .topBarCalendar)
        Settings.setBool(next.isOn(.battery), for: .topBarBattery)
        TopBarWidgets.applySettings()
    }
}
