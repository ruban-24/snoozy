import Foundation
import Testing
@testable import LetItBrewAppCore
import LetItBrewCore

private let now = Date(timeIntervalSince1970: 100_000)

private func input(
    _ id: String,
    tool: String = "codex",
    folder: String = "/work/app",
    state: MenuSessionState = .working,
    minutes: Double = 5,
    waitingFor: TimeInterval = 120,
    pid: Int32? = 1
) -> SessionMenuInput {
    SessionMenuInput(
        id: id, tool: tool, project: folder.split(separator: "/").last.map(String.init) ?? "",
        repositoryPath: folder, state: state, activeWorkingTime: minutes * 60, updatedAt: now,
        agentPID: pid, waitingSince: state.isWaiting ? now.addingTimeInterval(-waitingFor) : nil
    )
}

private let widths: [String: CGFloat] = [
    "1h 3m": 35.4, "1h 1m": 35.4, "1h": 14.4, "59m": 25.2, "No update": 57.8,
    "10h 20m": 50.3, "long": 70, "1h 23m": 42.8, "5h 3m": 35.4, "4h 56m": 42.8,
]

private func measure(_ text: String) -> CGFloat { widths[text] ?? 25 }

private let nameWidths: [String: CGFloat] = ["teleprompter": 80.92, "exact-fit": 62, "one-over": 63, "overlong": 300]

private func measureName(_ name: String) -> CGFloat { nameWidths[name] ?? 40 }

private func contents(_ inputs: [SessionMenuInput], holds: [HoldRecord] = []) -> MenuBoardContents {
    let order = inputs.map(\.id)
    return MenuBoardContents(
        sessions: MenuSessionPresentationPolicy.rows(from: inputs, now: now, previousIDs: order),
        holds: MenuHoldPresentationPolicy.rows(from: holds, now: now)
    )
}

private func plan(
    _ inputs: [SessionMenuInput],
    holds: [HoldRecord] = [],
    on surface: MenuSurface = .menu
) -> MenuBoardPlan {
    let contents = contents(inputs, holds: holds)
    return MenuBoardPlan(
        items: MenuBoardLayoutPolicy.items(
            waiting: contents.sessions.filter(\.isWaiting),
            groups: MenuRepositoryPresentationPolicy.groups(
                from: contents.sessions.filter { !$0.isWaiting },
                previousIDs: inputs.map(\.repositoryPath).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
            ),
            holds: contents.holds,
            order: inputs.map(\.id)
        ),
        surface: surface,
        measure: measure,
        measureName: measureName
    )
}

private func folder(_ plan: MenuBoardPlan, at index: Int = 0) -> SessionFolderPlan {
    plan.rows.compactMap { if case .folder(let folder) = $0.content { folder } else { nil } }[index]
}

private let realCase = [
    input("a-0001", folder: "/work/spymouse", minutes: 16),
    input("a-0002", folder: "/work/spymouse", minutes: 14),
    input("a-0003", folder: "/work/blender", minutes: 14),
    input("a-0004", folder: "/work/teleprompter", minutes: 22),
    input("a-0005", folder: "/work/teleprompter", minutes: 9),
    input("a-0006", folder: "/work/spy-t02", minutes: 15),
]

private let mixedCase = [
    input("a-2db1", tool: "claude", folder: "/work/snoozy", state: .waitingForApproval),
    input("a-c462", folder: "/work/snoozy", minutes: 41),
    input("a-7d20", tool: "antigravity", folder: "/work/snoozy", minutes: 12),
    input("a-3e5a", tool: "claude", folder: "/work/snoozy", state: .monitoring, minutes: 63),
    input("a-0001", folder: "/work/website", minutes: 35),
    input("a-0002", tool: "cursor", folder: "/work/website", minutes: 27),
    input("a-0003", tool: "opencode", folder: "/work/website", minutes: 21),
    input("a-7f3a", folder: "/work/website", minutes: 18),
    input("a-c5b0", folder: "/work/website", minutes: 18),
    input("a-0006", folder: "/work/website", minutes: 4),
    input("a-0007", tool: "claude", folder: "/work/notes", state: .idle),
]

@Test func theRealCaseIs140PointsInTheMenuAndTheNotch() {
    #expect(plan(realCase).height == 140)
    #expect(plan(realCase, on: .notch).height == 140)
}

@Test func theMixedCaseIs158PointsAndLeavesItsIdleSessionOut() {
    for surface in [MenuSurface.menu, .notch] {
        let plan = plan(mixedCase, on: surface)

        #expect(plan.height == 158)
        #expect(plan.hasWaiting)
        #expect(plan.rows.map(\.id) == [
            .section(.needsYou), .waiting("a-2db1"), .section(.working), .folder("/work/snoozy"), .folder("/work/website"),
        ])
        #expect(plan.rows.map(\.gap) == [0, 0, 4, 0, 0])
        #expect(plan.rows.allSatisfy { $0.divider == nil })
    }
}

@Test func waitingRowsSitTogetherLikeFolders() {
    let waits = [input("one", state: .waitingForApproval), input("two", state: .waitingForAnswer), input("three")]

    #expect(plan(waits).rows.map(\.gap) == [0, 0, 0, 4, 0])
    #expect(plan(waits, on: .notch).rows.map(\.gap) == [0, 0, 0, 4, 0])
    #expect(plan(waits).rows.map(\.height) == [20, 30, 30, 20, 30])
}

@Test func foldersAndHoldsHaveNoRulesBetweenThem() {
    let holds = [HoldRecord(pid: 7, label: "make", startedAt: now), HoldRecord(pid: 8, label: "test", startedAt: now)]

    #expect(plan([input("one")], holds: holds).rows.map(\.divider) == [nil, nil, nil, nil])
    #expect(plan([input("one")], holds: holds).rows.map(\.height) == [20, 30, 30, 30])
}

@Test func aQuietFolderIsRuledOffBelowTheWorkingOnes() {
    let sessions = [input("busy", folder: "/work/a"), input("ended", folder: "/work/b", state: .leaseEnded)]

    for surface in [MenuSurface.menu, .notch] {
        #expect(plan(sessions, on: surface).rows.map(\.divider) == [nil, nil, .quiet])
        #expect(plan(sessions, on: surface).rows.map(\.gap) == [0, 0, 8])
    }
}

@Test(arguments: [
    (1, 30.0, [0..<1]),
    (3, 30.0, [0..<3]),
    (4, 54.0, [0..<3, 3..<4]),
    (6, 54.0, [0..<3, 3..<6]),
    (7, 78.0, [0..<3, 3..<6, 6..<7]),
    (12, 102.0, [0..<3, 3..<6, 6..<9, 9..<12]),
])
func buttonsFitThreeToALine(count: Int, height: CGFloat, lines: [Range<Int>]) {
    let sessions = (0..<count).map { input("s-\(1_000 + $0)", minutes: Double($0 + 2)) }

    for surface in [MenuSurface.menu, .notch] {
        let folder = folder(plan(sessions, on: surface))
        #expect(folder.lines == lines)
        #expect(folder.height == height)
    }
}

@Test func threeTenHourTimesWrapInTheMenuButNotInTheNotch() {
    let sessions = (1...3).map { input("s-\($0)", minutes: 620) }

    #expect(folder(plan(sessions)).slots.map(\.width) == [80, 80, 80])
    #expect(folder(plan(sessions)).lines == [0..<2, 2..<3])
    #expect(folder(plan(sessions, on: .notch)).lines == [0..<3])
}

@Test(arguments: [(5.0, 55.0), (63, 72), (83, 72), (620, 80)])
func buttonWidthsComeInThreeSizes(minutes: Double, width: CGFloat) {
    #expect(folder(plan([input("one", minutes: minutes)])).slots.map(\.width) == [width])
}

@Test func anEvenLongerTimeGetsTheWidthItNeeds() {
    #expect(SessionButtonMetrics.textCapacity(for: 69.2) == 70)
    #expect(SessionButtonMetrics.width(textCapacity: 70, hasEye: false, cueWidth: nil) == 99)
}

@Test func monitoringAddsRoomForTheEye() {
    let sessions = [input("a", minutes: 41), input("b", minutes: 12), input("c", state: .monitoring, minutes: 63)]
    let folder = folder(plan(sessions))

    #expect(folder.slots.map(\.width) == [55, 55, 87])
    #expect(folder.slots.map(\.hasEye) == [false, false, true])
    #expect(folder.lines == [0..<3])
}

@Test func aQuietFolderSharesOneCueAndGivesUpItsRoom() {
    let ended = folder(plan([input("busy", folder: "/work/other")] + (1...3).map { input("s-\($0)", state: .leaseEnded) }), at: 1)

    #expect(ended.sharedCue == .noUpdate)
    #expect(ended.slots.map(\.cue) == [nil, nil, nil])
    #expect(ended.lines == [0..<2, 2..<3])
}

@Test func aMixedFolderPutsTheCueOnEachQuietButtonAndLeavesIdleOut() {
    let folder = folder(plan([input("busy"), input("idle", state: .idle), input("ended", state: .leaseEnded)]))

    #expect(folder.sharedCue == nil)
    #expect(folder.slots.map(\.id) == ["busy", "ended"])
    #expect(folder.slots.map(\.cue) == [nil, .noUpdate])
    #expect(folder.slots.map(\.width) == [55, 117])
}

@Test func aSessionThatGoesIdleWhileTheBoardIsOpenLeavesTheBoard() {
    let opened = plan([input("one"), input("two")])
    let live = contents([input("one"), input("two", state: .idle)])

    #expect(live.session("two") == nil)
    #expect(folder(opened).sessions(in: live).map(\.id) == ["one"])
    #expect(opened.remaining(in: live).sessionIDs == ["one"])
    #expect(opened.focusTarget(afterRemoving: "two", in: live) == .open("one"))
}

@Test func theBoardStopsGrowingAt320Points() {
    let sessions = (0..<11).map { input("s-\($0)", folder: "/work/p\($0)") }

    #expect(plan(sessions).height == 320)
    #expect(plan(sessions, on: .notch).height == 320)
}

@Test func aMinuteTickKeepsEveryButtonWhereItWas() {
    let opened = plan([input("a", minutes: 59), input("b", minutes: 60)])
    let slots = folder(opened).slots

    func shown(_ index: Int, minutes: Double) -> SessionTimeText? {
        let session = contents([input(slots[index].id, minutes: minutes)]).sessions[0]
        return slots[index].time(for: session, measure: measure)
    }
    #expect(slots.map(\.width) == [55, 55])
    #expect(shown(0, minutes: 59) == .regular("59m"))
    #expect(shown(0, minutes: 60) == .regular("1h"))
    #expect(shown(0, minutes: 61) == .clock("1:01"))
    #expect(shown(0, minutes: 620) == .clock("10:20"))
}

@Test func aSessionThatStartsWaitingShowsItsWaitInTheSameButton() {
    let slot = folder(plan([input("a", minutes: 41)])).slots[0]
    let waiting = contents([input("a", state: .waitingForAnswer, minutes: 41, waitingFor: 180)]).sessions[0]

    #expect(slot.time(for: waiting, measure: measure) == .regular("3m"))
}

@Test func anOpenBoardDropsWhatLeftAndAddsNothing() {
    let make = HoldRecord(pid: 7, label: "make", startedAt: now)
    let opened = plan([
        input("wait", folder: "/work/a", state: .waitingForApproval),
        input("one", folder: "/work/b"), input("two", folder: "/work/b"),
        input("three", folder: "/work/c"),
    ], holds: [make])
    let working = opened.remaining(in: contents([input("two", folder: "/work/b"), input("new", folder: "/work/d")]))
    let waiting = opened.remaining(in: contents([input("wait", folder: "/work/a", state: .waitingForApproval)], holds: [make]))

    #expect(opened.sessionIDs == ["wait", "one", "two", "three"])
    #expect(working.rows.map(\.id) == [.section(.working), .folder("/work/b")])
    #expect(working.rows.map(\.gap) == [0, 0])
    #expect(working.sessionIDs == ["two"])
    #expect(working.height == 50)
    #expect(waiting.rows.map(\.id) == [.section(.needsYou), .waiting("wait"), .section(.working), .hold(7)])
    #expect(waiting.rows.map(\.gap) == [0, 0, 4, 0])
}

@Test func anOpenBoardNoticesWhenASessionOrHoldGoesButNotWhenOneArrives() {
    let make = HoldRecord(pid: 7, label: "make", startedAt: now)
    let sessions = [input("one", folder: "/work/b"), input("two", folder: "/work/b")]
    let opened = plan(sessions, holds: [make])
    let arrived = contents(sessions + [input("new", folder: "/work/d")], holds: [make])

    #expect(!opened.hasRemovedItems(in: contents(sessions, holds: [make])))
    #expect(!opened.hasRemovedItems(in: arrived))
    #expect(opened.remaining(in: arrived) == opened)
    #expect(opened.hasRemovedItems(in: contents([input("two", folder: "/work/b")], holds: [make])))
    #expect(opened.hasRemovedItems(in: contents(sessions)))
    #expect(opened.remaining(in: contents(sessions)).rows.map(\.id) == [.section(.working), .folder("/work/b")])
}

@Test func sessionsLeftOnAnOpenBoardKeepTheirPlaceWhenTheyChange() {
    let opened = plan([input("one", folder: "/work/b"), input("two", folder: "/work/b"), input("three", folder: "/work/c", minutes: 63)])
    let left = opened.remaining(in: contents([
        input("one", folder: "/work/b", state: .waitingForApproval),
        input("three", folder: "/work/c", minutes: 620),
        input("new", folder: "/work/d", state: .waitingForAnswer),
    ]))

    #expect(left.rows.map(\.id) == [.section(.working), .folder("/work/b"), .folder("/work/c")])
    #expect(left.sessionIDs == ["one", "three"])
    #expect(!left.hasWaiting)
    #expect(left.slot("one") == opened.slot("one"))
    #expect(left.slot("three")?.width == 72)
}

@Test func aFolderThatLosesAButtonClosesUpItsLines() {
    let four = (1...4).map { input("s-\($0)") }
    let opened = plan(four)
    let left = opened.remaining(in: contents(Array(four.dropFirst())))

    #expect(folder(opened).lines == [0..<3, 3..<4])
    #expect(folder(left).slots.map(\.id) == ["s-2", "s-3", "s-4"])
    #expect(folder(left).lines == [0..<3])
    #expect(left.height == 50)
}

@Test func aFolderThatLosesItsWorkingSessionStaysUnderWorking() {
    let opened = plan([
        input("busy", folder: "/work/a"), input("ended", folder: "/work/a", state: .leaseEnded),
        input("quiet", folder: "/work/b", state: .leaseEnded),
    ])
    let left = opened.remaining(in: contents([
        input("ended", folder: "/work/a", state: .leaseEnded), input("quiet", folder: "/work/b", state: .leaseEnded),
    ]))

    #expect(left.rows.map(\.id) == [.section(.working), .folder("/work/a"), .folder("/work/b")])
    #expect(left.rows.map(\.divider) == [nil, nil, .quiet])
    #expect(folder(left).sharedCue == nil)
    #expect(folder(left).slots.map(\.cue) == [.noUpdate])
}

@Test func theWorkingHeadingGoesWithItsLastRowButTheQuietRowsStay() {
    let opened = plan([input("busy", folder: "/work/a"), input("ended", folder: "/work/b", state: .leaseEnded)])
    let left = opened.remaining(in: contents([input("ended", folder: "/work/b", state: .leaseEnded)]))

    #expect(left.rows.map(\.id) == [.folder("/work/b")])
    #expect(left.rows.map(\.gap) == [0])
    #expect(left.rows.map(\.divider) == [nil])
}

@Test func aSharedCueGoesOnceOneOfItsSessionsWorksAgain() {
    let quiet = folder(plan([input("a", state: .leaseEnded), input("b", state: .leaseEnded)]))

    #expect(quiet.sharedCue(in: contents([input("a", state: .leaseEnded), input("b", state: .leaseEnded)])) == .noUpdate)
    #expect(quiet.sharedCue(in: contents([input("a", state: .leaseEnded)])) == .noUpdate)
    #expect(quiet.sharedCue(in: contents([input("a", state: .leaseEnded), input("b")])) == nil)
}

@Test func focusMovesToTheNextSessionThatIsLeftThenThePreviousOne() {
    let all = [input("wait", folder: "/work/a", state: .waitingForApproval)]
        + ["one", "two", "three"].map { input($0, folder: "/work/b") }
    let opened = plan(all)

    #expect(opened.focusTarget(afterRemoving: "wait", in: contents(Array(all.dropFirst()))) == .open("one"))
    #expect(opened.focusTarget(afterRemoving: "one", in: contents([all[0], all[3]])) == .open("three"))
    #expect(opened.focusTarget(afterRemoving: "three", in: contents([all[0], all[1]])) == .open("one"))
    #expect(opened.focusTarget(afterRemoving: "one", in: contents([])) == .settings)
    #expect(opened.focusTarget(afterRemoving: "one", in: contents(all)) == nil)
}

@Test func focusLandsOnStopTrackingWhenAWaitHasNoProcessToOpen() {
    let all = [
        input("wait", folder: "/work/a", state: .waitingForApproval, pid: nil),
        input("one", folder: "/work/b", pid: nil), input("two", folder: "/work/b"),
    ]
    let opened = plan(all)

    #expect(opened.focusTarget(afterRemoving: "one", in: contents([all[0]])) == .stopTracking("wait"))
    #expect(opened.focusTarget(afterRemoving: "two", in: contents([all[0], all[1]])) == .open("one"))
}

@Test func buttonsForTheSameAgentAndTimeLookTheSameAndShowNoID() {
    let all = [input("a-7f3a", minutes: 18.2), input("a-c5b0", minutes: 18.9)]
    let opened = plan(all)
    let live = contents(all)

    #expect(folder(opened).slots.map(\.id) == ["a-7f3a", "a-c5b0"])
    #expect(folder(opened).slots.map(\.width) == [55, 55])
    #expect(folder(opened).slots.map { slot in
        live.session(slot.id).flatMap { slot.time(for: $0, measure: measure) }
    } == [.regular("18m"), .regular("18m")])
}

@Test func waitsFromTheSameAgentAndFolderLookTheSameAndShowNoID() {
    let all = [input("a-1111", state: .waitingForApproval), input("a-2222", state: .waitingForApproval)]
    let opened = plan(all)
    let waits = opened.rows.compactMap { row -> MenuSessionPresentation? in
        if case .waiting(let item) = row.content { item.session } else { nil }
    }

    #expect(waits.map(\.id) == ["a-1111", "a-2222"])
    #expect(waits.map(\.project) == ["app", "app"])
    #expect(waits.map(\.toolName) == ["Codex", "Codex"])
    #expect(waits.map(\.stateText) == ["Needs your approval", "Needs your approval"])
    #expect(waits.map(\.waitingTime?.text) == ["2m", "2m"])
}

@Test func theBoardKnowsWhichButtonsHaveALineBelowThem() {
    let opened = plan((1...4).map { input("s-\($0)") })

    #expect(opened.hasLine(below: "s-1"))
    #expect(!opened.hasLine(below: "s-4"))
    #expect(opened.slot("s-4")?.width == 55)
    #expect(opened.slot("gone") == nil)
}

@Test func onlyRepeatedFolderNamesNeedTheirPathSpoken() {
    let opened = plan([input("one", folder: "/a/app"), input("two", folder: "/b/app"), input("three", folder: "/b/site")])

    #expect(opened.repeatedFolderNames == ["app"])
}

@Test func teleprompterKeepsItsThreeButtonsOnOneLine() {
    let three = [303.0, 26, 4].enumerated().map { input("t-\($0)", folder: "/work/teleprompter", minutes: $1) }
    let four = [296.0, 10, 2, 19].enumerated().map { input("t-\($0)", folder: "/work/teleprompter", minutes: $1) }

    #expect(folder(plan(three)).lines == [0..<3])
    #expect(folder(plan(three, on: .notch)).lines == [0..<3])
    #expect(folder(plan(four)).lines == [0..<3, 3..<4])
    #expect(folder(plan(four, on: .notch)).lines == [0..<3, 3..<4])
}

@Test func aLongFolderNameKeepsItsWidthAndTheButtonsWrapInstead() {
    let three = [303.0, 26, 4].enumerated().map { input("t-\($0)", folder: "/work/overlong", minutes: $1) }

    #expect(folder(plan(three)).lines == [0..<2, 2..<3])
    #expect(folder(plan(three, on: .notch)).lines == [0..<3])
}

@Test(arguments: [("exact-fit", [0..<3]), ("one-over", [0..<2, 2..<3])])
func threeHourButtonsShareALineOnlyWhileTheNameStillFits(name: String, lines: [Range<Int>]) {
    let sessions = (0..<3).map { input("s-\($0)", folder: "/work/\(name)", minutes: 63) }

    #expect(folder(plan(sessions)).lines == lines)
}

@Test func anOverlongNameStopsAtItsCapSoTwoLongButtonsStillFit() {
    let sessions = (0..<2).map { input("s-\($0)", folder: "/work/overlong", minutes: 620) }
    let notch = (0..<3).map { input("s-\($0)", folder: "/work/overlong", minutes: 620) }

    #expect(folder(plan(sessions)).lines == [0..<2])
    #expect(folder(plan(notch, on: .notch)).lines == [0..<3])
}
