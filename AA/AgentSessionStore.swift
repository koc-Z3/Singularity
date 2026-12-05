// AgentSessionStore.swift
// Singularity-specific: observable shell over AgentSessionReducer, fed by
// HookSocketServer's envelope stream. Distinct from `SessionStore`
// (notch terminal tabs) per the hooks plan's naming note.

import Combine
import Foundation
import Observation

@Observable
final class AgentSessionStore {
    static let shared = AgentSessionStore()

    var sessions: [AgentSession] = []

    @ObservationIgnored private var envelopeCancellable: AnyCancellable?
    @ObservationIgnored private var pruneTimer: Timer?
    @ObservationIgnored private var lastPendingCount = 0

    private init() {
        envelopeCancellable = HookSocketServer.shared.envelopePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] envelope in
                guard let self else { return }
                let superseded = AgentSessionReducer.supersededEnvelopeId(by: envelope, in: self.sessions)
                let phasesBefore = Dictionary(self.sessions.map { ($0.id, $0.phase) }, uniquingKeysWith: { a, _ in a })
                AgentSessionReducer.apply(envelope, to: &self.sessions)
                self.reportFinishes(since: phasesBefore)
                // One pending request per session: a newer one (e.g. a
                // parallel subagent) replaces it, so free the older bridge
                // instead of leaving that agent blocked with no button.
                if let superseded {
                    HookSocketServer.shared.release(superseded)
                }
                // §39 D6: nothing on screen can answer it — hand it back now.
                if AgentSessionReducer.isUnshownRequest(envelope, in: self.sessions) {
                    HookSocketServer.shared.release(envelope.id)
                    AppLogger.info("hooks: released a \(envelope.event) request that can't be shown", category: AppLogger.service)
                }
                // Order matters: bypass-auto-allow resolves before the
                // transition check so bypassed approvals never flash the
                // popup open.
                self.autoAllowIfBypassed(envelope)
                self.notifyAttentionTransitions()
                self.loadSummaryIfEnded(envelope)
            }

        pruneTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.prune()
                self?.notifyAttentionTransitions()
            }
        }
    }

    /// Send a decision for a held envelope and leave the waiting phase.
    /// Used by the approval/question cards and the debug auto-approver.
    func respond(envelopeId: UUID, decision: String, payload: JSONValue? = nil) {
        HookSocketServer.shared.respond(to: envelopeId, decision: decision, payload: payload)
        AgentSessionReducer.markResponded(envelopeId: envelopeId, in: &sessions)
        notifyAttentionTransitions()
    }

    /// §11: sessions that just went from working (or waiting) to done.
    private func reportFinishes(since before: [String: AgentSessionPhase]) {
        for session in sessions where session.phase == .done {
            guard let old = before[session.id], old != .done,
                  let ended = session.endedAt else { continue }
            let worked = ended.timeIntervalSince(session.startedAt)
            let key = session.id
            let source = session.source
            MainActor.assumeIsolated {
                FinishAlertCenter.shared.sessionFinished(key: key, source: source, worked: worked)
            }
        }
    }

    /// Sessions currently waiting on the user (approval or question).
    var pendingSessions: [AgentSession] {
        sessions.filter { $0.phase == .awaitingApproval || $0.phase == .awaitingAnswer }
    }

    /// Posts agentAttentionBegan whenever the pending count *increases*
    /// (each new request may re-open a popup the user dismissed) and
    /// agentAttentionEnded on n→0; the notch popup mechanics hang off
    /// these.
    private func notifyAttentionTransitions() {
        let pending = pendingSessions.count
        defer { lastPendingCount = pending }
        if pending > lastPendingCount {
            NotificationCenter.default.post(name: .agentAttentionBegan, object: nil)
        } else if lastPendingCount > 0, pending == 0 {
            NotificationCenter.default.post(name: .agentAttentionEnded, object: nil)
        }
    }

    func allow(_ session: AgentSession) {
        guard let envelopeId = session.pendingEnvelopeId else { return }
        respond(envelopeId: envelopeId, decision: BridgeDecision.allow)
    }

    func deny(_ session: AgentSession) {
        guard let envelopeId = session.pendingEnvelopeId else { return }
        respond(
            envelopeId: envelopeId,
            decision: BridgeDecision.deny,
            payload: .object(["reason": .string("Denied from Singularity")])
        )
    }

    /// §36 "Ignore": no allow, no deny — let go of the held request so the
    /// agent shows its own prompt (Claude Code, OpenCode and Hermes all fall
    /// back to their own UI when the hook gives no decision).
    func ignore(_ session: AgentSession) {
        guard let envelopeId = session.pendingEnvelopeId else { return }
        HookSocketServer.shared.release(envelopeId)
        AgentSessionReducer.markIgnored(envelopeId: envelopeId, in: &sessions)
        notifyAttentionTransitions()
        NotificationCenter.default.post(name: .agentRequestIgnored, object: nil)
    }

    /// "Bypass": allow this request and auto-allow the session's future
    /// approvals (questions still surface — answers can't be guessed).
    func bypass(_ session: AgentSession) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[index].bypassApprovals = true
        }
        allow(session)
    }

    /// Answer an AskUserQuestion card. `selections` maps question id →
    /// chosen option labels (several for a multiSelect question).
    func answer(_ session: AgentSession, selections: [String: [String]]) {
        guard let envelopeId = session.pendingEnvelopeId else { return }
        let payload = AgentSessionReducer.answerPayload(
            toolInput: session.pendingToolInput,
            questions: session.pendingQuestions,
            selections: selections
        )
        respond(envelopeId: envelopeId, decision: BridgeDecision.answer, payload: payload)
    }

    /// Done cards show the transcript tail's last assistant message
    /// (task F). File IO stays off the main thread.
    private func loadSummaryIfEnded(_ envelope: BridgeEnvelope) {
        guard envelope.event == "Stop" || envelope.event == "SessionEnd",
              let path = envelope.payload["transcript_path"]?.stringValue,
              let sessionId = envelope.sessionId else { return }
        let key = "\(envelope.source):\(sessionId)"
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let summary = TranscriptTail.lastAssistantText(path: path) else { return }
            DispatchQueue.main.async {
                guard let self,
                      let index = self.sessions.firstIndex(where: { $0.id == key }) else { return }
                self.sessions[index].summary = summary
            }
        }
    }

    private func autoAllowIfBypassed(_ envelope: BridgeEnvelope) {
        guard envelope.expectsResponse,
              let session = sessions.first(where: { $0.pendingEnvelopeId == envelope.id }),
              session.bypassApprovals,
              session.phase == .awaitingApproval else { return }
        respond(envelopeId: envelope.id, decision: BridgeDecision.allow)
    }

    /// Done cards linger briefly, dead sessions are dropped; pending ones
    /// stay while their bridge can still be answered.
    private func prune() {
        AgentSessionReducer.prune(&sessions)
    }
}

extension Notification.Name {
    /// §36: a decision was handed back to its agent's app ("Ignore").
    static let agentRequestIgnored = Notification.Name("singularity.agentRequestIgnored")
}
