import Foundation
import LetItBrewCore

func runHook(agent: AgentID, event: String) -> Int32 {
    let lockDeadline = ContinuousClock.now.advanced(
        by: HookSessionUpdater.lockWaitBudget(agent: agent, event: event)
    )
    let input = FileHandle.standardInput.readDataToEndOfFile()
    let payload = (try? JSONDecoder().decode(HookPayload.self, from: input)) ?? HookPayload()
    if agent == .codex, CodexHooks.isMemoryWork(cwd: payload.cwd) { return 0 }

    try? HookSessionUpdater.apply(
        event: event,
        payload: payload,
        agent: agent,
        agentPID: ProcessAncestry.hookAgentPID(),
        observedAt: Date(),
        storage: SessionStorage(lockDeadline: lockDeadline)
    )
    return 0
}
