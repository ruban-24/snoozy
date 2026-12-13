import Foundation
import LetItBrewCore

private func recentSessions(storage: SessionStorage, settings: Settings,
                            now: Date) -> [SessionRecord] {
    SessionStore.excludingExitedAgents(
        SessionStore.recent(
            records: CopilotCancellation.reconcile(storage.loadAll()),
            now: now, ttl: settings.staleTTL
        )
    )
}

private func compactDuration(_ seconds: Int) -> String {
    if seconds >= 3_600 { return "\(seconds / 3_600)h" }
    if seconds >= 60 { return "\(seconds / 60)m" }
    return "\(seconds)s"
}

func runStatus(json: Bool) -> Int32 {
    let settings = Settings()
    let now = Date()
    let sessions = recentSessions(storage: SessionStorage(), settings: settings, now: now)
    let children = AgentChildProcesses().current(
        of: RunningApprovals.agentsToRead(sessions)
    ) ?? []
    let runningApprovals = RunningApprovals.observing(sessions, children: children, now: now)
    let manualSession = ManualSessionRecord.live(
        in: ManualSessionStorage(), now: now, bootSessionID: BootSession.currentID()
    )
    let decision = decide(sessions: sessions, demands: manualSession.map { [$0.demand] } ?? [],
                          now: now, settings: settings,
                          power: IOKitPowerSource().current(),
                          runningApprovals: runningApprovals)

    if json {
        var payload: [String: Any] = [
            "holding": decision.holdSystem,
            "lid_closed": decision.holdLidClosed,
            "reason": decision.reason,
        ]
        if let manualSession {
            var entry: [String: Any] = ["indefinite": manualSession.deadline == nil]
            if let deadline = manualSession.deadline {
                entry["deadline"] = ISO8601DateFormatter().string(from: deadline)
                entry["seconds_remaining"] = max(0, Int(deadline.timeIntervalSince(now).rounded(.up)))
            }
            payload["manual_session"] = entry
        }
        payload["sessions"] = sessions.map { session -> [String: Any] in
            let age = max(0, Int(now.timeIntervalSince(session.updatedAt)))
            var entry: [String: Any] = [
                "id": session.id, "tool": session.tool, "repo": session.repoName,
                "state": session.state.rawValue,
                "seconds_in_state": age,
            ]
            if let detail = session.detail { entry["detail"] = detail }
            if runningApprovals.isRunning(session) { entry["approved_command_running"] = true }
            if let event = session.lastEvent { entry["last_event"] = event }
            if let activity = session.workingActivity(
                at: now,
                silentAfter: settings.workingSilenceThreshold
            ) {
                entry["activity"] = activity.rawValue
                if activity == .silent { entry["silent_seconds"] = age }
            }
            return entry
        }
        let data = try? JSONSerialization.data(withJSONObject: payload,
                                               options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data ?? Data("{}".utf8), as: UTF8.self))
    } else {
        print(decision.holdSystem ? "awake — \(decision.reason)" : "sleeping — \(decision.reason)")
        if let manualSession {
            if let deadline = manualSession.deadline, let left = manualSession.timeLeft(at: now) {
                print("  manual session: until "
                      + "\(deadline.formatted(date: .omitted, time: .shortened)) (\(left) left)")
            } else {
                print("  manual session: no time limit")
            }
        }
        for session in sessions {
            let age = max(0, Int(now.timeIntervalSince(session.updatedAt)))
            let activity = session.workingActivity(
                at: now,
                silentAfter: settings.workingSilenceThreshold
            )
            let label = activity == .activeToolCall ? "active" : session.state.rawValue
            let annotation: String
            switch activity {
            case .activeToolCall:
                annotation = session.detail.map { " (\($0))" } ?? ""
            case .silent:
                let last = session.detail.map { "; last: \($0)" } ?? ""
                annotation = " (silent \(compactDuration(age))\(last))"
            case nil:
                annotation = session.detail.map { " (\($0))" } ?? ""
            }
            print("  \(label.padding(toLength: 8, withPad: " ", startingAt: 0))"
                  + " \(session.tool)  \(session.repoName)\(annotation)"
                  + "  \(compactDuration(age))")
        }
    }
    return decision.holdSystem ? 0 : 1
}

func runWatch() -> Int32 {
    let settings = Settings()
    let storage = SessionStorage()
    let assertion = IOKitPowerAssertion()
    let powerSource = IOKitPowerSource()

    var lastLoggedReason: String?
    var lastLoggedAt = Date.distantPast

    print("Watching for agent sessions. Ctrl-C to stop.")
    let agentChildren = AgentChildProcesses()

    while true {
        let now = Date()
        let sessions = recentSessions(storage: storage, settings: settings, now: now)
        let children = agentChildren.current(
            of: RunningApprovals.agentsToRead(sessions)
        ) ?? []
        let decision = decide(
            sessions: sessions, now: now, settings: settings,
            power: powerSource.current(),
            runningApprovals: .observing(sessions, children: children, now: now)
        )

        assertion.setSystemHold(decision.holdSystem, reason: decision.reason)

        if ReasonLog.shouldLog(reason: decision.reason, lastLogged: lastLoggedReason,
                               lastLoggedAt: lastLoggedAt, now: now) {
            let marker = decision.holdSystem ? "awake" : "idle "
            print("[\(ISO8601DateFormatter().string(from: now))] \(marker) — \(decision.reason)")
            lastLoggedReason = decision.reason
            lastLoggedAt = now
        }

        Thread.sleep(forTimeInterval: 1)
    }
}
