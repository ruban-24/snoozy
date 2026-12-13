import Foundation
import LetItBrewCore

/// Earlier versions of Snoozy connected Gemini CLI, which Antigravity replaced. Each
/// launch removes those hooks while the registry still records them or Gemini CLI's
/// settings still hold one, whatever the person chose for Antigravity.
public enum LegacyGeminiCleanup {
    public static func isNeeded(registry: AgentDiskRegistry, settings: Data?) -> Bool {
        if case .valid(let recorded?) = registry,
           recorded.retiredTargets[GeminiHooks.retiredAgentKey] != nil {
            return true
        }
        return GeminiHooks.holdsOurHooks(settings)
    }
}
