import Darwin
import Dispatch
import Foundation
import Testing
@testable import LetItBrewCore

private let pruneNow = Date(timeIntervalSince1970: 2_000_000)

@Test func pruningRemovesRecordsADayPastTheirLastUpdateAndKeepsVisibleOnes() throws {
    try withPruningStorage { storage, _ in
        try pruningSave(storage, pruningRecord(id: "expired", updatedAt: pruneNow - 25 * 3_600))
        try pruningSave(storage, pruningRecord(id: "visible", updatedAt: pruneNow - 11 * 3_600))
        try pruningSave(storage, pruningRecord(id: "future", updatedAt: pruneNow + 3_600))

        storage.pruneExpired(now: pruneNow)

        #expect(Set(storage.loadAll().map(\.id)) == ["visible", "future"])
    }
}

@Test func pruningRemovesDayOldTombstonesAndKeepsOnesThatStillRejectLateEvents() throws {
    try withPruningStorage { storage, directory in
        try pruningHook(storage, .cursor, "SessionEnd", "ended-long-ago", at: pruneNow - 25 * 3_600)
        try pruningHook(storage, .cursor, "SessionEnd", "just-ended", at: pruneNow - 3_600)

        storage.pruneExpired(now: pruneNow)

        #expect(lockDirectoryNames(directory).filter { $0.hasSuffix(".tombstone") } == [
            SessionStorage.safeFilename(for: pruningID("just-ended", .cursor)) + ".tombstone"
        ])
        try pruningHook(storage, .cursor, "Stop", "just-ended", at: pruneNow)
        #expect(storage.loadAll().isEmpty)
    }
}

@Test func pruningKeepsAParentTombstoneWhileItStillHidesALeftoverChild() throws {
    try withPruningStorage { storage, _ in
        let endedAt = pruneNow - (Settings().staleTTL - 60)
        try pruningHook(storage, .claude, "UserPromptSubmit", "parent", at: endedAt - 2)
        try pruningHook(storage, .claude, "SubagentStart", "parent", childID: "child", at: endedAt - 1)
        let child = pruningID("parent", .claude, childID: "child")
        try storage.mutate(id: child, observedAt: .greatestFiniteMagnitude) { _ in
            #expect(throws: SessionStorageMutationError.lockTimedOut) {
                try pruningHook(storage, .claude, "SessionEnd", "parent", at: endedAt)
            }
            storage.pruneExpired(now: pruneNow)
            return .keep
        }

        #expect(storage.load(id: child) != nil)
        #expect(SessionStore.recent(
            records: storage.loadAll(), now: pruneNow, ttl: Settings().staleTTL
        ).isEmpty)
    }
}

@Test func pruningRemovesLockFilesThatGuardNothingLeftOnDisk() throws {
    try withPruningStorage { storage, directory in
        try pruningHook(storage, .claude, "UserPromptSubmit", "working", at: pruneNow - 60)
        try pruningSave(storage, pruningRecord(id: "expired", updatedAt: pruneNow - 25 * 3_600))
        try pruningHook(storage, .cursor, "SessionEnd", "ended-long-ago", at: pruneNow - 25 * 3_600)

        storage.pruneExpired(now: pruneNow)

        #expect(lockDirectoryNames(directory) == [
            SessionStorage.safeFilename(for: pruningID("working", .claude)) + ".lock"
        ])
    }
}

@Test func pruningLeavesARecordAloneWhileAnotherWriterHoldsItsLock() throws {
    try withPruningStorage { storage, _ in
        try pruningSave(storage, pruningRecord(id: "expired", updatedAt: pruneNow - 25 * 3_600))

        try storage.mutate(id: "expired", observedAt: .greatestFiniteMagnitude) { _ in
            storage.pruneExpired(now: pruneNow)
            return .keep
        }

        #expect(storage.load(id: "expired") != nil)
    }
}

@Test func pruningAMissingSessionsFolderCreatesNothing() throws {
    try withPruningStorage { _, directory in
        let sessions = directory.appendingPathComponent("sessions", isDirectory: true)

        SessionStorage(directory: sessions).pruneExpired(now: pruneNow)

        #expect(!FileManager.default.fileExists(atPath: sessions.path))
    }
}

@Test func pruningALockFileNeverLetsTwoWritersHoldOneSession() throws {
    try withPruningStorage { _, directory in
        let storage = SessionStorage(
            directory: directory,
            lockDeadline: ContinuousClock.now.advanced(by: .seconds(60))
        )
        let counter = UnsynchronizedCounter()
        let failures = PruningErrors()
        let writers = DispatchGroup()
        let prunerDone = DispatchGroup()

        for _ in 0..<8 {
            writers.enter()
            DispatchQueue.global().async {
                defer { writers.leave() }
                for _ in 0..<300 {
                    do {
                        try storage.mutate(id: "contended", observedAt: .greatestFiniteMagnitude) { _ in
                            counter.incrementSlowly()
                            return .keep
                        }
                    } catch {
                        failures.append(error)
                    }
                }
            }
        }
        prunerDone.enter()
        DispatchQueue.global().async {
            defer { prunerDone.leave() }
            while writers.wait(timeout: .now()) == .timedOut {
                storage.pruneExpired(now: .distantFuture)
            }
        }
        writers.wait()
        prunerDone.wait()

        #expect(failures.values.isEmpty)
        #expect(counter.value == 2_400)
    }
}

private func pruningHook(
    _ storage: SessionStorage, _ agent: AgentID, _ event: String, _ sessionID: String,
    childID: String? = nil, at time: Date
) throws {
    try HookSessionUpdater.apply(
        event: event,
        payload: HookPayload(sessionId: sessionID, agentId: childID, cwd: "/work/app"),
        agent: agent,
        agentPID: nil,
        observedAt: time,
        storage: storage
    )
}

private func pruningSave(_ storage: SessionStorage, _ record: SessionRecord) throws {
    try storage.mutate(id: record.id, observedAt: record.eventObservedAt ?? 0) { _ in .replace(record) }
}

private func pruningID(_ sessionID: String, _ agent: AgentID, childID: String? = nil) -> String {
    guard let id = HookPayload(sessionId: sessionID, agentId: childID)
        .recordID(agent: agent, event: "Stop")
    else { preconditionFailure("test hook identity must be valid") }
    return id
}

private func lockDirectoryNames(_ directory: URL) -> [String] {
    let names = try? FileManager.default.contentsOfDirectory(
        atPath: directory.appendingPathComponent(".locks").path
    )
    return (names ?? []).sorted()
}

private func withPruningStorage(_ body: (SessionStorage, URL) throws -> Void) throws {
    let directory = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
        .appendingPathComponent("snoozy-pruning-tests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try body(SessionStorage(directory: directory), directory)
}

private func pruningRecord(id: String, updatedAt: Date) -> SessionRecord {
    SessionRecord(
        id: id,
        tool: "codex",
        state: .working,
        detail: nil,
        cwd: "/work/app",
        pid: nil,
        updatedAt: updatedAt,
        eventObservedAt: updatedAt.timeIntervalSince1970
    )
}

private final class UnsynchronizedCounter: @unchecked Sendable {
    private(set) var value = 0

    func incrementSlowly() {
        let current = value
        usleep(20)
        value = current + 1
    }
}

private final class PruningErrors: @unchecked Sendable {
    private let lock = NSLock()
    private var errors: [any Error] = []

    var values: [any Error] {
        lock.withLock { errors }
    }

    func append(_ error: any Error) {
        lock.withLock { errors.append(error) }
    }
}
