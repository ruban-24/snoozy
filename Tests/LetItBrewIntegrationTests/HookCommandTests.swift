import Darwin
import Dispatch
import Foundation
@testable import LetItBrewCore
import Testing

@Suite struct HookCommandTests {
    @Test func aStopThatMeetsAStalledLockIsRecordedWithItsOriginalTime() throws {
        let home = try HookHome()
        let id = try #require(HookPayload(sessionId: "stalled").recordID(agent: .claude, event: "Stop"))
        let lock = try HeldSessionLock(storage: home.storage, id: id)

        let launchedAt = Date()
        let hook = try home.runHook(agent: "claude", event: "Stop", sessionID: "stalled")
        usleep(1_200_000)
        let releasedAt = Date()
        lock.release()
        hook.waitUntilExit()

        #expect(hook.terminationStatus == 0)
        let record = try #require(home.storage.load(id: id))
        #expect(record.state == .idle)
        #expect(record.lastEvent == "Stop")
        let observedAt = try #require(record.eventObservedAt)
        #expect(observedAt >= launchedAt.timeIntervalSince1970)
        #expect(observedAt < releasedAt.timeIntervalSince1970)
    }

    @Test func anOpenCodeHookGivesUpBeforeItsPluginKillsItAtOneSecond() throws {
        let home = try HookHome()
        try home.runHook(agent: "opencode", event: "Stop", sessionID: "warm-up").waitUntilExit()
        let id = try #require(HookPayload(sessionId: "busy").recordID(agent: .opencode, event: "Stop"))
        let lock = try HeldSessionLock(storage: home.storage, id: id)
        defer { lock.release() }

        let clock = ContinuousClock()
        let started = clock.now
        let hook = try home.runHook(agent: "opencode", event: "Stop", sessionID: "busy")
        hook.waitUntilExit()

        #expect(hook.terminationStatus == 0)
        #expect(started.duration(to: clock.now) < .milliseconds(1_000))
    }
}

private final class HookHome {
    let url: URL
    let storage: SessionStorage

    init() throws {
        url = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
            .appendingPathComponent("snoozy-hook-command-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        storage = SessionStorage(directory: SessionStorage.applicationSupportDirectory(
            in: url.appendingPathComponent("Library/Application Support", isDirectory: true)
        ).appendingPathComponent("sessions", isDirectory: true))
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    func runHook(agent: String, event: String, sessionID: String) throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try hookBinary())
        process.arguments = ["hook", agent, event]
        process.environment = ProcessInfo.processInfo.environment
            .merging(["CFFIXED_USER_HOME": url.path]) { $1 }
        let input = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        input.fileHandleForWriting.write(Data(#"{"session_id":"\#(sessionID)","cwd":"/work/app"}"#.utf8))
        try input.fileHandleForWriting.close()
        return process
    }
}

private final class HeldSessionLock: @unchecked Sendable {
    private let releaseSignal = DispatchSemaphore(value: 0)
    private let done = DispatchGroup()
    private let lock = NSLock()
    private var released = false

    init(storage: SessionStorage, id: String) throws {
        let held = DispatchSemaphore(value: 0)
        let releaseSignal = releaseSignal
        done.enter()
        DispatchQueue.global().async { [done] in
            defer { done.leave() }
            try? storage.mutate(id: id, observedAt: .greatestFiniteMagnitude) { _ in
                held.signal()
                releaseSignal.wait()
                return .keep
            }
        }
        guard held.wait(timeout: .now() + 10) == .success else {
            throw HookCommandTestError()
        }
    }

    func release() {
        let shouldSignal = lock.withLock {
            defer { released = true }
            return !released
        }
        guard shouldSignal else { return }
        releaseSignal.signal()
        done.wait()
    }
}

private func hookBinary() throws -> String {
    var info = Dl_info()
    guard dladdr(unsafeBitCast(imageAnchor, to: UnsafeRawPointer.self), &info) != 0,
          let image = info.dli_fname
    else { throw HookCommandTestError() }
    var bundle = URL(fileURLWithPath: String(cString: image))
    while bundle.pathExtension != "xctest", bundle.pathComponents.count > 1 {
        bundle.deleteLastPathComponent()
    }
    return bundle.deletingLastPathComponent().appendingPathComponent("snoozy").path
}

private struct HookCommandTestError: Error {}

private let imageAnchor: @convention(c) () -> Void = {}
