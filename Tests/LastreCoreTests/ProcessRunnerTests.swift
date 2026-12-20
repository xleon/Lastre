import Foundation
import Testing
@testable import LastreCore

@Suite struct ProcessRunnerTests {
    let runner = ProcessRunner()

    @Test func capturesOutputAndStatus() async throws {
        let result = try await runner.run(URL(filePath: "/bin/echo"), ["hello"], timeout: .seconds(5))
        #expect(result == CommandResult(status: 0, stdout: "hello\n", stderr: ""))
        let failed = try await runner.run(URL(filePath: "/usr/bin/false"), [], timeout: .seconds(5))
        #expect(failed.status == 1)
    }

    @Test func drainsLargeOutput() async throws {
        let result = try await runner.run(
            URL(filePath: "/bin/sh"), ["-c", "yes 0123456789 | head -c 2000000"], timeout: .seconds(20))
        #expect(result.stdout.utf8.count == 2_000_000)
    }

    @Test func timeoutKillsTheProcess() async {
        let clock = ContinuousClock()
        let start = clock.now
        await #expect(throws: CommandError.timedOut) {
            _ = try await runner.run(URL(filePath: "/bin/sleep"), ["5"], timeout: .milliseconds(200))
        }
        #expect(clock.now - start < .seconds(4))
    }

    @Test func cancellationStopsTheProcess() async {
        let runner = runner
        let task = Task { try await runner.run(URL(filePath: "/bin/sleep"), ["5"], timeout: .seconds(30)) }
        try? await Task.sleep(for: .milliseconds(200))
        let clock = ContinuousClock()
        let start = clock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(clock.now - start < .seconds(3))
    }

    @Test func missingExecutableFailsToLaunch() async {
        await #expect(throws: CommandError.self) {
            _ = try await runner.run(URL(filePath: "/nonexistent/tool"), [], timeout: .seconds(5))
        }
    }
}
