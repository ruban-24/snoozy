import Foundation

/// Grok Build's terminal tool, `grok`, reads every `*.json` in `$GROK_HOME/hooks`
/// (default `~/.grok/hooks`). Snoozy owns the whole of `snoozy.json` there. Its
/// events reach the hook command as agent `cursor`, the same Grok Build row as the
/// desktop app's `~/.cursor/hooks.json`.
public enum GrokHooks {
    public static let marker = "__snoozy_grok_hook"
    public static let reportKey = "grok hooks"

    public static let events = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse",
        "PostToolUseFailure", "Notification", "Stop", "StopFailure", "SessionEnd",
    ]

    static let matcherEvents: Set<String> = ["PreToolUse", "PostToolUse", "PostToolUseFailure"]

    public static func homeURL(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        environment["GROK_HOME"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
            ?? home.appendingPathComponent(".grok", isDirectory: true)
    }

    public static func hooksURL(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        homeURL(home: home, environment: environment)
            .appendingPathComponent("hooks", isDirectory: true)
            .appendingPathComponent("snoozy.json")
    }

    /// The shell guard that keeps a hook Grok replays from another agent's file from
    /// recording the session twice. It applies only while Snoozy's grok file is
    /// installed, because until then that replay is all that tracks grok.
    static let replayGuard = "[ -n \"$GROK_HOOK_EVENT\" ] "
        + "&& /usr/bin/grep -qs \(marker) \"${GROK_HOME:-$HOME/.grok}/hooks/snoozy.json\" && exit 0; "

    public static func hookCommand(event: String, cliPath: String) throws -> String {
        guard cliPath.hasPrefix("/") else { throw ClaudeHooks.RelativeCLIPath(cliPath) }
        return "c=\(ClaudeHooks.shellSingleQuoted(cliPath)); "
            + "[ -x \"$c\" ] || c=\(ClaudeHooks.shellSingleQuoted(ClaudeHooks.fallbackCLIPath)); "
            + "\"$c\" hook cursor \(event) >/dev/null 2>&1; "
            + HookFile.ownershipComment(marker: marker)
    }

    static func generated(cliPath: String) throws -> Data {
        var hooks: [String: Any] = [:]
        for event in events {
            var group: [String: Any] = ["hooks": [[
                "type": "command",
                "command": try hookCommand(event: event, cliPath: cliPath),
                "timeout": 5,
            ] as [String: Any]]]
            if matcherEvents.contains(event) { group["matcher"] = ".*" }
            hooks[event] = [group]
        }
        return try ClaudeHooks.serialize(["hooks": hooks])
    }

    static func isOwned(_ data: Data) -> Bool {
        String(decoding: data, as: UTF8.self).contains(marker)
    }

    /// Replaces a file Snoozy wrote, and refuses one it did not.
    public static func install(into data: Data?, cliPath: String) throws -> Data {
        if let data, !isOwned(data) { throw ClaudeHooks.SettingsUnreadable() }
        return try generated(cliPath: cliPath)
    }

    /// Returns nil to delete a file Snoozy wrote. A file it did not write is returned
    /// unchanged and left alone.
    public static func remove(from data: Data?) -> Data? {
        guard let data, !isOwned(data) else { return nil }
        return data
    }

    public static func report(for data: Data?, cliPath: String) -> HookInstallReport {
        var report = HookInstallReport()
        guard let data, isOwned(data) else {
            report.missing = [reportKey]
            return report
        }
        if let expected = try? generated(cliPath: cliPath),
           let current = try? JSONSerialization.jsonObject(with: data) as? NSDictionary,
           let wanted = try? JSONSerialization.jsonObject(with: expected) as? NSDictionary,
           current == wanted {
            report.healthy = [reportKey]
        } else {
            report.stale = [reportKey]
        }
        return report
    }

    /// What Snoozy finds on grok's side of a Grok Build connection.
    public struct Companion: Equatable, Sendable {
        public var grokIsPresent: Bool
        public var data: Data?

        public init(grokIsPresent: Bool, data: Data?) {
            self.grokIsPresent = grokIsPresent
            self.data = data
        }

        public static let none = Companion(grokIsPresent: false, data: nil)

        /// Grok's file counts while grok is installed, or while a file sits where
        /// Snoozy's goes. Without grok, the desktop app's file alone is the connection.
        public var matters: Bool { grokIsPresent || data != nil }
    }

    /// Grok Build's health: the desktop app's file and, while it matters, grok's
    /// file under `reportKey`. Throws for either file Snoozy cannot safely change.
    public static func connectionReport(
        desktop: Data?, grok: Companion, cliPath: String
    ) throws -> HookInstallReport {
        _ = try CursorHooks.install(into: desktop, cliPath: cliPath)
        var report = CursorHooks.report(for: desktop, cliPath: cliPath)
        guard grok.matters else { return report }
        _ = try install(into: grok.data, cliPath: cliPath)
        let side = self.report(for: grok.data, cliPath: cliPath)
        report.healthy.formUnion(side.healthy)
        report.missing.formUnion(side.missing)
        report.stale.formUnion(side.stale)
        return report
    }
}
