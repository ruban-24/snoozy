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

/// `~/.cursor/hooks.json` as the previous release wrote it, before the Grok replay guard.
private func previousReleaseGrokBuildDesktopHooks() -> Data {
    let events = ["beforeSubmitPrompt": "UserPromptSubmit", "postToolUse": "PostToolUse", "stop": "Stop", "sessionEnd": "SessionEnd"]
    var hooks: [String: Any] = [:]
    for (event, canonical) in events {
        let reply = event == "beforeSubmitPrompt" ? "printf '{\"continue\":true}\\n'; " : ""
        let script = reply + "c='\(helper)'; [ -x \"$c\" ] || c='/Applications/Snoozy.app/Contents/Helpers/snoozy'; "
            + "\"$c\" hook cursor \(canonical) >/dev/null 2>&1; :"
        let quoted = "'" + script.replacingOccurrences(of: "'", with: "'\\''") + "'"
        hooks[event] = [["command": "/bin/sh -c \(quoted) # __snoozy_cursor_hook", "timeout": 5] as [String: Any]]
    }
    return try! JSONSerialization.data(withJSONObject: ["version": 1, "hooks": hooks], options: [.sortedKeys])
}

private func inspectGrokBuild(desktop: Data, grok: GrokHooks.Companion) -> AgentDiskInspectionResult {
    let target = URL(fileURLWithPath: "/Users/me/.cursor/hooks.json")
    return AgentDiskInspection.inspect(
        agent: .cursor,
        registry: .valid(try! AgentInstallRegistry(targets: [.cursor: target.path])),
        defaultTarget: target, helperPath: helper, grok: grok
    ) { _, _ in .regular(snapshot(target.path), desktop) }
}

@Test func anOutdatedGrokBuildConnectionIsRefreshedAtLaunchWithoutAskingForAction() {
    let inspected = inspectGrokBuild(desktop: previousReleaseGrokBuildDesktopHooks(), grok: .none)
    #expect(inspected.state == .repairableOwned)
    let inspection = AgentConnectionInspection(
        agentID: "cursor", state: inspected.state, hasRecordedTarget: true,
        exactTargetSnapshot: inspected.snapshot, selectedTarget: inspected.target
    )
    let decision = AgentLaunchConnectionPolicy.decision(
        persistedSelection: ["cursor"], legacyDisconnected: [],
        inspections: [inspection], legacyMigratableAgentIDs: []
    )
    #expect(decision.preparations == [.recordedTarget(agentID: "cursor")])
    let row = AgentLaunchOutcomeCoordinator.present(
        inspections: [inspection], selectedAgentIDs: ["cursor"],
        outcomes: ["cursor": .succeeded(changedVendorBytes: true)]
    ).first { $0.agentID == "cursor" }
    #expect(row?.state == .connected)
    #expect(row?.details == [])
}

@Test func grokBuildNeedsGroksFileOnlyOnceGrokIsInstalled() throws {
    let desktop = try CursorHooks.install(into: nil, cliPath: helper)
    #expect(inspectGrokBuild(desktop: desktop, grok: .none).state == .healthyOwned)
    #expect(inspectGrokBuild(desktop: desktop, grok: .init(grokIsPresent: true, data: nil)).state == .repairableOwned)
    let grokFile = try GrokHooks.install(into: nil, cliPath: helper)
    #expect(inspectGrokBuild(desktop: desktop, grok: .init(grokIsPresent: true, data: grokFile)).state == .healthyOwned)
    let outdated = try GrokHooks.install(into: nil, cliPath: "/old/snoozy")
    #expect(inspectGrokBuild(desktop: desktop, grok: .init(grokIsPresent: true, data: outdated)).state == .repairableOwned)
    let foreign = Data(#"{"hooks":{}}"#.utf8)
    #expect(inspectGrokBuild(desktop: desktop, grok: .init(grokIsPresent: true, data: foreign)).state == .invalid)

    let exact = AgentExactDiskInspection.inspect(
        agent: .cursor, snapshot: snapshot("/Users/me/.cursor/hooks.json"), data: desktop,
        helperPath: helper, grok: .init(grokIsPresent: true, data: nil)
    )
    #expect(exact.inspection == .repairableOwned)
}
