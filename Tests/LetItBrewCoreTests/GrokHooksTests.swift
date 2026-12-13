import Foundation
import Testing
@testable import LetItBrewCore

private let cli = "/opt/snoozy"

private func object(_ data: Data) throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private struct Sandbox {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("letitbrew-grok-\(UUID().uuidString)", isDirectory: true)
    var helper: URL { directory.appendingPathComponent("helper") }
    var log: URL { directory.appendingPathComponent("log") }

    init() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try "#!/bin/sh\necho \"$@\" >> '\(log.path)'\necho noisy\nexit 7\n"
            .write(to: helper, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
    }

    func remove() { try? FileManager.default.removeItem(at: directory) }

    var calls: [String] {
        ((try? String(contentsOf: log, encoding: .utf8)) ?? "")
            .split(separator: "\n").map(String.init)
    }

    func run(_ command: String, environment: [String: String]) throws -> (status: Int32, stdout: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.environment = environment
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        try input.fileHandleForWriting.close()
        process.waitUntilExit()
        return (process.terminationStatus,
                String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }

    /// Installs Snoozy's grok hooks file where grok looks for it.
    func installGrokFile(grokHome: URL? = nil) throws {
        let folder = (grokHome ?? directory.appendingPathComponent(".grok", isDirectory: true))
            .appendingPathComponent("hooks", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try GrokHooks.install(into: nil, cliPath: cli).write(to: folder.appendingPathComponent("snoozy.json"))
    }
}

@Test func grokHooksLiveInGrokHome() {
    let home = URL(fileURLWithPath: "/Users/me")
    #expect(GrokHooks.hooksURL(home: home, environment: [:]).path == "/Users/me/.grok/hooks/snoozy.json")
    #expect(GrokHooks.hooksURL(home: home, environment: ["GROK_HOME": "/alt/grok"]).path
        == "/alt/grok/hooks/snoozy.json")
    #expect(GrokHooks.homeURL(home: home, environment: ["GROK_HOME": ""]).path == "/Users/me/.grok")
}

@Test func grokFileIsClaudeShapedWithEveryEventAsGrokBuild() throws {
    let root = try object(GrokHooks.install(into: nil, cliPath: cli))
    #expect(Array(root.keys) == ["hooks"])
    let hooks = try #require(root["hooks"] as? [String: Any])
    #expect(Set(hooks.keys) == Set(GrokHooks.events))
    for event in GrokHooks.events {
        let groups = try #require(hooks[event] as? [[String: Any]])
        #expect(groups.count == 1)
        #expect(groups[0]["matcher"] as? String
            == (["PreToolUse", "PostToolUse", "PostToolUseFailure"].contains(event) ? ".*" : nil))
        let entry = try #require((groups[0]["hooks"] as? [[String: Any]])?.first)
        #expect(entry["type"] as? String == "command")
        #expect(entry["timeout"] as? Int == 5)
        let command = try #require(entry["command"] as? String)
        #expect(command.contains("hook cursor \(event) >/dev/null 2>&1"))
        #expect(command.hasSuffix(HookFile.ownershipComment(marker: GrokHooks.marker)))
    }
}

@Test func grokFileIsReplacedOnlyWhenSnoozyWroteIt() throws {
    let installed = try GrokHooks.install(into: nil, cliPath: cli)
    #expect(GrokHooks.report(for: installed, cliPath: cli).isHealthy)
    #expect(GrokHooks.report(for: nil, cliPath: cli).isAbsent)

    let moved = GrokHooks.report(for: installed, cliPath: "/moved/snoozy")
    #expect(moved.stale == [GrokHooks.reportKey])
    #expect(!moved.isHealthy && !moved.isAbsent)
    #expect(try GrokHooks.install(into: GrokHooks.install(into: nil, cliPath: "/moved/snoozy"), cliPath: cli) == installed)
    #expect(GrokHooks.remove(from: installed) == nil)
    #expect(GrokHooks.remove(from: nil) == nil)

    let foreign = Data(#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"mine"}]}]}}"#.utf8)
    #expect(throws: ClaudeHooks.SettingsUnreadable.self) { try GrokHooks.install(into: foreign, cliPath: cli) }
    for unreadable in ["", "{\"hooks\":", "[]"] {
        #expect(throws: ClaudeHooks.SettingsUnreadable.self) {
            try GrokHooks.install(into: Data(unreadable.utf8), cliPath: cli)
        }
    }
    // A file Snoozy wrote but that was cut short is still Snoozy's, so it is rewritten.
    let cutShort = installed.prefix(installed.count / 2)
    #expect(GrokHooks.report(for: cutShort, cliPath: cli).stale == [GrokHooks.reportKey])
    #expect(try GrokHooks.install(into: cutShort, cliPath: cli) == installed)
    #expect(GrokHooks.remove(from: foreign) == foreign)
    #expect(GrokHooks.report(for: foreign, cliPath: cli).isAbsent)
}

@Test func grokBuildHealthCountsGroksFileOnlyWhileGrokIsInstalled() throws {
    let desktop = try CursorHooks.install(into: nil, cliPath: cli)
    let grokFile = try GrokHooks.install(into: nil, cliPath: cli)
    func report(_ desktop: Data?, _ grok: GrokHooks.Companion) throws -> HookInstallReport {
        try GrokHooks.connectionReport(desktop: desktop, grok: grok, cliPath: cli)
    }

    #expect(try report(desktop, .none).isHealthy)
    #expect(try report(nil, .none).isAbsent)
    #expect(try report(nil, GrokHooks.Companion(grokIsPresent: true, data: nil)).isAbsent)

    let missing = try report(desktop, GrokHooks.Companion(grokIsPresent: true, data: nil))
    #expect(missing.missing == [GrokHooks.reportKey])
    #expect(!missing.isHealthy && !missing.isAbsent)
    #expect(try report(desktop, GrokHooks.Companion(grokIsPresent: true, data: grokFile)).isHealthy)

    let leftOver = try report(nil, GrokHooks.Companion(grokIsPresent: false, data: grokFile))
    #expect(!leftOver.isAbsent && !leftOver.isHealthy)

    let foreign = Data(#"{"hooks":{}}"#.utf8)
    #expect(throws: ClaudeHooks.SettingsUnreadable.self) {
        try report(desktop, GrokHooks.Companion(grokIsPresent: true, data: foreign))
    }
}

@Test func grokBuildCommandsFromThePreviousReleaseAreRepairedNotRefused() throws {
    // ~/.cursor/hooks.json as the previous release wrote it, before the Grok replay guard.
    let script = #"c='/opt/snoozy'; [ -x "$c" ] || c='/Applications/Snoozy.app/Contents/Helpers/snoozy'; "$c" hook cursor Stop >/dev/null 2>&1; :"#
    let previous = try JSONSerialization.data(withJSONObject: ["version": 1, "hooks": ["stop": [
        ["command": "mine"],
        ["timeout": 5, "command": "/bin/sh -c \(ClaudeHooks.shellSingleQuoted(script)) # __snoozy_cursor_hook"] as [String: Any],
    ]]])
    let report = try GrokHooks.connectionReport(desktop: previous, grok: .none, cliPath: cli)
    #expect(report.stale == ["stop"])
    #expect(report.missing == ["beforeSubmitPrompt", "postToolUse", "sessionEnd"])
    let refreshed = try CursorHooks.install(into: previous, cliPath: cli)
    #expect(try GrokHooks.connectionReport(desktop: refreshed, grok: .none, cliPath: cli).isHealthy)
    let stop = try #require((try object(refreshed)["hooks"] as? [String: Any])?["stop"] as? [[String: Any]])
    #expect(stop.first?["command"] as? String == "mine")
    #expect(stop.count == 2)
}

@Test func grokCommandRunsTheHelperSilentlyAndAlwaysSucceeds() throws {
    let sandbox = try Sandbox()
    defer { sandbox.remove() }
    let result = try sandbox.run(
        GrokHooks.hookCommand(event: "Stop", cliPath: sandbox.helper.path),
        environment: ["HOME": sandbox.directory.path, "GROK_HOOK_EVENT": "stop"]
    )
    #expect(result.status == 0)
    #expect(result.stdout.isEmpty)
    #expect(sandbox.calls == ["hook cursor Stop"])
}

@Test func claudeHooksStandDownForGrokOnlyWhileSnoozysGrokFileIsInstalled() throws {
    let sandbox = try Sandbox()
    defer { sandbox.remove() }
    let command = try ClaudeHooks.hookCommand(event: "Stop", cliPath: sandbox.helper.path)
    let grok = ["HOME": sandbox.directory.path, "GROK_HOOK_EVENT": "stop"]

    #expect(try sandbox.run(command, environment: grok).status == 0)
    #expect(sandbox.calls.count == 1)

    try sandbox.installGrokFile()
    let replayed = try sandbox.run(command, environment: grok)
    #expect(replayed.status == 0 && replayed.stdout.isEmpty)
    #expect(sandbox.calls.count == 1)

    #expect(try sandbox.run(command, environment: ["HOME": sandbox.directory.path]).status == 0)
    #expect(sandbox.calls.count == 2)

    let elsewhere = sandbox.directory.appendingPathComponent("grok-home", isDirectory: true)
    var moved = grok
    moved["GROK_HOME"] = elsewhere.path
    #expect(try sandbox.run(command, environment: moved).status == 0)
    #expect(sandbox.calls.count == 3)
    try sandbox.installGrokFile(grokHome: elsewhere)
    #expect(try sandbox.run(command, environment: moved).status == 0)
    #expect(sandbox.calls.count == 3)
    #expect(sandbox.calls.allSatisfy { $0 == "hook claude Stop" })
}

@Test func grokBuildDesktopHooksStandDownForGrokButStillLetThePromptThrough() throws {
    let sandbox = try Sandbox()
    defer { sandbox.remove() }
    let grok = ["HOME": sandbox.directory.path, "GROK_HOOK_EVENT": "user_prompt_submit"]
    let prompt = try CursorHooks.hookCommand(event: "beforeSubmitPrompt", cliPath: sandbox.helper.path)

    #expect(try sandbox.run(prompt, environment: grok).stdout == "{\"continue\":true}\n")
    #expect(sandbox.calls == ["hook cursor UserPromptSubmit"])

    try sandbox.installGrokFile()
    let replayed = try sandbox.run(prompt, environment: grok)
    #expect(replayed.status == 0)
    #expect(replayed.stdout == "{\"continue\":true}\n")
    #expect(sandbox.calls.count == 1)

    let desktop = try sandbox.run(prompt, environment: ["HOME": sandbox.directory.path])
    #expect(desktop.stdout == "{\"continue\":true}\n")
    #expect(sandbox.calls.count == 2)
}

// Payloads as grok 2.0.21 sent them on 2026-12-13, trimmed. Grok sends camelCase keys
// and, for most of them, snake_case copies; these keep only the camelCase ones.
private func payload(_ json: String) throws -> HookPayload {
    try JSONDecoder().decode(HookPayload.self, from: Data(json.utf8))
}

@Test func grokPayloadsDecodeFromTheirCamelCaseKeys() throws {
    let tool = try payload(#"""
    {"hookEventName":"pre_tool_use","sessionId":"47fd","cwd":"/work","workspaceRoot":"/work",
    "permissionMode":"bypassPermissions","toolName":"run_terminal_command",
    "toolInput":{"command":"ls -1 | wc -l"},"toolInputTruncated":false}
    """#)
    #expect(tool.sessionId == "47fd")
    #expect(tool.cwd == "/work")
    #expect(tool.toolName == "run_terminal_command")

    let stop = try payload(#"""
    {"hookEventName":"stop","sessionId":"47fd","cwd":"/work","promptId":"c468",
    "reason":"end_turn","stopHookActive":false,"backgroundTasks":[],"sessionCrons":[]}
    """#)
    #expect(stop.promptId == "c468")
    #expect(stop.stopHookActive == false)
    #expect(stop.backgroundTasks == [])
    #expect(stop.hasBackgroundTaskSnapshot)
    #expect(!stop.hasSessionCrons)

    let busy = try payload(#"""
    {"sessionId":"47fd","backgroundTasks":[{"id":"t1","type":"shell","status":"running"}],
    "sessionCrons":[{"id":"c"}],"notificationType":"permission_prompt","prompt_id":"p","stop_hook_active":true}
    """#)
    #expect(busy.backgroundWork == .shellOnly)
    #expect(busy.hasSessionCrons)
    #expect(busy.notificationType == "permission_prompt")
    #expect(busy.promptId == "p")
    #expect(busy.stopHookActive == true)

    let odd = try payload(#"{"sessionId":"47fd","backgroundTasks":["x"],"sessionCrons":3,"toolName":7}"#)
    #expect(odd.sessionId == "47fd")
    #expect(odd.backgroundTasks == nil)
    #expect(odd.toolName == nil)
}

private final class GrokReplay {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("letitbrew-grok-replay-\(UUID().uuidString)", isDirectory: true)
    let storage: SessionStorage
    var clock: TimeInterval = 1_000

    init() { storage = SessionStorage(directory: directory) }
    deinit { try? FileManager.default.removeItem(at: directory) }

    var record: SessionRecord? {
        storage.load(id: HookRecordID(agent: .cursor, parentID: "47fd")!.encoded)
    }

    func send(_ event: String, _ extra: String = "", advance: TimeInterval = 1) throws {
        clock += advance
        try HookSessionUpdater.apply(
            event: event,
            payload: JSONDecoder().decode(
                HookPayload.self,
                from: Data((#"{"sessionId":"47fd","cwd":"/work""# + extra + "}").utf8)
            ),
            agent: .cursor, agentPID: nil,
            observedAt: Date(timeIntervalSince1970: clock), storage: storage
        )
    }
}

@Test func grokRunReplaysAsGrokBuildAndALateStopDoesNotReopenIt() throws {
    let replay = GrokReplay()
    try replay.send("SessionStart", #","source":"new""#)
    #expect(replay.record?.state == .idle)
    #expect(replay.record?.tool == "cursor")
    try replay.send("UserPromptSubmit", #","promptId":"c468""#)
    #expect(replay.record?.state == .working)
    try replay.send("SessionStart", #","source":"resume""#)
    #expect(replay.record?.state == .working)
    try replay.send("PreToolUse", #","toolName":"run_terminal_command""#)
    #expect(replay.record?.detail == "tool:run_terminal_command")
    try replay.send("PostToolUse", #","toolName":"run_terminal_command""#)
    #expect(replay.record?.state == .working)
    try replay.send("Stop", #","reason":"end_turn","backgroundTasks":[],"sessionCrons":[]"#)
    #expect(replay.record?.state == .idle)
    try replay.send("PostToolUseFailure", #","toolName":"run_terminal_command""#)
    #expect(replay.record?.state == .idle)
    try replay.send("SessionEnd", #","reason":"shutdown""#)
    #expect(replay.record == nil)
    try replay.send("Stop", #","reason":"shutdown""#, advance: 0)
    #expect(replay.record == nil)
    try replay.send("Stop", #","reason":"shutdown""#)
    #expect(replay.record == nil)
    try replay.send("UserPromptSubmit")
    #expect(replay.record?.state == .working)
}

// grok 2.0.21 in default permission mode, 2026-12-13, run by hand. In auto and
// bypassPermissions modes the same command sent no Notification.
@Test func grokWaitsWhileAPromptIsShowingAndWorksOnceAnswered() throws {
    let replay = GrokReplay()
    try replay.send("UserPromptSubmit")
    try replay.send("PreToolUse", #","toolName":"run_terminal_command","permissionMode":"default""#)
    #expect(replay.record?.state == .working)
    try replay.send("Notification", #","notificationType":"permission_prompt","notification_type":"permission_prompt","message":"Tool permission requested","level":"info""#, advance: 0.5)
    #expect(replay.record?.state == .waiting)
    #expect(replay.record?.detail == SessionWaitDetail.approval)
    try replay.send("PostToolUse", #","toolName":"run_terminal_command""#, advance: 10)
    #expect(replay.record?.state == .working)
    try replay.send("Stop", #","reason":"end_turn""#)
    #expect(replay.record?.state == .idle)

    try replay.send("UserPromptSubmit")
    try replay.send("PreToolUse", #","toolName":"ask_user_question""#)
    #expect(replay.record?.state == .waiting)
    #expect(replay.record?.detail == SessionWaitDetail.question)
    try replay.send("Notification", #","notificationType":"elicitation_dialog","message":"User question requested""#, advance: 0.1)
    #expect(replay.record?.state == .waiting)
    #expect(replay.record?.detail == SessionWaitDetail.question)
    try replay.send("PostToolUse", #","toolName":"ask_user_question""#, advance: 9)
    #expect(replay.record?.state == .working)
}

@Test func grokStopAfterSessionEndStaysEndedInEitherArrivalOrder() throws {
    let stopFirst = GrokReplay()
    try stopFirst.send("UserPromptSubmit")
    try stopFirst.send("Stop")
    try stopFirst.send("SessionEnd", advance: 0)
    #expect(stopFirst.record == nil)

    let endFirst = GrokReplay()
    try endFirst.send("UserPromptSubmit")
    try endFirst.send("SessionEnd")
    try endFirst.send("Stop", advance: 0)
    #expect(endFirst.record == nil)
    try endFirst.send("StopFailure")
    #expect(endFirst.record == nil)
}

@Test func grokToolFailureKeepsWorkingUnlessInterrupted() throws {
    let replay = GrokReplay()
    try replay.send("UserPromptSubmit")
    try replay.send("PostToolUseFailure", #","toolName":"run_terminal_command""#)
    #expect(replay.record?.state == .working)
    try replay.send("PostToolUseFailure", #","is_interrupt":true"#)
    #expect(replay.record?.state == .idle)
}
