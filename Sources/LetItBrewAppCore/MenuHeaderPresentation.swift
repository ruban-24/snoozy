import Foundation

public enum MenuHeaderState: Equatable, Sendable {
    case awake
    case idle
    case paused
}

public struct MenuHeaderInput: Equatable, Sendable {
    public let state: MenuHeaderState
    public let awakeSince: Date?
    public let lastStretch: DateInterval?
    public let rows: [MenuSessionPresentation]
    public let holdCount: Int
    public let releaseConstraint: MenuHeaderCopy.ReleaseConstraint?
    public let manualSessionDetail: String?
    public let batteryPercentOnBattery: Int?
    public let systemSleepDisabled: Bool

    public init(
        state: MenuHeaderState,
        awakeSince: Date?,
        lastStretch: DateInterval?,
        rows: [MenuSessionPresentation],
        holdCount: Int,
        releaseConstraint: MenuHeaderCopy.ReleaseConstraint?,
        manualSessionDetail: String?,
        batteryPercentOnBattery: Int? = nil,
        systemSleepDisabled: Bool = false
    ) {
        self.state = state
        self.awakeSince = awakeSince
        self.lastStretch = lastStretch
        self.rows = rows
        self.holdCount = holdCount
        self.releaseConstraint = releaseConstraint
        self.manualSessionDetail = manualSessionDetail
        self.batteryPercentOnBattery = batteryPercentOnBattery
        self.systemSleepDisabled = systemSleepDisabled
    }
}

public struct MenuHeaderPresentation: Equatable, Sendable {
    public enum Headline: Equatable, Sendable {
        case awakeFor(since: Date)
        case text(String)
    }

    public let eyebrow: String
    public let headline: Headline
    public let detail: String?
    public let notchDetail: String?
    public let needsYou: Bool
    public let agentToolIDs: [String]
    public let batteryPercent: Int?
    public let isLive: Bool
}

public enum MenuHeaderPresentationPolicy {
    public static func resolve(
        _ input: MenuHeaderInput,
        formatTime: (Date) -> String
    ) -> MenuHeaderPresentation {
        switch input.state {
        case .awake:
            let needsYou = input.rows.contains(where: \.isWaiting)
            let battery = input.batteryPercentOnBattery
            let summary = agentSummary(rows: input.rows, holdCount: input.holdCount)
            return MenuHeaderPresentation(
                eyebrow: input.awakeSince == nil ? "AWAKE" : "AWAKE FOR",
                headline: input.awakeSince.map { .awakeFor(since: $0) } ?? .text("Keeping your Mac awake"),
                detail: summary,
                notchDetail: compactSummary(rows: input.rows, holdCount: input.holdCount),
                needsYou: needsYou,
                agentToolIDs: toolIDs(input.rows),
                batteryPercent: battery,
                isLive: true
            )
        case .paused:
            let detail = input.systemSleepDisabled ? sleepTurnedOff : "Your Mac sleeps as usual"
            return text(eyebrow: "PAUSED", title: "Snoozy is paused", detail: detail)
        case .idle:
            if let constraint = input.releaseConstraint {
                return text(
                    eyebrow: "SLEEP HOLD RELEASED",
                    title: constraint.message,
                    detail: input.manualSessionDetail
                        ?? agentSummary(rows: input.rows, holdCount: input.holdCount),
                    agentToolIDs: toolIDs(input.rows)
                )
            }
            let title = input.systemSleepDisabled ? "Your Mac can't sleep" : "Your Mac can sleep"
            if input.rows.contains(where: \.isWaiting) {
                return text(
                    eyebrow: "NO AGENTS WORKING",
                    title: title,
                    detail: agentSummary(rows: input.rows, holdCount: input.holdCount),
                    needsYou: true
                )
            }
            if input.systemSleepDisabled {
                return text(eyebrow: "NO AGENTS WORKING", title: title, detail: sleepTurnedOff)
            }
            let detail = input.lastStretch.map {
                "Last kept awake \(AwakeStretch.format($0.duration)) · ended \(formatTime($0.end))"
            }
            return text(eyebrow: "NO AGENTS WORKING", title: title, detail: detail)
        }
    }

    private static let sleepTurnedOff = "macOS sleep is turned off"

    private static func text(
        eyebrow: String,
        title: String,
        detail: String?,
        needsYou: Bool = false,
        agentToolIDs: [String] = []
    ) -> MenuHeaderPresentation {
        MenuHeaderPresentation(
            eyebrow: eyebrow,
            headline: .text(title),
            detail: detail,
            notchDetail: detail,
            needsYou: needsYou,
            agentToolIDs: agentToolIDs,
            batteryPercent: nil,
            isLive: false
        )
    }

    private static func agentSummary(rows: [MenuSessionPresentation], holdCount: Int) -> String {
        let waiting = rows.count(where: \.isWaiting)
        let working = rows.count(where: \.isWorking)
        var parts: [String] = []
        if waiting > 0 { parts.append(waiting == 1 ? "1 needs you" : "\(waiting) need you") }
        if working > 0 { parts.append(parts.isEmpty ? agents(working) + " working" : "\(working) working") }
        if holdCount > 0 { parts.append(commands(holdCount)) }
        return parts.isEmpty ? "No agents working" : parts.joined(separator: " · ")
    }

    private static func compactSummary(rows: [MenuSessionPresentation], holdCount: Int) -> String {
        let waiting = rows.count(where: \.isWaiting)
        let active = waiting + rows.count(where: \.isWorking)
        var parts: [String] = []
        if active > 0 { parts.append(agents(active)) }
        if waiting > 0 { parts.append(waiting == 1 ? "1 needs you" : "\(waiting) need you") }
        if holdCount > 0 { parts.append(commands(holdCount)) }
        return parts.isEmpty ? "No agents working" : parts.joined(separator: " · ")
    }

    private static func commands(_ count: Int) -> String {
        count == 1 ? "1 command holding" : "\(count) commands holding"
    }

    private static func agents(_ count: Int) -> String {
        count == 1 ? "1 agent" : "\(count) agents"
    }

    private static func toolIDs(_ rows: [MenuSessionPresentation]) -> [String] {
        var seen: Set<String> = []
        return rows.map(\.toolID).filter { seen.insert($0).inserted }
    }
}

public enum MenuSleepTurnedOffPolicy {
    public static func reportsTurnedOff(
        reading: Bool?,
        lidHoldRequested: Bool,
        lidHoldRequestInFlight: Bool,
        lidHoldConfirmed: Bool
    ) -> Bool {
        reading == true && !lidHoldRequested && !lidHoldRequestInFlight && !lidHoldConfirmed
    }
}
