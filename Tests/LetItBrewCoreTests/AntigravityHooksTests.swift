import Foundation
import Testing
@testable import LetItBrewCore

private let cli = "/opt/snoozy"

private func object(_ data: Data?) throws -> [String: Any] {
    let data = try #require(data)
    return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func shell(_ command: String) throws -> (status: Int32, stdout: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", command]
    process.environment = [:]
    let input = Pipe()
    let output = Pipe()
    process.standardInput = input
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()
    try input.fileHandleForWriting.close()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
}

@Test func antigravityHooksLiveInItsConfigFolder() {
    #expect(AntigravityHooks.hooksURL(home: URL(fileURLWithPath: "/Users/me")).path
        == "/Users/me/.gemini/config/hooks.json")
}

@Test func antigravityBundleIsNamedSnoozyAndUsesEachEventsShape() throws {
    let root = try object(AntigravityHooks.install(into: nil, cliPath: cli))
    #expect(Array(root.keys) == ["snoozy"])
    let bundle = try #require(root["snoozy"] as? [String: Any])
    #expect(bundle["enabled"] as? Bool == true)
    #expect(Set(bundle.keys) == Set(AntigravityHooks.events + ["enabled"]))
    for event in ["PreToolUse", "PostToolUse"] {
        let groups = try #require(bundle[event] as? [[String: Any]])
        #expect(groups.count == 1)
        #expect(groups[0]["matcher"] as? String == "*")
        let handler = try #require((groups[0]["hooks"] as? [[String: Any]])?.first)
        #expect(handler["type"] as? String == "command")
        #expect(handler["timeout"] as? Int == 5)
    }
    for event in ["SessionStart", "PreInvocation", "PostInvocation", "Stop"] {
        let handlers = try #require(bundle[event] as? [[String: Any]])
        #expect(handlers.count == 1)
        #expect(handlers[0]["matcher"] == nil)
        let command = try #require(handlers[0]["command"] as? String)
        #expect(command.hasPrefix("/bin/sh -c '"))
        #expect(command.hasSuffix("' # \(AntigravityHooks.marker)"))
        #expect(command.contains("hook antigravity \(event) >/dev/null 2>&1"))
    }
}

@Test func antigravityKeepsEveryOtherBundleAndRemovesOnlyItsOwn() throws {
    let foreign = Data(#"{"mine":{"enabled":true,"Stop":[{"type":"command","command":"true"}]},"note":[1,2]}"#.utf8)
    let once = try AntigravityHooks.install(into: foreign, cliPath: cli)
    let twice = try AntigravityHooks.install(into: once, cliPath: cli)
    #expect(try object(once) as NSDictionary == object(twice) as NSDictionary)
    var expected = try object(foreign)
    expected["snoozy"] = try object(once)["snoozy"]
    #expect(try object(once) as NSDictionary == expected as NSDictionary)

    let removed = try AntigravityHooks.remove(from: twice)
    #expect(try object(removed) as NSDictionary == object(foreign) as NSDictionary)
    #expect(AntigravityHooks.report(for: removed, cliPath: cli).isAbsent)
    #expect(try AntigravityHooks.remove(from: AntigravityHooks.install(into: nil, cliPath: cli)) == nil)
    #expect(try AntigravityHooks.remove(from: foreign).map { try object($0) as NSDictionary }
        == object(foreign) as NSDictionary)
}

@Test func antigravityRefusesAFileItCannotReadOrABundleItDidNotWrite() {
    for bytes in ["", "[]", "{", "// note\n{}", #"{"snoozy":1}"#,
                  #"{"snoozy":{"enabled":true,"Stop":[{"type":"command","command":"theirs"}]}}"#] {
        #expect(throws: ClaudeHooks.SettingsUnreadable.self) {
            try AntigravityHooks.install(into: Data(bytes.utf8), cliPath: cli)
        }
        #expect(throws: ClaudeHooks.SettingsUnreadable.self) {
            try AntigravityHooks.remove(from: Data(bytes.utf8))
        }
        #expect(!AntigravityHooks.report(for: Data(bytes.utf8), cliPath: cli).isHealthy)
    }
    #expect(throws: ClaudeHooks.RelativeCLIPath.self) {
        try AntigravityHooks.install(into: nil, cliPath: "relative/snoozy")
    }
}

@Test func antigravityReportsAnOutdatedOrDisabledBundleAsRepairable() throws {
    let installed = try AntigravityHooks.install(into: nil, cliPath: cli)
    #expect(AntigravityHooks.report(for: installed, cliPath: cli).isHealthy)
    #expect(AntigravityHooks.report(for: nil, cliPath: cli).isAbsent)

    let moved = AntigravityHooks.report(for: installed, cliPath: "/moved/snoozy")
    #expect(moved.stale == Set(AntigravityHooks.events))
    #expect(!moved.isAbsent)

    var root = try object(installed)
    var bundle = try #require(root["snoozy"] as? [String: Any])
    bundle["enabled"] = false
    root["snoozy"] = bundle
    let disabled = try JSONSerialization.data(withJSONObject: root)
    #expect(!AntigravityHooks.report(for: disabled, cliPath: cli).isHealthy)
    #expect(!AntigravityHooks.report(for: disabled, cliPath: cli).isAbsent)

    // A bundle from an earlier build: one event, no reply, no shell wrapper.
    let older = Data(#"""
    {"other":{"enabled":true},"snoozy":{"enabled":true,"Stop":[{"type":"command","timeout":5,
    "command":"'/opt/snoozy' hook antigravity Stop # __snoozy_antigravity_hook"}]}}
    """#.utf8)
    let report = AntigravityHooks.report(for: older, cliPath: cli)
    #expect(report.stale == ["Stop"])
    #expect(!report.isHealthy && !report.isAbsent)
    let refreshed = try AntigravityHooks.install(into: older, cliPath: cli)
    #expect(AntigravityHooks.report(for: refreshed, cliPath: cli).isHealthy)
    #expect(try object(refreshed)["other"] as? NSDictionary == ["enabled": true])
}

@Test func antigravityCommandsPrintOnlyWhatAntigravityExpectsAndAlwaysSucceed() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("letitbrew-antigravity-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let helper = directory.appendingPathComponent("helper")
    let log = directory.appendingPathComponent("log")
    try "#!/bin/sh\necho \"$@\" >> '\(log.path)'\necho noisy\nexit 7\n"
        .write(to: helper, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)

    let expected = [
        "SessionStart": "{}\n", "PreInvocation": "{}\n", "PostInvocation": "{}\n",
        "PreToolUse": "", "PostToolUse": "{}\n", "Stop": "{\"decision\":\"\"}\n",
    ]
    for event in AntigravityHooks.events {
        let result = try shell(AntigravityHooks.hookCommand(event: event, cliPath: helper.path))
        #expect(result.status == 0, "\(event)")
        #expect(result.stdout == expected[event], "\(event)")
    }
    #expect(try String(contentsOf: log, encoding: .utf8)
        == AntigravityHooks.events.map { "hook antigravity \($0)\n" }.joined())
}

// Payloads as agy 1.5.30 sent them on 2026-12-13, with paths shortened.
private let agyPreToolUse = #"""
{"conversationId":"cd84","rootConversationId":"cd84","cwd":"/work/app","hookEventName":"PreToolUse",
"stepIdx":2,"toolCall":{"args":{"Path":"/work/app/a.txt"},"id":"call_1","name":"read_file"},
"workspacePaths":["/work/app"],"lastUserInput":"Read a.txt","modelName":"m"}
"""#
private let agyStop = #"""
{"conversationId":"cd84","rootConversationId":"cd84","continuationActive":false,"cwd":"/work/app",
"error":"","executionNum":0,"fullyIdle":true,"hookEventName":"Stop","terminationReason":"NO_TOOL_CALL",
"workspacePaths":["/work/app"]}
"""#

private func payload(_ json: String) throws -> HookPayload {
    try JSONDecoder().decode(HookPayload.self, from: Data(json.utf8))
}

@Test func antigravityPayloadNamesItsConversationToolAndFolder() throws {
    let tool = try payload(agyPreToolUse)
    #expect(tool.sessionId == "cd84")
    #expect(tool.rootConversationId == "cd84")
    #expect(tool.toolName == "read_file")
    #expect(tool.cwd == "/work/app")
    let stop = try payload(agyStop)
    #expect(stop.fullyIdle == true)
    #expect(stop.continuationActive == false)
    #expect(stop.backgroundWork == .none)
    let noCwd = try payload(#"{"conversationId":"c","cwd":"","workspacePaths":["/work/app"]}"#)
    #expect(noCwd.cwd == "/work/app")
}

@Test func antigravityIgnoresChildConversations() throws {
    let root = try payload(agyStop)
    #expect(root.recordID(agent: .antigravity, event: "Stop")
        == HookRecordID(agent: .antigravity, parentID: "cd84")?.encoded)
    let child = try payload(#"{"conversationId":"kid","rootConversationId":"cd84"}"#)
    #expect(child.recordID(agent: .antigravity, event: "Stop") == nil)
    let unrooted = try payload(#"{"conversationId":"cd84"}"#)
    #expect(unrooted.recordID(agent: .antigravity, event: "Stop") != nil)
}

@Test func antigravityStopEndsWorkOnlyWhenNothingElseRuns() throws {
    #expect(try payload(#"{"fullyIdle":false}"#).backgroundWork == .agent)
    #expect(try payload(#"{"continuationActive":true,"fullyIdle":true}"#).backgroundWork == .agent)
    #expect(try payload(#"{"fullyIdle":true,"continuationActive":false}"#).backgroundWork == .none)
}

@Test func antigravityRunReplaysFromStartToIdle() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("letitbrew-agy-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storage = SessionStorage(directory: directory)
    var clock: TimeInterval = 1_000
    let id = try #require(HookRecordID(agent: .antigravity, parentID: "cd84")?.encoded)
    func send(_ event: String, _ extra: String = "") throws -> SessionRecord? {
        clock += 1
        let json = #"{"conversationId":"cd84","rootConversationId":"cd84","cwd":"/work/app""# + extra + "}"
        try HookSessionUpdater.apply(
            event: event, payload: payload(json), agent: .antigravity, agentPID: nil,
            observedAt: Date(timeIntervalSince1970: clock), storage: storage
        )
        return storage.load(id: id)
    }
    #expect(try send("SessionStart")?.state == .idle)
    #expect(try send("PreInvocation")?.state == .working)
    #expect(try send("PreToolUse", #","toolCall":{"name":"read_file"}"#)?.state == .working)
    #expect(try send("PostToolUse", #","toolCall":{"name":"read_file"}"#)?.state == .working)
    #expect(try send("PostInvocation")?.state == .working)
    #expect(try send("SessionStart")?.state == .working)
    let helpers = try send("Stop", #","fullyIdle":false,"continuationActive":false"#)
    #expect(helpers?.state == .working)
    #expect(helpers?.detail == SessionWorkDetail.backgroundAgent)
    #expect(try send("Stop", #","fullyIdle":true,"continuationActive":false"#)?.state == .idle)
    #expect(try send("PostInvocation")?.state == .idle)
    #expect(try send("PostToolUse")?.state == .idle)
    #expect(try send("PreInvocation")?.state == .working)
}

// agy 1.5.30, 2026-12-13, run by hand: a shell command the person approved, then a
// question. Only `PreToolUse` and `PostToolUse` frame each wait.
@Test func antigravityQuestionWaitsUntilAnsweredButAnApprovalLooksLikeWork() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("letitbrew-agy-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storage = SessionStorage(directory: directory)
    var clock: TimeInterval = 1_000
    let id = try #require(HookRecordID(agent: .antigravity, parentID: "6fc3")?.encoded)
    func send(_ event: String, _ extra: String = "", after seconds: TimeInterval = 1) throws -> SessionRecord? {
        clock += seconds
        let json = #"{"conversationId":"6fc3","rootConversationId":"6fc3","cwd":"/work""# + extra + "}"
        try HookSessionUpdater.apply(
            event: event, payload: payload(json), agent: .antigravity, agentPID: nil,
            observedAt: Date(timeIntervalSince1970: clock), storage: storage
        )
        return storage.load(id: id)
    }
    let command = #","toolCall":{"name":"run_command","args":{"CommandLine":"echo hello > c.txt"}}"#
    #expect(try send("PreInvocation")?.state == .working)
    #expect(try send("PreToolUse", command)?.state == .working)
    #expect(try send("PostToolUse", command, after: 10)?.state == .working)
    #expect(try send("Stop", #","fullyIdle":true,"continuationActive":false"#)?.state == .idle)

    let question = #","toolCall":{"name":"ask_question","args":{"questions":[{"question":"Colour?"}]}}"#
    #expect(try send("PreInvocation")?.state == .working)
    let asked = try send("PreToolUse", question)
    #expect(asked?.state == .waiting)
    #expect(asked?.detail == SessionWaitDetail.question)
    #expect(try send("PostToolUse", question, after: 5)?.state == .working)
    #expect(try send("PostInvocation")?.state == .working)
    #expect(try send("Stop", #","fullyIdle":true,"continuationActive":false,"terminationReason":"NO_TOOL_CALL""#)?.state == .idle)
}

@Test func legacyGeminiHooksAreFoundAndRemovedWithoutTouchingTheRest() throws {
    #expect(GeminiHooks.settingsURL(home: URL(fileURLWithPath: "/Users/me"), environment: [:]).path
        == "/Users/me/.gemini/settings.json")
    #expect(GeminiHooks.settingsURL(home: URL(fileURLWithPath: "/Users/me"), environment: ["GEMINI_CLI_HOME": "/alt"]).path
        == "/alt/.gemini/settings.json")
    // Settings as Snoozy 2.0's Gemini CLI adapter wrote them.
    let legacy = Data(#"""
    {"theme":"dark","hooks":{
    "AfterAgent":[{"hooks":[{"type":"command","command":"mine"}]},
    {"hooks":[{"type":"command","name":"Snoozy","timeout":5000,"command":"c='/Applications/Snoozy.app/Contents/Helpers/snoozy'; [ -x \"$c\" ] || c='/Applications/Snoozy.app/Contents/Helpers/snoozy'; \"$c\" hook gemini Stop >/dev/null 2>&1; : # __snoozy_gemini_hook"}]}],
    "SessionEnd":[{"hooks":[{"type":"command","name":"Snoozy","timeout":5000,"command":"c='/x'; \"$c\" hook gemini SessionEnd >/dev/null 2>&1; : # __snoozy_gemini_hook"}]}]}}
    """#.utf8)
    #expect(GeminiHooks.holdsOurHooks(legacy))
    let cleaned = try GeminiHooks.remove(from: legacy)
    #expect(!GeminiHooks.holdsOurHooks(cleaned))
    #expect(try object(cleaned) as NSDictionary == [
        "theme": "dark",
        "hooks": ["AfterAgent": [["hooks": [["type": "command", "command": "mine"]]]]],
    ] as NSDictionary)
    #expect(!GeminiHooks.holdsOurHooks(nil))
    #expect(!GeminiHooks.holdsOurHooks(Data("{ broken".utf8)))
    #expect(!GeminiHooks.holdsOurHooks(Data(#"{"hooks":{"Stop":[{"hooks":[{"command":"mine"}]}]}}"#.utf8)))
}

@Test func aRegistryFromBeforeGeminiWasRetiredStillLoadsAndKeepsItsRecord() throws {
    let old = Data(#"{"version":1,"targets":{"claude":"/Users/me/.claude/settings.json","gemini":"/alt/.gemini/settings.json"}}"#.utf8)
    var registry = try JSONDecoder().decode(AgentInstallRegistry.self, from: old)
    #expect(registry.targets == [.claude: "/Users/me/.claude/settings.json"])
    #expect(registry.retiredTargets == ["gemini": "/alt/.gemini/settings.json"])
    let saved = try JSONDecoder().decode(AgentInstallRegistry.self, from: JSONEncoder().encode(registry))
    #expect(saved == registry)
    registry.retiredTargets.removeValue(forKey: "gemini")
    let cleared = try object(JSONEncoder().encode(registry))
    #expect((cleared["targets"] as? [String: String]) == ["claude": "/Users/me/.claude/settings.json"])

    #expect(throws: AgentInstallRegistryError.invalidAgent("nope")) {
        try JSONDecoder().decode(AgentInstallRegistry.self, from: Data(#"{"version":1,"targets":{"nope":"/x"}}"#.utf8))
    }
    #expect(throws: AgentInstallRegistryError.invalidPath("relative")) {
        try JSONDecoder().decode(AgentInstallRegistry.self, from: Data(#"{"version":1,"targets":{"gemini":"relative"}}"#.utf8))
    }
}
