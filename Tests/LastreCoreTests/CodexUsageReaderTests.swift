import Foundation
import Testing
@testable import LastreCore

struct CodexUsageReaderTests {
    private final class Captured: @unchecked Sendable {
        var environment: [String: String] = [:]
        var arguments: [String] = []
        var sent: [String] = []
        var closed = false
    }

    /// Answers each request with the next canned line; once `replies` runs out its output ends.
    private final class FakeSession: LineSession, @unchecked Sendable {
        let captured: Captured
        var replies: [String]
        var pending: [String] = []
        init(captured: Captured, replies: [String]) {
            self.captured = captured
            self.replies = replies
        }
        func send(_ line: String) throws {
            captured.sent.append(line)
            if line.contains("\"id\""), !replies.isEmpty { pending += replies.removeFirst().split(separator: "\n").map(String.init) }
        }
        func nextLine() async -> String? {
            // Nothing queued means the child has nothing more to say: its output ends.
            pending.isEmpty ? nil : pending.removeFirst()
        }
        func close() { captured.closed = true }
    }

    private struct FakeStarter: LineSessionStarting {
        var captured: Captured
        var replies: [String]
        var launches = true
        func start(_ executable: URL, _ arguments: [String]) throws -> any LineSession {
            guard launches else { throw CommandError.launchFailed("x") }
            captured.arguments = arguments
            return FakeSession(captured: captured, replies: replies)
        }
    }

    private let initialized = #"{"id":1,"result":{"userAgent":"x"}}"#
    private let chatgpt = #"{"id":2,"result":{"account":{"type":"chatgpt","email":"a@b.c","planType":"plus"}}}"#
    private let limits = #"{"id":3,"result":{"rateLimits":{"primary":{"usedPercent":20,"windowDurationMins":300,"resetsAt":null},"secondary":null}}}"#

    private func reader(
        binary: String? = "/h/.n/bin/codex", replies: [String], captured: Captured = Captured(), launches: Bool = true
    ) -> CodexUsageReader {
        CodexUsageReader(
            locator: BinaryLocator(
                name: "codex", candidates: CodexUsageReader.candidates,
                home: "/h", isExecutable: { $0 == binary }, runShell: { _ in binary }
            ),
            makeRunner: { env in
                captured.environment = env
                return FakeStarter(captured: captured, replies: replies, launches: launches)
            },
            path: { "/usr/bin:/bin" }
        )
    }

    @Test func noBinaryIsNotInstalled() async {
        let reader = CodexUsageReader(
            locator: BinaryLocator(name: "codex", candidates: [], home: "/h", isExecutable: { _ in false }, runShell: { _ in nil }),
            makeRunner: { _ in FakeStarter(captured: Captured(), replies: []) },
            path: { nil })
        #expect(await reader.read() == .failure(.notInstalled))
    }

    @Test func aLaunchFailureFails() async {
        #expect(await reader(replies: [], launches: false).read() == .failure(.failed))
    }

    @Test func speaksTheHandshakeThenReadsAccountAndLimits() async throws {
        let captured = Captured()
        let result = await reader(replies: [initialized, chatgpt, limits], captured: captured).read()
        #expect(try result.get().windows.first?.percent == 20)
        #expect(captured.arguments == ["app-server"])
        let methods = captured.sent.compactMap { line -> String? in
            (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["method"] as? String
        }
        #expect(methods == ["initialize", "initialized", "account/read", "account/rateLimits/read"])
        #expect(captured.environment["PATH"]?.hasPrefix("/h/.n/bin:") == true)
        #expect(captured.environment["PATH"]?.hasSuffix(":/usr/bin:/bin") == true)
        #expect(captured.closed)
    }

    @Test func skipsNotificationsBeforeAResponse() async throws {
        let noisy = #"{"method":"account/updated","params":{}}"# + "\n" + initialized
        let result = await reader(replies: [noisy, chatgpt, limits]).read()
        #expect(try result.get().windows.count == 1)
    }

    @Test func anAPIKeyOrNoAccountHasNoSubscriptionAndNeverAsksForLimits() async {
        let captured = Captured()
        let apiKey = #"{"id":2,"result":{"account":{"type":"apiKey"}}}"#
        #expect(await reader(replies: [initialized, apiKey], captured: captured).read() == .failure(.noSubscription))
        #expect(!captured.sent.contains { $0.contains("rateLimits") })
        let none = #"{"id":2,"result":{"account":null}}"#
        #expect(await reader(replies: [initialized, none]).read() == .failure(.noSubscription))
    }

    @Test func aJSONRPCErrorFails() async {
        let error = #"{"id":3,"error":{"code":-1,"message":"x"}}"#
        #expect(await reader(replies: [initialized, chatgpt, error]).read() == .failure(.failed))
    }

    @Test func theChildEndingEarlyFails() async {
        #expect(await reader(replies: [initialized]).read() == .failure(.failed))
    }
}
