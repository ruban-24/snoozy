import Foundation

public enum ClosedLidPreference {
    public static let key = "keepWorkingWithLidClosed"

    public static func isEnabled(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: key) == nil ? true : defaults.bool(forKey: key)
    }
}
