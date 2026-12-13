import Testing
@testable import LetItBrewAppCore

@Test func closedLidModeIsOnForANewUser() {
    withTemporaryDefaults { defaults, _ in
        #expect(ClosedLidPreference.isEnabled(in: defaults))
    }
}

@Test(arguments: [false, true])
func aSavedClosedLidChoiceIsKept(enabled: Bool) {
    withTemporaryDefaults { defaults, _ in
        defaults.set(enabled, forKey: "keepWorkingWithLidClosed")
        #expect(ClosedLidPreference.isEnabled(in: defaults) == enabled)
    }
}
