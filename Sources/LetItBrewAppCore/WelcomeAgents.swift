import Foundation
import LetItBrewCore

public enum WelcomeAgents {
    public static func detected(
        targets: [AgentID: URL],
        otherEvidence: [AgentID: [URL]] = [:],
        directoryExists: (URL) -> Bool,
        pathExists: (URL) -> Bool = { _ in false }
    ) -> [AgentID] {
        AgentID.allCases.filter { agent in
            if let folder = targets[agent].flatMap({ ownFolder(of: agent, target: $0) }),
               directoryExists(folder) {
                return true
            }
            return (otherEvidence[agent] ?? []).contains(where: pathExists)
        }
    }

    /// Places that prove an agent is installed when its hook folder cannot. Grok Build's
    /// terminal tool keeps its own folder. Antigravity keeps its hooks in a folder it
    /// shares with Gemini CLI, so only its own data folder or its command counts.
    public static func otherEvidence(home: URL, environment: [String: String] = [:]) -> [AgentID: [URL]] {
        [
            .cursor: [GrokHooks.homeURL(home: home, environment: environment)],
            .antigravity: [
                home.appendingPathComponent(".gemini/antigravity-cli", isDirectory: true),
                home.appendingPathComponent(".local/bin/agy"),
                URL(fileURLWithPath: "/opt/homebrew/bin/agy"),
                URL(fileURLWithPath: "/usr/local/bin/agy"),
            ],
        ]
    }

    private static func ownFolder(of agent: AgentID, target: URL) -> URL? {
        let folder = target.deletingLastPathComponent()
        switch agent {
        case .copilot, .opencode, .pi:
            return folder.deletingLastPathComponent()
        case .claude, .codex, .cursor, .qwen, .kimi:
            return folder
        case .antigravity:
            return nil
        }
    }
}

public struct WelcomeAgentGrid: Equatable, Sendable {
    public struct Tile: Equatable, Sendable {
        public let agent: AgentID
        public let isFound: Bool
        public let isConnected: Bool
        public let isSelected: Bool
    }

    private let detected: Set<AgentID>
    private var connected: Set<AgentID>
    private var selected: Set<AgentID>

    public init(detected: [AgentID], connected: Set<AgentID>) {
        self.detected = Set(detected)
        self.connected = connected
        selected = self.detected.union(connected)
    }

    private var found: Set<AgentID> { detected.union(connected) }

    public var tiles: [Tile] {
        AgentID.allCases.map {
            Tile(
                agent: $0,
                isFound: found.contains($0),
                isConnected: connected.contains($0),
                isSelected: selected.contains($0)
            )
        }
    }

    public var hasNoAgents: Bool { found.isEmpty }

    public var toConnect: [AgentID] {
        AgentID.allCases.filter { selected.contains($0) && !connected.contains($0) }
    }

    public var primaryTitle: String {
        switch toConnect.count {
        case 0: "Continue"
        case 1: "Connect 1 agent"
        case let count: "Connect \(count) agents"
        }
    }

    public mutating func update(connected: Set<AgentID>) {
        self.connected = connected
        selected = selected.intersection(found).union(connected)
    }

    public mutating func toggle(_ agent: AgentID) {
        guard found.contains(agent), !connected.contains(agent) else { return }
        if selected.contains(agent) {
            selected.remove(agent)
        } else {
            selected.insert(agent)
        }
    }
}
