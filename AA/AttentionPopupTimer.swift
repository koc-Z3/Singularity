// AttentionPopupTimer.swift
// Singularity-specific: when the notch opened itself because an agent needs a
// decision (PLAN.md §17), this decides when it collapses again:
// - the pointer never comes onto the agents bar → 4 s after the pop-up
//   (§40: adjustable in Settings → Agents, 1–30 s);
// - the pointer is on the bar → never while it stays there;
// - the pointer leaves the bar → 2 s later (adjustable; coming back cancels it);
// - the pointer is over another part of the notch when the time is up →
//   no collapse, and the timer lets go (normal hover-out closing applies).
// Collapsing never answers the request. Foundation-only for the tests.

import Foundation

struct AttentionPopupTimer: Equatable {
    static let untouchedDelay: TimeInterval = 4
    static let afterLeavingDelay: TimeInterval = 2

    /// A Settings value in seconds, kept to 1…30 s.
    static func seconds(_ value: Int) -> TimeInterval {
        TimeInterval(min(max(value, 1), 30))
    }

    /// Used by leaveBar; set by popUp.
    private(set) var leaveDelay: TimeInterval = afterLeavingDelay

    /// When to collapse; nil when no collapse is scheduled.
    private(set) var deadline: Date?
    private(set) var pointerOnBar = false

    /// While engaged the timer owns closing: hover-out of the notch waits
    /// for it instead of closing at once.
    var isEngaged: Bool { deadline != nil || pointerOnBar }

    mutating func popUp(at now: Date, stay: TimeInterval = untouchedDelay,
                        afterLeaving: TimeInterval = afterLeavingDelay) {
        pointerOnBar = false
        leaveDelay = afterLeaving
        deadline = now.addingTimeInterval(stay)
    }

    mutating func enterBar() {
        guard isEngaged else { return }
        pointerOnBar = true
        deadline = nil
    }

    mutating func leaveBar(at now: Date) {
        guard pointerOnBar else { return }
        pointerOnBar = false
        deadline = now.addingTimeInterval(leaveDelay)
    }

    /// Called when the deadline passes. True means collapse now. Either way
    /// the deadline is used up; over the notch the timer disengages.
    mutating func fire(at now: Date, pointerOverNotch: Bool) -> Bool {
        guard !pointerOnBar, let deadline, now >= deadline else { return false }
        self.deadline = nil
        return !pointerOverNotch
    }

    mutating func reset() {
        deadline = nil
        pointerOnBar = false
    }
}
