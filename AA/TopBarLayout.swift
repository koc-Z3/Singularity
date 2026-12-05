// TopBarLayout.swift
// Singularity-specific: customisable top bar layout (PLAN.md §27 Run K).
// Foundation + CoreGraphics only so SingularityHooksTest can cover it.

import Foundation
import CoreGraphics

enum TopBarItem: String, CaseIterable {
    case media, weather, calendar, usage, battery

    var title: String {
        switch self {
        case .media: return "Now playing"
        case .weather: return "Weather"
        case .calendar: return "Next event"
        case .usage: return "AI usage"
        case .battery: return "Battery"
        }
    }

    var budget: CGFloat {
        switch self {
        case .media: return 110
        case .weather: return 50
        case .calendar: return 100
        case .usage: return 64
        case .battery: return 30
        }
    }
}

enum TopBarSide: String, CaseIterable, Equatable {
    case left, right
}

struct TopBarLayout: Equatable {
    var left: [TopBarItem]
    var right: [TopBarItem]

    static let spacing: CGFloat = 6   // §32 (was 8)
    static let standard = TopBarLayout(left: [.media], right: [.calendar, .battery])

    func items(_ side: TopBarSide) -> [TopBarItem] {
        switch side {
        case .left: return left
        case .right: return right
        }
    }

    func side(of item: TopBarItem) -> TopBarSide? {
        if left.contains(item) { return .left }
        if right.contains(item) { return .right }
        return nil
    }

    func isOn(_ item: TopBarItem) -> Bool {
        side(of: item) != nil
    }

    func used(_ side: TopBarSide) -> CGFloat {
        let arr = self.items(side)
        guard !arr.isEmpty else { return 0 }
        return arr.reduce(CGFloat(0)) { $0 + $1.budget } + CGFloat(arr.count) * Self.spacing
    }

    static func room(openWidth: CGFloat, closedWidth: CGFloat) -> (left: CGFloat, right: CGFloat) {
        // §32: the header spans the open width minus 23 pt each side (19 pt
        // corner inset + 4 pt padding); the camera gap is the closed width
        // + 12; "Singularity" takes 66, the gear 30.
        let half = (openWidth - 46 - (closedWidth + 12)) / 2
        let l = floor(half - 66)
        let r = floor(half - 30)
        return (max(0, l), max(0, r))
    }

    static func roomOn(_ side: TopBarSide, openWidth: CGFloat, closedWidth: CGFloat) -> CGFloat {
        let r = room(openWidth: openWidth, closedWidth: closedWidth)
        return side == .left ? r.left : r.right
    }

    func enabling(_ item: TopBarItem, on side: TopBarSide, room: CGFloat) -> TopBarLayout? {
        guard self.side(of: item) == nil else { return nil }
        let currentUsed = self.used(side)
        if currentUsed + item.budget + Self.spacing > room { return nil }
        var copy = self
        switch side {
        case .left: copy.left.append(item)
        case .right: copy.right.append(item)
        }
        return copy
    }

    func canEnable(_ item: TopBarItem, on side: TopBarSide, room: CGFloat) -> Bool {
        enabling(item, on: side, room: room) != nil
    }

    func disabling(_ item: TopBarItem) -> TopBarLayout {
        var copy = self
        copy.left.removeAll { $0 == item }
        copy.right.removeAll { $0 == item }
        return copy
    }

    func moving(_ item: TopBarItem, to side: TopBarSide, index: Int, room: CGFloat) -> TopBarLayout? {
        guard self.side(of: item) != nil else { return nil }
        let currentSide = self.side(of: item)!
        // target side's items after removal (if different side, unchanged)
        let targetItems: [TopBarItem]
        if side == currentSide {
            var arr = self.items(side)
            arr.removeAll { $0 == item }
            targetItems = arr
        } else {
            targetItems = self.items(side)
        }
        if side != currentSide {
            let targetUsed = targetItems.isEmpty ? CGFloat(0) :
                targetItems.reduce(CGFloat(0)) { $0 + $1.budget } + CGFloat(targetItems.count) * Self.spacing
            if targetUsed + item.budget + Self.spacing > room { return nil }
        }
        var newLeft = left
        var newRight = right
        newLeft.removeAll { $0 == item }
        newRight.removeAll { $0 == item }
        let count = (side == .left) ? newLeft.count : newRight.count
        let clamped = min(max(index, 0), count)
        if side == .left {
            newLeft.insert(item, at: clamped)
        } else {
            newRight.insert(item, at: clamped)
        }
        return TopBarLayout(left: newLeft, right: newRight)
    }

    static func dropIndex(x: CGFloat, midXs: [CGFloat]) -> Int {
        midXs.filter { $0 < x }.count
    }

    static func dropSide(x: CGFloat, gapMidX: CGFloat) -> TopBarSide {
        x < gapMidX ? .left : .right
    }

    func fitted(left leftRoom: CGFloat, right rightRoom: CGFloat) -> TopBarLayout {
        var copy = self
        while !copy.left.isEmpty && copy.used(.left) > leftRoom {
            copy.left.removeLast()
        }
        while !copy.right.isEmpty && copy.used(.right) > rightRoom {
            copy.right.removeLast()
        }
        return copy
    }

    static func migrated(media: Bool, calendar: Bool, battery: Bool) -> TopBarLayout {
        var l: [TopBarItem] = []
        if media { l.append(.media) }
        var r: [TopBarItem] = []
        if calendar { r.append(.calendar) }
        if battery { r.append(.battery) }
        return TopBarLayout(left: l, right: r)
    }

    func encoded() -> String {
        let obj: [String: Any] = [
            "left": left.map { $0.rawValue },
            "right": right.map { $0.rawValue }
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: .sortedKeys) else {
            return ""
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func decode(_ text: String) -> TopBarLayout? {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let leftArr = (obj["left"] as? [String]) ?? []
        let rightArr = (obj["right"] as? [String]) ?? []
        var placed = Set<TopBarItem>()
        var leftOut: [TopBarItem] = []
        var rightOut: [TopBarItem] = []
        for name in leftArr {
            guard let item = TopBarItem(rawValue: name) else { continue }
            guard !placed.contains(item) else { continue }
            placed.insert(item)
            leftOut.append(item)
        }
        for name in rightArr {
            guard let item = TopBarItem(rawValue: name) else { continue }
            guard !placed.contains(item) else { continue }
            placed.insert(item)
            rightOut.append(item)
        }
        return TopBarLayout(left: leftOut, right: rightOut)
    }
}
