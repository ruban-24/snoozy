import Testing
@testable import LetItBrewAppCore

@Test func canonicalProductLinksAreExact() {
    #expect(ProductLinks.repository.absoluteString
        == "https://github.com/ruban-24/snoozy")
    #expect(ProductLinks.releases.absoluteString
        == "https://github.com/ruban-24/snoozy/releases")
    #expect(ProductLinks.reportIssue.absoluteString
        == "https://github.com/ruban-24/snoozy/issues/new/choose")
    #expect(ProductLinks.privacy.absoluteString
        == "https://github.com/ruban-24/snoozy/blob/main/docs/PRIVACY.md")
}

@Test func verificationFailureNeverSuggestsBypassingGatekeeper() {
    let guidance = OperationRecoveryCatalog.update(
        kind: .verification,
        diagnostic: "signature rejected"
    )
    let copy = ([guidance.summary] + guidance.steps.map(\.text)).joined(separator: " ")
    #expect(!copy.localizedCaseInsensitiveContains("disable Gatekeeper"))
    #expect(guidance.actions.contains(.openURL(ProductLinks.releases)))
    #expect(guidance.actions.contains(.copyDetails("signature rejected")))
}

@Test func everyUninstallStepHasRecoveryGuidance() {
    for step in UninstallStep.allCases {
        let guidance = OperationRecoveryCatalog.uninstall(
            step: step,
            diagnostic: "detail"
        )
        #expect(!guidance.steps.isEmpty)
    }
}

@Test func retainedBundleForHookRetryNeverSuggestsTrashingTheApp() {
    let guidance = OperationRecoveryCatalog.uninstall(
        step: .retainBundleForHookRetry,
        diagnostic: "hooks remain"
    )
    let copy = ([guidance.summary] + guidance.steps.map(\.text)).joined(separator: " ")
    #expect(!copy.localizedCaseInsensitiveContains("Trash"))
    #expect(!guidance.actions.contains(.revealApplication))
}

@Test func cleanupGuidanceDoesNotClaimOnlyOneResourceRemains() {
    for step in [
        UninstallStep.removeClaudeHooks,
        .deleteUserData,
        .clearPreferences,
    ] {
        let guidance = OperationRecoveryCatalog.uninstall(step: step, diagnostic: "detail")
        #expect(!guidance.summary.localizedCaseInsensitiveContains("only"))
    }
}

@Test func preferenceRecoveryPreservesTheCurrentBundleDomainInstruction() {
    let instruction = "Open Terminal and run: defaults delete com.ruban24.letitbrew.dev"
    let guidance = OperationRecoveryCatalog.uninstall(
        step: .clearPreferences,
        failureInstruction: instruction,
        diagnostic: "preferences remained"
    )

    #expect(guidance.steps.contains(RecoveryStep(text: instruction)))
    #expect(!guidance.steps.contains(RecoveryStep(
        text: "Open Terminal and run: defaults delete com.ruban24.letitbrew"
    )))
}

@Test func genuineAppTrashFailureStillExplainsFinderRecovery() {
    let guidance = OperationRecoveryCatalog.uninstall(
        step: .trashBundle,
        diagnostic: "Finder refused"
    )
    let copy = ([guidance.summary] + guidance.steps.map(\.text)).joined(separator: " ")
    #expect(copy.contains("Move only Snoozy.app to the Trash."))
    #expect(guidance.actions.contains(.revealApplication))
}

@Test func leftoverHooksAreRemovedByDisconnectingTheAgentInSettings() {
    let antigravity = OperationRecoveryCatalog.uninstall(step: .removeAntigravityHooks, diagnostic: "detail")
    #expect(antigravity.steps.map(\.text).contains("In Settings → Agents, disconnect Antigravity."))

    let grokBuild = OperationRecoveryCatalog.uninstall(step: .removeCursorHooks, diagnostic: "detail")
    #expect(grokBuild.steps.map(\.text).contains("In Settings → Agents, disconnect Grok Build."))

    let gemini = OperationRecoveryCatalog.uninstall(step: .removeLegacyGeminiHooks, diagnostic: "detail")
    #expect(gemini.title == "Could not remove the old Gemini CLI hook")
    #expect(gemini.steps.map(\.text).contains("Open ~/.gemini/settings.json in a text editor."))

    let retained = OperationRecoveryCatalog.uninstall(step: .retainBundleForHookRetry, diagnostic: "detail")
    #expect(retained.steps.map(\.text).contains("Open Settings → Agents and disconnect each affected agent."))
}
