// FinishAlertCenter.swift
// Singularity-specific: "Claude done · 4m 12s" in the closed notch (PLAN.md
// §11). AgentSessionStore reports sessions that move from working to done;
// this keeps the FinishAlertQueue (FinishAlerts.swift) ticking, plays the
// chosen sound and publishes the alert the closed bar shows.

import AppKit
import Combine
import Foundation

@MainActor
final class FinishAlertCenter: ObservableObject {
    static let shared = FinishAlertCenter()

    @Published private(set) var current: FinishAlert?
    private var queue = FinishAlertQueue()
    private var ticker: Timer?

    private init() {}

    static func agentName(for source: String) -> String {
        switch source {
        case "claude": return "Claude"
        case "opencode": return "OpenCode"
        case "hermes": return "Hermes"
        case "codex": return "Codex"
        case "openclaw": return "OpenClaw"
        default: return source.capitalized
        }
    }

    /// A session finished after `worked` seconds of work.
    func sessionFinished(key: String, source: String, worked: TimeInterval) {
        guard Settings.bool(.finishAlerts) else { return }
        let before = queue.pending.count + (queue.current == nil ? 0 : 1)
        queue.add(FinishAlert(id: UUID(), sessionKey: key, agentName: Self.agentName(for: source),
                              source: source, worked: worked), now: Date())
        let after = queue.pending.count + (queue.current == nil ? 0 : 1)
        guard after > before else { return }   // too short, or already queued
        playSound()
        publish()
        startTicker()
    }

    /// Click on the chip: show the next one (if any) straight away.
    func dismissCurrent() {
        queue.dismissCurrent(now: Date())
        publish()
    }

    private func startTicker() {
        guard ticker == nil else { return }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.tick() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func tick() {
        _ = queue.tick(now: Date())
        publish()
        if queue.current == nil {
            ticker?.invalidate()
            ticker = nil
        }
    }

    private func publish() {
        if current != queue.current { current = queue.current }
    }

    private func playSound() {
        switch Settings.string(.finishSound) {
        case "tink": NSSound(named: "Tink")?.play()
        case "glass": NSSound(named: "Glass")?.play()
        default: break
        }
    }
}
