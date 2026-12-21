import Foundation
import Testing
@testable import LastreCore

struct ClaudeUsageReaderTests {
    private final class Captured: @unchecked Sendable {
        var environment: [String: String] = [:]
        var arguments: [String] = []
    }

    private struct FakeRunner: CommandRunning {
        var result: CommandResult?
        var captured: Captured
        func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult {
            captured.arguments = arguments
            guard let result else { throw CommandError.timedOut }
            return result
        }
    }

    private func reader(
        binary: String?, status: Int32?, output: String, captured: Captured = Captured()
    ) -> ClaudeUsageReader {
        ClaudeUsageReader(
            locator: BinaryLocator(
                name: "claude", candidates: ClaudeUsageReader.candidates,
                home: "/h", isExecutable: { $0 == binary }, runShell: { _ in nil }
            ),
            makeRunner: { env in
                captured.environment = env
                return FakeRunner(result: status.map { CommandResult(status: $0, stdout: output) }, captured: captured)
            },
            path: { "/usr/bin:/bin" }
        )
    }

    private let good = "{\"type\":\"assistant\",\"usage_report\":{\"rate_limits\":{\"limits\":[{\"kind\":\"session\",\"percent\":20,\"resets_at\":null}]}}}"

    @Test func noBinaryIsNotInstalled() async {
        #expect(await reader(binary: nil, status: 0, output: good).read() == .failure(.notInstalled))
    }

    @Test func nonZeroStatusFails() async {
        #expect(await reader(binary: "/h/.local/bin/claude", status: 1, output: good).read() == .failure(.failed))
        #expect(await reader(binary: "/h/.local/bin/claude", status: nil, output: "").read() == .failure(.failed))
    }

    @Test func parsesOutputAndPrefixesPath() async throws {
        let captured = Captured()
        let result = await reader(binary: "/h/.local/bin/claude", status: 0, output: good, captured: captured).read()
        #expect(try result.get().windows.first?.percent == 20)
        #expect(captured.environment["PATH"]?.hasPrefix("/h/.local/bin:") == true)
        #expect(captured.environment["PATH"]?.hasSuffix(":/usr/bin:/bin") == true)
        #expect(captured.arguments == [
            "-p", "/usage", "--safe-mode", "--no-session-persistence", "--output-format", "stream-json", "--verbose",
        ])
    }
}
