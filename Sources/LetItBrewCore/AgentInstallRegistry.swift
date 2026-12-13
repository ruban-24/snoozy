import Foundation

public struct AgentInstallRegistry: Codable, Equatable, Sendable {
    public static let schemaVersion = 1
    /// Agents Snoozy no longer supports. Their recorded targets are kept, and written
    /// back unchanged, until their old hooks have been removed.
    public static let retiredAgentKeys: Set<String> = [GeminiHooks.retiredAgentKey]
    public let version: Int
    public var targets: [AgentID: String]
    public var retiredTargets: [String: String] = [:]
    public init(targets: [AgentID: String] = [:], version: Int = schemaVersion) throws {
        guard version == Self.schemaVersion else { throw AgentInstallRegistryError.unsupportedVersion }
        for path in targets.values where !path.hasPrefix("/") { throw AgentInstallRegistryError.invalidPath(path) }
        self.version = version
        self.targets = Dictionary(uniqueKeysWithValues: targets.map { ($0.key, URL(fileURLWithPath: $0.value).standardizedFileURL.path) })
    }
    enum CodingKeys: String, CodingKey { case version, targets }
    struct TargetKey: CodingKey { var stringValue: String; init?(stringValue: String) { self.stringValue = stringValue }; var intValue: Int? { nil }; init?(intValue: Int) { nil } }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        var targetsContainer = c.nestedContainer(keyedBy: TargetKey.self, forKey: .targets)
        for agent in AgentID.allCases where targets[agent] != nil {
            try targetsContainer.encode(targets[agent]!, forKey: TargetKey(stringValue: agent.rawValue)!)
        }
        for key in retiredTargets.keys.sorted() {
            try targetsContainer.encode(retiredTargets[key]!, forKey: TargetKey(stringValue: key)!)
        }
    }
    public init(from decoder: Decoder) throws {
        let raw = try decoder.container(keyedBy: TargetKey.self)
        guard Set(raw.allKeys.map(\.stringValue)) == Set([CodingKeys.version.rawValue, CodingKeys.targets.rawValue]) else {
            throw AgentInstallRegistryError.invalidSchema
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let t = try c.nestedContainer(keyedBy: TargetKey.self, forKey: .targets)
        var values: [AgentID: String] = [:]
        var retired: [String: String] = [:]
        for key in t.allKeys {
            if Self.retiredAgentKeys.contains(key.stringValue) {
                let path = try t.decode(String.self, forKey: key)
                guard path.hasPrefix("/") else { throw AgentInstallRegistryError.invalidPath(path) }
                retired[key.stringValue] = URL(fileURLWithPath: path).standardizedFileURL.path
                continue
            }
            guard let agent = AgentID(rawValue: key.stringValue) else { throw AgentInstallRegistryError.invalidAgent(key.stringValue) }
            values[agent] = try t.decode(String.self, forKey: key)
        }
        try self.init(targets: values, version: try c.decode(Int.self, forKey: .version))
        retiredTargets = retired
    }
}
public enum AgentInstallRegistryError: Error, Equatable { case unsupportedVersion, invalidPath(String), invalidSchema, invalidAgent(String) }
