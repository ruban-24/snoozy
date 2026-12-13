import Foundation
import Testing
@testable import LetItBrewAppCore
@testable import LetItBrewCore

private let ourHook = Data(#"{"hooks":{"AfterAgent":[{"hooks":[{"type":"command","command":"x; : # __snoozy_gemini_hook"}]}]}}"#.utf8)
private let theirHook = Data(#"{"hooks":{"AfterAgent":[{"hooks":[{"type":"command","command":"mine"}]}]}}"#.utf8)

@Test func legacyGeminiCleanupRunsOnlyWhileSomethingIsLeft() throws {
    let recorded = try JSONDecoder().decode(
        AgentInstallRegistry.self,
        from: Data(#"{"version":1,"targets":{"gemini":"/alt/.gemini/settings.json"}}"#.utf8)
    )
    #expect(LegacyGeminiCleanup.isNeeded(registry: .valid(recorded), settings: nil))
    #expect(LegacyGeminiCleanup.isNeeded(registry: .valid(nil), settings: ourHook))
    #expect(LegacyGeminiCleanup.isNeeded(registry: .invalid("bad"), settings: ourHook))
    #expect(!LegacyGeminiCleanup.isNeeded(registry: .valid(nil), settings: theirHook))
    #expect(!LegacyGeminiCleanup.isNeeded(registry: .valid(try AgentInstallRegistry(targets: [.claude: "/c.json"])), settings: nil))
    #expect(!LegacyGeminiCleanup.isNeeded(registry: .invalid("bad"), settings: nil))
}
