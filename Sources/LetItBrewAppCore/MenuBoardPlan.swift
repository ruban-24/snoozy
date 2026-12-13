import CoreGraphics

public enum SessionQuietCue: String, Equatable, Sendable {
    case noUpdate = "No update"

    public init?(_ state: MenuSessionState) {
        switch state {
        case .leaseEnded: self = .noUpdate
        case .working, .monitoring, .waitingForAnswer, .waitingForApproval, .idle: return nil
        }
    }

    static func shared(by sessions: [MenuSessionPresentation]) -> SessionQuietCue? {
        guard let first = sessions.first, sessions.allSatisfy({ $0.state == first.state }) else { return nil }
        return SessionQuietCue(first.state)
    }
}

public enum SessionButtonMetrics {
    public static let height: CGFloat = 20
    public static let spacing: CGFloat = 4
    public static let cueGap: CGFloat = 4
    static let chromeWidth: CGFloat = 29
    static let eyeWidth: CGFloat = 15
    static let sharedCueChrome: CGFloat = 17
    static let maximumPerLine = 3
    static let minimumFolderWidth: CGFloat = 80
    static let folderIconWidth: CGFloat = 22

    static func folderWidth(nameWidth: CGFloat, on surface: MenuSurface) -> CGFloat {
        min(surface == .notch ? 166 : 130, max(minimumFolderWidth, folderIconWidth + nameWidth.rounded(.up)))
    }

    static func textCapacity(for textWidth: CGFloat) -> CGFloat {
        [26, 43, 51].first { textWidth <= $0 } ?? textWidth.rounded(.up)
    }

    static func width(textCapacity: CGFloat, hasEye: Bool, cueWidth: CGFloat?) -> CGFloat {
        textCapacity + chromeWidth + (hasEye ? eyeWidth : 0) + (cueWidth.map { $0.rounded(.up) + cueGap } ?? 0)
    }

    static func lines(widths: [CGFloat], available: CGFloat) -> [Range<Int>] {
        var lines: [Range<Int>] = []
        var start = 0
        var used: CGFloat = 0
        for (index, width) in widths.enumerated() {
            let isFull = index - start == maximumPerLine || used + spacing + width > available
            if index > start, isFull {
                lines.append(start..<index)
                start = index
            }
            used = index == start ? width : used + spacing + width
        }
        return widths.isEmpty ? [] : lines + [start..<widths.count]
    }
}

public struct SessionButtonSlot: Identifiable, Equatable, Sendable {
    public let id: String
    public let shortID: String
    public let width: CGFloat
    public let hasEye: Bool
    public let cue: SessionQuietCue?
    let textCapacity: CGFloat

    public func time(
        for session: MenuSessionPresentation,
        measure: (String) -> CGFloat
    ) -> SessionTimeText? {
        guard let time = session.isWaiting ? session.waitingTime : session.activeTime else { return nil }
        if let clock = time.clock, measure(time.text) > textCapacity { return .clock(clock) }
        return .regular(time.text)
    }
}

public enum SessionTimeText: Equatable, Sendable {
    case regular(String)
    case clock(String)
}

public struct SessionFolderPlan: Identifiable, Equatable, Sendable {
    public let id: String
    public let project: String
    public private(set) var slots: [SessionButtonSlot]
    public private(set) var lines: [Range<Int>]
    public let sharedCue: SessionQuietCue?
    let isQuiet: Bool
    private let lineWidth: CGFloat

    public var height: CGFloat {
        let count = CGFloat(lines.count)
        let buttons = SessionButtonMetrics.height * count + SessionButtonMetrics.spacing * (count - 1)
        return max(MenuBoardMetrics.rowHeight, 10 + buttons)
    }

    public func sessions(in contents: MenuBoardContents) -> [MenuSessionPresentation] {
        slots.compactMap { contents.session($0.id) }
    }

    public func sharedCue(in contents: MenuBoardContents) -> SessionQuietCue? {
        sharedCue.flatMap { SessionQuietCue.shared(by: sessions(in: contents)) == $0 ? $0 : nil }
    }

    func remaining(in contents: MenuBoardContents) -> SessionFolderPlan? {
        var folder = self
        folder.slots = slots.filter { contents.session($0.id) != nil }
        folder.lines = SessionButtonMetrics.lines(widths: folder.slots.map(\.width), available: lineWidth)
        return folder.slots.isEmpty ? nil : folder
    }

    init(
        _ folder: MenuRepositoryPresentation,
        surface: MenuSurface,
        measure: (String) -> CGFloat,
        measureName: (String) -> CGFloat
    ) {
        let cue = SessionQuietCue.shared(by: folder.sessions.map(\.session))
        id = folder.id
        project = folder.project
        sharedCue = cue
        isQuiet = folder.isQuiet
        slots = folder.sessions.map { item in
            let capacity = SessionButtonMetrics.textCapacity(for: measure(item.session.activeTimeText))
            let ownCue = cue == nil ? SessionQuietCue(item.session.state) : nil
            return SessionButtonSlot(
                id: item.id,
                shortID: item.shortID,
                width: SessionButtonMetrics.width(
                    textCapacity: capacity,
                    hasEye: item.session.isMonitoring,
                    cueWidth: ownCue.map { measure($0.rawValue) }
                ),
                hasEye: item.session.isMonitoring,
                cue: ownCue,
                textCapacity: capacity
            )
        }
        let cueRoom = cue.map { measure($0.rawValue).rounded(.up) + SessionButtonMetrics.sharedCueChrome } ?? 0
        lineWidth = MenuBoardMetrics.contentWidth(on: surface)
            - SessionButtonMetrics.folderWidth(nameWidth: measureName(folder.project), on: surface)
            - SessionButtonMetrics.spacing - cueRoom
        lines = SessionButtonMetrics.lines(widths: slots.map(\.width), available: lineWidth)
    }
}

public enum MenuBoardMetrics {
    public static let sectionHeaderHeight: CGFloat = 20
    public static let rowHeight: CGFloat = 30
    public static let notchTopPadding: CGFloat = 10
    public static let notchBottomPadding: CGFloat = 14
    static let maximumHeight: CGFloat = 320

    static func contentWidth(on surface: MenuSurface) -> CGFloat {
        surface == .notch ? 480 : 312
    }
}

public struct MenuBoardPlan: Equatable, Sendable {
    public enum Divider: Equatable, Sendable {
        case quiet
    }

    public enum Content: Equatable, Sendable {
        case section(MenuBoardSection)
        case waiting(MenuRepositorySessionPresentation)
        case folder(SessionFolderPlan)
        case hold(Int32)

        var id: MenuRepositoryLayoutItem.ID {
            switch self {
            case .section(let section): .section(section)
            case .waiting(let session): .waiting(session.id)
            case .folder(let folder): .folder(folder.id)
            case .hold(let id): .hold(id)
            }
        }

        var height: CGFloat {
            switch self {
            case .section: MenuBoardMetrics.sectionHeaderHeight
            case .waiting, .hold: MenuBoardMetrics.rowHeight
            case .folder(let folder): folder.height
            }
        }
    }

    public struct Row: Identifiable, Equatable, Sendable {
        public let id: MenuRepositoryLayoutItem.ID
        public let content: Content
        public let gap: CGFloat
        public let divider: Divider?
        public let height: CGFloat
    }

    public let rows: [Row]

    public init(
        items: [MenuRepositoryLayoutItem],
        surface: MenuSurface,
        measure: (String) -> CGFloat,
        measureName: (String) -> CGFloat
    ) {
        self.init(items.map { item in
            switch item {
            case .section(let section): .section(section)
            case .waiting(let session): .waiting(session)
            case .folder(let folder):
                .folder(SessionFolderPlan(folder, surface: surface, measure: measure, measureName: measureName))
            case .hold(let hold): .hold(hold.id)
            }
        })
    }

    private init(_ content: [Content]) {
        rows = content.indices.map { index in
            let previous = index > 0 ? content[index - 1] : nil
            return Row(
                id: content[index].id,
                content: content[index],
                gap: Self.gap(after: previous, before: content[index]),
                divider: previous.map { Self.startsQuiet(content[index], after: $0) } == true ? .quiet : nil,
                height: content[index].height
            )
        }
    }

    public var hasWaiting: Bool {
        rows.contains { if case .waiting = $0.content { true } else { false } }
    }

    public var height: CGFloat {
        min(rows.reduce(0) { $0 + $1.gap + $1.height }, MenuBoardMetrics.maximumHeight)
    }

    public var sessionIDs: [String] {
        rows.flatMap { row -> [String] in
            switch row.content {
            case .waiting(let session): [session.id]
            case .folder(let folder): folder.slots.map(\.id)
            case .section, .hold: []
            }
        }
    }

    public var repeatedFolderNames: Set<String> {
        Set(Dictionary(grouping: folders, by: \.project).filter { $0.value.count > 1 }.keys)
    }

    public func slot(_ id: String) -> SessionButtonSlot? {
        folders.lazy.flatMap(\.slots).first { $0.id == id }
    }

    public func hasLine(below id: String) -> Bool {
        folders.contains { folder in
            folder.lines.dropLast().contains { folder.slots[$0].contains { $0.id == id } }
        }
    }

    private var folders: [SessionFolderPlan] {
        rows.compactMap { if case .folder(let folder) = $0.content { folder } else { nil } }
    }

    /// True once a session or hold this board shows has gone, so an open
    /// board can be rebuilt to close the space it leaves.
    public func hasRemovedItems(in contents: MenuBoardContents) -> Bool {
        sessionIDs.contains { contents.session($0) == nil }
            || rows.contains { if case .hold(let id) = $0.content { contents.hold(id) == nil } else { false } }
    }

    public func remaining(in contents: MenuBoardContents) -> MenuBoardPlan {
        let kept = rows.compactMap { row -> Content? in
            switch row.content {
            case .section: row.content
            case .waiting(let session): contents.session(session.id).map { _ in row.content }
            case .folder(let folder): folder.remaining(in: contents).map(Content.folder)
            case .hold(let id): contents.hold(id).map { _ in row.content }
            }
        }
        return MenuBoardPlan(kept.indices.filter { !Self.isEmptySection(at: $0, in: kept) }.map { kept[$0] })
    }

    public func focusTarget(afterRemoving id: String, in contents: MenuBoardContents) -> MenuFocus? {
        guard contents.session(id) == nil, let index = sessionIDs.firstIndex(of: id) else { return nil }
        let candidates = sessionIDs[(index + 1)...] + sessionIDs[..<index].reversed()
        guard let next = candidates.lazy.compactMap(contents.session).first else { return .settings }
        return next.agentPID == nil && slot(next.id) == nil ? .stopTracking(next.id) : .open(next.id)
    }

    private static func isEmptySection(at index: Int, in content: [Content]) -> Bool {
        guard case .section = content[index] else { return false }
        guard let next = content.dropFirst(index + 1).first else { return true }
        if case .section = next { return true }
        return startsQuiet(next, after: content[index])
    }

    private static func gap(
        after previous: Content?,
        before content: Content
    ) -> CGFloat {
        guard let previous else { return 0 }
        if case .section = previous { return 0 }
        if case .section = content { return 4 }
        return startsQuiet(content, after: previous) ? 8 : 0
    }

    private static func startsQuiet(
        _ content: Content,
        after previous: Content
    ) -> Bool {
        guard case .folder(let folder) = content, folder.isQuiet else { return false }
        if case .folder(let previous) = previous { return !previous.isQuiet }
        return true
    }
}

public struct MenuBoardContents: Equatable, Sendable {
    public let sessions: [MenuSessionPresentation]
    public let holds: [MenuHoldPresentation]

    public init(sessions: [MenuSessionPresentation], holds: [MenuHoldPresentation]) {
        self.sessions = sessions
        self.holds = holds
        sessionsByID = Dictionary(sessions.map { ($0.id, $0) }) { first, _ in first }
    }

    private let sessionsByID: [String: MenuSessionPresentation]

    public func session(_ id: String) -> MenuSessionPresentation? { sessionsByID[id] }

    public func hold(_ id: Int32) -> MenuHoldPresentation? { holds.first { $0.id == id } }
}
