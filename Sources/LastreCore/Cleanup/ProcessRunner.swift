import Foundation

public struct CommandResult: Sendable, Equatable {
    public var status: Int32
    public var stdout: String
    public var stderr: String

    public init(status: Int32, stdout: String = "", stderr: String = "") {
        self.status = status
        self.stdout = stdout
        self.stderr = stderr
    }
}

public enum CommandError: Error, Equatable, Sendable {
    case launchFailed(String)
    case timedOut
}

/// Runs an executable by absolute path. A protocol so the executor and scanners can be tested.
public protocol CommandRunning: Sendable {
    func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult
}

/// Runs `Process` with both pipes drained concurrently (so large JSON doesn't block), a timeout and
/// cancellation. On either, the process gets SIGTERM and, 2 s later, SIGKILL.
public struct ProcessRunner: CommandRunning {
    /// Variables set on top of the app's own environment (e.g. a `PATH` for the child).
    public var environment: [String: String]

    public init(environment: [String: String] = [:]) {
        self.environment = environment
    }

    public func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult {
        try Task.checkCancellation()
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        // `git status` must not take `index.lock` in worktrees agents are working in, nor ask for credentials.
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        environment["GIT_TERMINAL_PROMPT"] = "0"
        environment.merge(self.environment) { _, new in new }
        process.environment = environment
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        process.standardInput = FileHandle.nullDevice

        let control = Control(process)
        let outTask = Task.detached { (try? stdout.fileHandleForReading.readToEnd()) ?? Data() }
        let errTask = Task.detached { (try? stderr.fileHandleForReading.readToEnd()) ?? Data() }
        let timer = Task {
            try await Task.sleep(for: timeout)
            control.stop(timedOut: true)
        }
        defer { timer.cancel() }

        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    process.terminationHandler = { _ in continuation.resume() }
                    do {
                        try control.launch()
                        // The parent's copies of the write ends would keep the readers waiting for EOF.
                        try? stdout.fileHandleForWriting.close()
                        try? stderr.fileHandleForWriting.close()
                    } catch {
                        try? stdout.fileHandleForWriting.close()
                        try? stderr.fileHandleForWriting.close()
                        continuation.resume(throwing: error)
                    }
                }
            } onCancel: {
                control.stop(timedOut: false)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw CommandError.launchFailed(String(describing: error))
        }

        let out = await outTask.value
        let err = await errTask.value
        if control.state.timedOut { throw CommandError.timedOut }
        if control.state.cancelled { throw CancellationError() }
        return CommandResult(
            status: process.terminationStatus,
            stdout: String(decoding: out, as: UTF8.self),
            stderr: String(decoding: err, as: UTF8.self)
        )
    }

    /// Serializes launch against stop so a cancellation can't race the process starting.
    private final class Control: @unchecked Sendable {
        struct State { var cancelled = false; var timedOut = false }

        private let lock = NSLock()
        private let process: Process
        private var _state = State()

        init(_ process: Process) { self.process = process }

        var state: State { lock.withLock { _state } }

        func launch() throws {
            try lock.withLock {
                if _state.cancelled || _state.timedOut { throw CancellationError() }
                try process.run()
            }
        }

        func stop(timedOut: Bool) {
            let pid: Int32? = lock.withLock {
                if timedOut { _state.timedOut = true } else { _state.cancelled = true }
                guard process.isRunning else { return nil }
                process.terminate()
                return process.processIdentifier
            }
            guard let pid else { return }
            Task.detached {
                try? await Task.sleep(for: .seconds(2))
                if kill(pid, 0) == 0 { kill(pid, SIGKILL) }
            }
        }
    }
}
