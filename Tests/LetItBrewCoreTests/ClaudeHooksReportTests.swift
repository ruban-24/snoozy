import Testing
import Foundation
@testable import LetItBrewCore

@Test func reportsAFreshInstallAsHealthy() throws {
    let data = try ClaudeHooks.install(into: nil, cliPath: "/opt/snoozy")
    let report = ClaudeHooks.report(for: data, cliPath: "/opt/snoozy")
    #expect(report.healthy == Set(ClaudeHooks.events))
    #expect(report.isHealthy)
    #expect(!report.isAbsent)
}

@Test func reportsAnEmptyFileAsAllMissing() {
    let report = ClaudeHooks.report(for: nil, cliPath: "/opt/snoozy")
    #expect(report.missing == Set(ClaudeHooks.events))
    #expect(report.isAbsent)
    #expect(!report.isHealthy)
}

@Test func reportsADriftedPathAsStale() throws {
    let data = try ClaudeHooks.install(into: nil, cliPath: "/old/snoozy")
    let report = ClaudeHooks.report(for: data, cliPath: "/new/snoozy")
    #expect(report.stale == Set(ClaudeHooks.events))
    #expect(report.healthy.isEmpty)
    #expect(report.duplicated.isEmpty)
    #expect(report.orphaned.isEmpty)
    #expect(report.missing.isEmpty)
    #expect(!report.isHealthy)
    #expect(!report.isAbsent)
}

@Test func reportsADoubledEntryAsDuplicated() throws {
    let data = Data("""
    {"hooks":{"Stop":[
      {"hooks":[{"type":"command","command":"a; : # __snoozy_hook"}]},
      {"hooks":[{"type":"command","command":"b; : # __snoozy_hook"}]}]}}
    """.utf8)
    let report = ClaudeHooks.report(for: data, cliPath: "/opt/snoozy")
    #expect(report.duplicated == ["Stop"])
    #expect(report.healthy.isEmpty)
    #expect(report.stale.isEmpty)
    #expect(report.orphaned.isEmpty)
    #expect(report.missing == Set(ClaudeHooks.events).subtracting(["Stop"]))
    #expect(!report.isHealthy)
    #expect(!report.isAbsent)
}

@Test func reportsAnEntryUnderARetiredEventAsOrphaned() {
    let data = Data("""
    {"hooks":{"LegacyEvent":[{"hooks":[{"type":"command","command":"x; : # __snoozy_hook"}]}]}}
    """.utf8)
    let report = ClaudeHooks.report(for: data, cliPath: "/opt/snoozy")
    #expect(report.orphaned == ["LegacyEvent"])
    #expect(report.missing == Set(ClaudeHooks.events))
    #expect(report.healthy.isEmpty)
    #expect(report.stale.isEmpty)
    #expect(report.duplicated.isEmpty)
    #expect(!report.isHealthy)
    #expect(!report.isAbsent)
}

@Test func foreignHooksAloneReportAsMissingNotUnhealthy() {
    let data = Data("""
    {"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"rtk hook claude"}]}]}}
    """.utf8)
    let report = ClaudeHooks.report(for: data, cliPath: "/opt/snoozy")
    #expect(report.missing == Set(ClaudeHooks.events))
    #expect(report.healthy.isEmpty)
    #expect(report.stale.isEmpty)
    #expect(report.orphaned.isEmpty)
    #expect(report.duplicated.isEmpty)
    #expect(report.isAbsent)
    #expect(!report.isHealthy)
}

@Test func unreadableSettingsReportAsAbsentRatherThanCrashing() throws {
    let realStopCommand = try ClaudeHooks.hookCommand(event: "Stop", cliPath: "/opt/snoozy")
    let mixedMalformedEvent = try JSONSerialization.data(withJSONObject: [
        "hooks": [
            "PreToolUse": "not an array",
            "Stop": [["hooks": [["type": "command", "command": realStopCommand]]]],
        ],
    ] as [String: Any])

    let malformed: [Data] = [
        Data("not json".utf8),
        Data(),
        Data("[1,2,3]".utf8),
        Data(#"{"hooks":[1,2,3]}"#.utf8),
        mixedMalformedEvent,
    ]
    for data in malformed {
        let report = ClaudeHooks.report(for: data, cliPath: "/opt/snoozy")
        #expect(report.missing == Set(ClaudeHooks.events))
        #expect(report.healthy.isEmpty)
        #expect(report.stale.isEmpty)
        #expect(report.duplicated.isEmpty)
        #expect(report.orphaned.isEmpty)
        #expect(report.isAbsent)
        #expect(!report.isHealthy)
    }
}

/// Settings exactly as Snoozy wrote them before Claude's `PostToolUseFailure` hook and the
/// Grok replay guard: 13 events, each command carrying only the Cursor replay guard.
func claudeSettingsWrittenBeforePostToolUseFailure(cliPath: String) throws -> Data {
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
                + "c='\(cliPath)'; [ -x \"$c\" ] || c='/Applications/Snoozy.app/Contents/Helpers/snoozy'; "
                + "\"$c\" hook claude \(event) >/dev/null 2>&1; : # __snoozy_hook",
        ] as [String: Any]]]
        if event == "PreToolUse" || event == "PostToolUse" { group["matcher"] = "*" }
        hooks[event] = [group]
    }
    return try JSONSerialization.data(withJSONObject: ["hooks": hooks], options: [.sortedKeys])
}

@Test func anOlderInstallIsRepairableAndOneInstallBringsItCurrent() throws {
    let legacy = try claudeSettingsWrittenBeforePostToolUseFailure(cliPath: "/opt/snoozy")
    let report = ClaudeHooks.report(for: legacy, cliPath: "/opt/snoozy")
    #expect(report.missing.contains("PostToolUseFailure"))
    #expect(!report.isHealthy)
    #expect(!report.isAbsent)

    let refreshed = try ClaudeHooks.install(into: legacy, cliPath: "/opt/snoozy")
    let after = ClaudeHooks.report(for: refreshed, cliPath: "/opt/snoozy")
    #expect(after.isHealthy)
    #expect(after.healthy == Set(ClaudeHooks.events))
    #expect(String(decoding: refreshed, as: UTF8.self).components(separatedBy: "__snoozy_hook\"").count - 1
        == ClaudeHooks.events.count)
}

@Test func postToolUseFailureIsInstalledWithTheToolMatcher() throws {
    let root = try #require(JSONSerialization.jsonObject(
        with: ClaudeHooks.install(into: nil, cliPath: "/opt/snoozy")
    ) as? [String: Any])
    let hooks = try #require(root["hooks"] as? [String: Any])
    let groups = try #require(hooks["PostToolUseFailure"] as? [[String: Any]])
    #expect(groups.count == 1)
    #expect(groups[0]["matcher"] as? String == "*")
}
