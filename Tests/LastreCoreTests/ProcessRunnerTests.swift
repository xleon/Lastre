import Foundation
import Testing
@testable import LastreCore

@Suite struct ProcessRunnerTests {
    let runner = ProcessRunner()

    // The limits below only tell a process that was killed, or an output that was read, from one that
    // was stuck: the whole suite runs in parallel and can hold up a CI runner's few cores for half a
    // minute. So the children live for much longer than the limit, and the limit is far above that.
    private static let childLifetime = "300"
    private static let limit: Duration = .seconds(120)

    @Test func capturesOutputAndStatus() async throws {
        let result = try await runner.run(URL(filePath: "/bin/echo"), ["hello"], timeout: .seconds(30))
        #expect(result == CommandResult(status: 0, stdout: "hello\n", stderr: ""))
        let failed = try await runner.run(URL(filePath: "/usr/bin/false"), [], timeout: .seconds(30))
        #expect(failed.status == 1)
    }

    @Test func drainsLargeOutput() async throws {
        let result = try await runner.run(
            URL(filePath: "/bin/sh"), ["-c", "yes 0123456789 | head -c 2000000"], timeout: Self.limit)
        #expect(result.stdout.utf8.count == 2_000_000)
    }

    @Test func timeoutKillsTheProcess() async {
        let clock = ContinuousClock()
        let start = clock.now
        await #expect(throws: CommandError.timedOut) {
            _ = try await runner.run(URL(filePath: "/bin/sleep"), [Self.childLifetime], timeout: .milliseconds(200))
        }
        #expect(clock.now - start < Self.limit)
    }

    /// The launch waits until the timeout has had time to fire: the caller has to see a timeout, never
    /// a cancellation.
    @Test func timeoutBeforeLaunchIsStillATimeout() async {
        var runner = runner
        runner.willLaunch = { Thread.sleep(forTimeInterval: 0.2) }
        await #expect(throws: CommandError.timedOut) {
            _ = try await runner.run(URL(filePath: "/bin/sleep"), [Self.childLifetime], timeout: .zero)
        }
    }

    @Test func cancellationStopsTheProcess() async {
        let runner = runner
        let task = Task { try await runner.run(URL(filePath: "/bin/sleep"), [Self.childLifetime], timeout: .seconds(600)) }
        try? await Task.sleep(for: .milliseconds(200))
        let clock = ContinuousClock()
        let start = clock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(clock.now - start < Self.limit)
    }

    /// Many children blocked at once (as when the scanners run git in parallel) must not hold up the
    /// output or the timeout of another one: on a machine with few cores they used to wait until the
    /// blockers ended.
    @Test func manyLongRunningProcessesDontDelayOthers() async throws {
        let runner = runner
        let blockers = Task {
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<64 {
                    group.addTask { _ = try? await runner.run(URL(filePath: "/bin/sleep"), [Self.childLifetime], timeout: .seconds(600)) }
                }
            }
        }
        defer { blockers.cancel() }
        try await Task.sleep(for: .milliseconds(300))

        let result = try await runner.run(URL(filePath: "/bin/echo"), ["hello"], timeout: Self.limit)
        #expect(result.stdout == "hello\n")
        let clock = ContinuousClock()
        let start = clock.now
        await #expect(throws: CommandError.timedOut) {
            _ = try await runner.run(URL(filePath: "/bin/sleep"), [Self.childLifetime], timeout: .milliseconds(200))
        }
        #expect(clock.now - start < Self.limit)
    }

    @Test func missingExecutableFailsToLaunch() async {
        await #expect(throws: CommandError.self) {
            _ = try await runner.run(URL(filePath: "/nonexistent/tool"), [], timeout: .seconds(5))
        }
    }
}
