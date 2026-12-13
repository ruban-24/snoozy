import Testing
@testable import LetItBrewAppCore
@testable import LetItBrewCore

private func policySnapshot(_ path: String, exists: Bool = true) -> ExactFileSnapshot {
    try! ExactFileSnapshot(path: path, exists: exists, deviceID: exists ? 1 : nil, inode: exists ? 2 : nil, byteCount: exists ? 3 : nil, modificationSeconds: exists ? 4 : nil, modificationNanoseconds: exists ? 5 : nil, sha256: exists ? String(repeating: "a", count: 64) : nil)
}

@Test func noSavedSelectionConnectsNothingEvenWithSnoozyHooksOnDisk() {
    let decision = AgentLaunchConnectionPolicy.decision(persistedSelection: [], inspections: [
        .init(agentID: "claude", state: .repairableOwned, hasRecordedTarget: false, exactTargetSnapshot: policySnapshot("/a/claude/settings.json")),
        .init(agentID: "codex", state: .healthyOwned, hasRecordedTarget: true, exactTargetSnapshot: nil),
    ])
    #expect(decision.selectedAgentIDs.isEmpty)
    #expect(decision.preparations.isEmpty)
}

@Test func authoritativeSelectionFiltersUnknownValuesAndNeverMutatesInvalidConfig() {
    let decision = AgentLaunchConnectionPolicy.decision(persistedSelection: ["opencode", "copilot", "gemini", "unknown"], inspections: [
        .init(agentID: "opencode", state: .absent, hasRecordedTarget: true, exactTargetSnapshot: nil),
        .init(agentID: "copilot", state: .invalid, hasRecordedTarget: true, exactTargetSnapshot: nil),
    ])
    #expect(decision.selectedAgentIDs == ["opencode", "copilot"])
    #expect(decision.preparations == [.recordedTarget(agentID: "opencode")])
}

@Test func preparationsCoverRecordedAndExactStatesInSortedOrder() {
    let healthy = policySnapshot("/legacy/a")
    let absent = policySnapshot("/legacy/b", exists: false)
    let decision = AgentLaunchConnectionPolicy.decision(persistedSelection: ["opencode", "claude", "codex", "copilot"], inspections: [
        .init(agentID: "opencode", state: .repairableOwned, hasRecordedTarget: true, exactTargetSnapshot: nil),
        .init(agentID: "claude", state: .absent, hasRecordedTarget: false, exactTargetSnapshot: absent),
        .init(agentID: "codex", state: .healthyOwned, hasRecordedTarget: false, exactTargetSnapshot: healthy),
        .init(agentID: "copilot", state: .invalid, hasRecordedTarget: true, exactTargetSnapshot: nil),
    ])
    #expect(decision.preparations == [
        .exactTarget(agentID: "claude", expectedState: .absent, snapshot: absent),
        .exactTarget(agentID: "codex", expectedState: .healthyOwned, snapshot: healthy),
        .recordedTarget(agentID: "opencode"),
    ])
}
