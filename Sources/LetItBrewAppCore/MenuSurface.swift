import CoreGraphics

public enum MenuSurface: Equatable, Sendable {
    case menu
    case notch
}

public enum MenuSection: Hashable, Sendable {
    case header
    case keepAwake
    case notices
    case board
    case alertsTip
    case footer
}

public enum MenuSectionOrderPolicy {
    public static let sections: [MenuSection] = [.header, .keepAwake, .notices, .board, .alertsTip, .footer]
}
