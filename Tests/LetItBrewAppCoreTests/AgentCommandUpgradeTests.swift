import Foundation
import Testing
@testable import LetItBrewAppCore
@testable import LetItBrewCore

private let helper = "/Applications/Snoozy.app/Contents/Helpers/snoozy"

private func snapshot(_ path: String) -> ExactFileSnapshot {
    try! ExactFileSnapshot(path: path, exists: true, deviceID: 1, inode: 2, byteCount: 3, modificationSeconds: 4, modificationNanoseconds: 5, sha256: String(repeating: "a", count: 64))
}

/// Claude settings exactly as the previous release wrote them: 13 events, no
/// `PostToolUseFailure`, and only the Cursor replay guard in each command.
private func previousReleaseClaudeSettings() -> Data {
    let events = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse",
        "PermissionRequest", "Notification", "PreCompact", "PostCompact",
        "SubagentStart", "SubagentStop", "Stop", "StopFailure", "SessionEnd",
    ]
    var hooks: [String: Any] = [:]
    for event in events {
        var group: [String: Any] = ["hooks": [[
            "type": "command", "timeout": 5,
            "command": #"[ -n "$CURSOR_VERSION" ] && [ -n "$CURSOR_PROJECT_DIR" ] "#
                + #"&& /usr/bin/grep -qs __snoozy_cursor_hook "$HOME/.cursor/hooks.json" && exit 0; "#
                + "c='\(helper)'; [ -x \"$c\" ] || c='/Applications/Snoozy.app/Contents/Helpers/snoozy'; "
                + "\"$c\" hook claude \(event) >/dev/null 2>&1; : # __snoozy_hook",
        ] as [String: Any]]]
        if event == "PreToolUse" || event == "PostToolUse" { group["matcher"] = "*" }
        hooks[event] = [group]
    }
    return try! JSONSerialization.data(withJSONObject: ["hooks": hooks], options: [.sortedKeys])
}

@Test func anOutdatedClaudeConnectionIsRefreshedAtLaunchWithoutAskingForAction() {
    let target = URL(fileURLWithPath: "/Users/me/.claude/settings.json")
    let inspected = AgentDiskInspection.inspect(
        agent: .claude,
        registry: .valid(try! AgentInstallRegistry(targets: [.claude: target.path])),
        defaultTarget: target, helperPath: helper
    ) { _, _ in .regular(snapshot(target.path), previousReleaseClaudeSettings()) }
    #expect(inspected.state == .repairableOwned)

    let inspection = AgentConnectionInspection(
        agentID: "claude", state: inspected.state, hasRecordedTarget: inspected.usedRecordedTarget,
        exactTargetSnapshot: inspected.snapshot, selectedTarget: inspected.target
    )
    let decision = AgentLaunchConnectionPolicy.decision(
        persistedSelection: ["claude"], legacyDisconnected: [],
        inspections: [inspection], legacyMigratableAgentIDs: []
    )
    #expect(decision.preparations == [.recordedTarget(agentID: "claude")])

    let rows = AgentLaunchOutcomeCoordinator.present(
        inspections: [inspection], selectedAgentIDs: ["claude"],
        outcomes: ["claude": .succeeded(changedVendorBytes: true)]
    )
    let claude = rows.first { $0.agentID == "claude" }
    #expect(claude?.state == .connected)
    #expect(claude?.details == [])
}

@Test func anOutdatedClaudeConnectionWithoutARecordedTargetIsPreparedExactly() {
    let target = URL(fileURLWithPath: "/Users/me/.claude/settings.json")
    let inspected = AgentDiskInspection.inspect(
        agent: .claude, registry: .valid(nil), defaultTarget: target, helperPath: helper
    ) { _, _ in .regular(snapshot(target.path), previousReleaseClaudeSettings()) }
    let decision = AgentLaunchConnectionPolicy.decision(
        persistedSelection: ["claude"], legacyDisconnected: [],
        inspections: [AgentConnectionInspection(
            agentID: "claude", state: inspected.state, hasRecordedTarget: false,
            exactTargetSnapshot: inspected.snapshot, selectedTarget: inspected.target
        )],
        legacyMigratableAgentIDs: []
    )
    #expect(decision.preparations == [.exactTarget(
        agentID: "claude", expectedState: .repairableOwned, snapshot: snapshot(target.path)
    )])
}
