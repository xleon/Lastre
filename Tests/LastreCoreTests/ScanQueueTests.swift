import Foundation
import Testing

@testable import LastreCore

@Suite(.timeLimit(.minutes(1)))
struct ScanQueueTests {
    private actor Log {
        private(set) var running = 0
        private(set) var maxRunning = 0
        private(set) var order: [Int] = []

        func start(_ id: Int) {
            running += 1
            maxRunning = max(maxRunning, running)
            order.append(id)
        }

        func end() { running -= 1 }
    }

    private struct Failure: Error {}

    /// Holds the queue until `open` is finished, and returns once it is held.
    private func hold(_ queue: ScanQueue) async -> (open: AsyncStream<Void>.Continuation, task: Task<Void, any Error>) {
        let (gate, open) = AsyncStream<Void>.makeStream()
        let (started, didStart) = AsyncStream<Void>.makeStream()
        let task = Task {
            try await queue.run {
                didStart.finish()
                for await _ in gate {}
            }
        }
        for await _ in started {}
        return (open, task)
    }

    private func waitForWaiters(_ count: Int, in queue: ScanQueue) async {
        while await queue.waitingCount != count { await Task.yield() }
    }

    @Test func runsOneAtATimeInArrivalOrder() async throws {
        let queue = ScanQueue()
        let log = Log()
        let first = await hold(queue)
        var tasks: [Task<Void, any Error>] = []
        for id in 0..<5 {
            tasks.append(Task {
                try await queue.run {
                    await log.start(id)
                    await Task.yield()
                    await log.end()
                }
            })
            await waitForWaiters(id + 1, in: queue)
        }
        first.open.finish()
        try await first.task.value
        for task in tasks { try await task.value }
        #expect(await log.maxRunning == 1)
        #expect(await log.order == [0, 1, 2, 3, 4])
    }

    @Test func aFailureLetsTheNextOneRun() async throws {
        let queue = ScanQueue()
        await #expect(throws: Failure.self) { try await queue.run { throw Failure() } }
        #expect(try await queue.run { 7 } == 7)
    }

    @Test func aCancelledWaiterLeavesWithoutRunning() async throws {
        let queue = ScanQueue()
        let log = Log()
        let first = await hold(queue)
        let waiting = Task { try await queue.run { await log.start(1) } }
        await waitForWaiters(1, in: queue)
        waiting.cancel()
        // It ends while the first one still holds the queue.
        await #expect(throws: CancellationError.self) { try await waiting.value }
        first.open.finish()
        try await first.task.value
        #expect(try await queue.run { 7 } == 7)
        #expect(await log.order.isEmpty)
    }
}
