import LetItBrewCore
import Testing
@testable import LetItBrewAppCore

@Suite struct WelcomeShelfTests {
    private func item(_ agent: AgentID, in grid: WelcomeAgentGrid) -> AgentShelfItem? {
        grid.shelf.first { $0.agent == agent }
    }

    @Test func showsEveryAgentInTheUsualOrder() {
        let grid = WelcomeAgentGrid(detected: [.kimi], connected: [.claude])
        #expect(grid.shelf.map(\.agent)
            == [.claude, .codex, .opencode, .copilot, .pi, .cursor, .antigravity, .qwen, .kimi])
    }

    @Test func aSelectedAgentIsTickedOutlinedAndCanBeClicked() {
        let codex = item(.codex, in: WelcomeAgentGrid(detected: [.codex], connected: []))
        #expect(codex?.status == "Selected")
        #expect(codex?.mark == .tick)
        #expect(codex?.isOutlined == true)
        #expect(codex?.isEnabled == true)
    }

    @Test func anUnselectedAgentIsAvailableWithAnEmptyRing() {
        var grid = WelcomeAgentGrid(detected: [.codex], connected: [])
        grid.toggle(.codex)
        let codex = item(.codex, in: grid)
        #expect(codex?.status == "Available")
        #expect(codex?.mark == .ring)
        #expect(codex?.isOutlined == false)
        #expect(codex?.isEnabled == true)
    }

    @Test func anAgentConnectedBeforeWelcomeIsLocked() {
        let claude = item(.claude, in: WelcomeAgentGrid(detected: [.claude], connected: [.claude]))
        #expect(claude?.status == "Connected")
        #expect(claude?.mark == .lock)
        #expect(claude?.isOutlined == false)
        #expect(claude?.isEnabled == false)
    }

    @Test func aMissingAgentIsUnmarkedAndCannotBeClicked() {
        let kimi = item(.kimi, in: WelcomeAgentGrid(detected: [.claude], connected: []))
        #expect(kimi?.status == "Not found")
        #expect(kimi?.mark == nil)
        #expect(kimi?.isOutlined == false)
        #expect(kimi?.isEnabled == false)
    }
}

@Suite struct SettingsShelfTests {
    private func item(
        isWatched: Bool,
        _ state: AgentConnectionState,
        disposition: AgentConnectionDisposition = .managed,
        details: [String] = []
    ) -> AgentShelfItem {
        .watching(.antigravity, isWatched: isWatched, state: state, disposition: disposition, details: details)
    }

    @Test func aConnectedAgentIsLockedOutlinedAndStillDisconnects() {
        let antigravity = item(isWatched: true, .connected)
        #expect(antigravity.status == "Connected")
        #expect(antigravity.mark == .lock)
        #expect(antigravity.isOutlined)
        #expect(antigravity.isEnabled)
        #expect(antigravity.help == "Disconnect Antigravity")
        #expect(antigravity.spokenStatus == "Connected")
    }

    @Test func anUnwatchedAgentOffersToConnectWhateverItsHooksSay() {
        for state in [AgentConnectionState.connected, .actionNeeded, .connecting] {
            let antigravity = item(isWatched: false, state)
            #expect(antigravity.status == "Connect")
            #expect(antigravity.mark == nil)
            #expect(!antigravity.isOutlined)
            #expect(antigravity.isEnabled)
            #expect(antigravity.help == "Connect Antigravity")
            #expect(antigravity.spokenStatus == "Not watched")
        }
    }

    @Test func aConnectingAgentIsChecking() {
        let antigravity = item(isWatched: true, .connecting)
        #expect(antigravity.state == .checking)
        #expect(antigravity.status == "Checking…")
        #expect(antigravity.mark == nil)
    }

    @Test(arguments: [
        (AgentConnectionState.actionNeeded, "Action needed"),
        (.couldNotConnect, "Couldn’t connect"),
    ])
    func anAgentThatNeedsAttentionSaysSoAndExplainsWhy(state: AgentConnectionState, status: String) {
        let antigravity = item(isWatched: true, state, details: ["Fix the file.", "More."])
        #expect(antigravity.needsAttention)
        #expect(antigravity.status == status)
        #expect(antigravity.help == "Fix the file.")
        #expect(antigravity.spokenStatus == "Fix the file.")
        #expect(antigravity.mark == nil)
        #expect(antigravity.isOutlined)
    }

    @Test func aFailedDisconnectIsReportedOnTheUnwatchedAgent() {
        let antigravity = item(
            isWatched: false,
            .couldNotConnect,
            disposition: .disconnectFailed,
            details: ["Permission denied."]
        )
        #expect(antigravity.needsAttention)
        #expect(antigravity.status == "Couldn’t disconnect")
        #expect(antigravity.help == "Permission denied.")
        #expect(!antigravity.isOutlined)
    }
}
