public enum AgentID: String, CaseIterable, Codable, Sendable {
    case claude
    case codex
    case opencode
    case copilot
    case pi
    case cursor
    case antigravity
    case qwen
    case kimi

    public var ownsWholeConfigurationFile: Bool {
        self == .opencode || self == .pi
    }

    public var tracksSubagentFamilies: Bool {
        self == .claude || self == .codex
    }

    public var displayName: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .opencode: "OpenCode"
        case .copilot: "GitHub Copilot CLI"
        case .pi: "Pi"
        case .cursor: "Grok Build"
        case .antigravity: "Antigravity"
        case .qwen: "Qwen Code"
        case .kimi: "Kimi Code"
        }
    }
}
