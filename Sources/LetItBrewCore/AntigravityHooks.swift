import Foundation

/// Antigravity reads `~/.gemini/config/hooks.json`, whose top-level keys are named
/// hook bundles. Snoozy owns only its `snoozy` bundle and keeps every other key.
public enum AntigravityHooks {
    public static let marker = "__snoozy_antigravity_hook"
    public static let bundleName = "snoozy"

    public static let events = [
        "SessionStart", "PreInvocation", "PostInvocation", "PreToolUse", "PostToolUse", "Stop",
    ]

    static let toolEvents: Set<String> = ["PreToolUse", "PostToolUse"]
    static let timeout = 5

    public static func hooksURL(
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        home.appendingPathComponent(".gemini", isDirectory: true)
            .appendingPathComponent("config", isDirectory: true)
            .appendingPathComponent("hooks.json")
    }

    /// Antigravity treats any JSON from `PreToolUse`, even `{}`, as a decision that
    /// overrides its own reviewer, so that event prints nothing. `Stop` needs an
    /// empty decision, and every other event an empty object.
    static func reply(for event: String) -> String? {
        switch event {
        case "PreToolUse": nil
        case "Stop": #"{"decision":""}"#
        default: "{}"
        }
    }

    /// Hosts that split the command into arguments need an executable first, so the
    /// shell is spelled out; the marker then lands in `$0` and `$1`, where it is inert.
    public static func hookCommand(event: String, cliPath: String) throws -> String {
        guard cliPath.hasPrefix("/") else { throw ClaudeHooks.RelativeCLIPath(cliPath) }
        let reply = reply(for: event).map { "printf '\($0)\\n'; " } ?? ""
        let script = reply
            + "c=\(ClaudeHooks.shellSingleQuoted(cliPath)); "
            + "[ -x \"$c\" ] || c=\(ClaudeHooks.shellSingleQuoted(ClaudeHooks.fallbackCLIPath)); "
            + "\"$c\" hook antigravity \(event) >/dev/null 2>&1; :"
        return "/bin/sh -c \(ClaudeHooks.shellSingleQuoted(script)) # \(marker)"
    }

    static func bundle(cliPath: String) throws -> [String: Any] {
        var bundle: [String: Any] = ["enabled": true]
        for event in events {
            let handler: [String: Any] = [
                "type": "command",
                "command": try hookCommand(event: event, cliPath: cliPath),
                "timeout": timeout,
            ]
            bundle[event] = toolEvents.contains(event)
                ? [["matcher": "*", "hooks": [handler]] as [String: Any]]
                : [handler]
        }
        return bundle
    }

    private static func ownedCommands(in value: Any) -> [String] {
        if let command = value as? String {
            return command.hasSuffix(" # \(marker)") ? [command] : []
        }
        if let array = value as? [Any] { return array.flatMap(ownedCommands) }
        if let object = value as? [String: Any] { return object.values.flatMap(ownedCommands) }
        return []
    }

    /// Antigravity rejects a malformed file whole, so anything that does not parse
    /// as an object, or a `snoozy` key Snoozy did not write, is refused untouched.
    private static func parse(_ data: Data?) throws -> (root: [String: Any], ours: [String: Any]?) {
        guard let data else { return ([:], nil) }
        guard let parsed = try? JSONSerialization.jsonObject(with: data),
              let root = parsed as? [String: Any] else { throw ClaudeHooks.SettingsUnreadable() }
        guard let existing = root[bundleName] else { return (root, nil) }
        guard let bundle = existing as? [String: Any], !ownedCommands(in: bundle).isEmpty else {
            throw ClaudeHooks.SettingsUnreadable(event: bundleName)
        }
        return (root, bundle)
    }

    public static func install(into data: Data?, cliPath: String) throws -> Data {
        var root = try parse(data).root
        root[bundleName] = try bundle(cliPath: cliPath)
        return try ClaudeHooks.serialize(root)
    }

    /// Returns nil when the bundle was the file's only content, so the file is removed.
    public static func remove(from data: Data?) throws -> Data? {
        var root = try parse(data).root
        root.removeValue(forKey: bundleName)
        return root.isEmpty ? nil : try ClaudeHooks.serialize(root)
    }

    public static func report(for data: Data?, cliPath: String) -> HookInstallReport {
        var report = HookInstallReport()
        guard let ours = (try? parse(data))?.ours,
              let expected = try? bundle(cliPath: cliPath) else {
            report.missing = Set(events)
            return report
        }
        for (key, value) in ours where key != "enabled" && !events.contains(key) {
            if !ownedCommands(in: value).isEmpty { report.orphaned.insert(key) }
        }
        let enabled = ours["enabled"] as? Bool == true
        for event in events {
            guard let value = ours[event] else { report.missing.insert(event); continue }
            let owned = ownedCommands(in: value)
            if owned.count > 1 {
                report.duplicated.insert(event)
            } else if enabled, (value as AnyObject).isEqual(expected[event]) {
                report.healthy.insert(event)
            } else if owned.isEmpty {
                report.missing.insert(event)
            } else {
                report.stale.insert(event)
            }
        }
        return report
    }
}
