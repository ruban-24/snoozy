import Foundation

func withTemporaryDefaults(_ body: (_ defaults: UserDefaults, _ suiteName: String) throws -> Void) rethrows {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("LetItBrewAppCoreTests-\(UUID().uuidString)", isDirectory: true)
    let suiteName = directory.appendingPathComponent("defaults").path
    let defaults = UserDefaults(suiteName: suiteName)!
    defer {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: directory)
    }
    try body(defaults, suiteName)
}
