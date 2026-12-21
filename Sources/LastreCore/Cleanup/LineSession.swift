import Foundation

/// A running child process you talk to one line at a time: lines go to its stdin, lines come from its stdout.
public protocol LineSession: Sendable {
    func send(_ line: String) throws
    /// The next stdout line, or `nil` once the process closed its output or the session was closed.
    func nextLine() async -> String?
    /// Ends the session: closes stdin and stops the process. Safe to call more than once.
    func close()
}

/// Starts a `LineSession`. A protocol so readers that speak JSON-RPC can be tested without a real CLI.
public protocol LineSessionStarting: Sendable {
    func start(_ executable: URL, _ arguments: [String]) throws -> any LineSession
}

/// Runs the child with `Process` and pipes. Unlike `ProcessRunner`, stdin stays open for requests.
public struct ProcessLineRunner: LineSessionStarting {
    /// Variables set on top of the app's own environment (e.g. a `PATH` for the child).
    public var environment: [String: String]

    public init(environment: [String: String] = [:]) {
        self.environment = environment
    }

    public func start(_ executable: URL, _ arguments: [String]) throws -> any LineSession {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        var merged = ProcessInfo.processInfo.environment
        merged.merge(environment) { _, new in new }
        process.environment = merged
        let stdin = Pipe()
        let stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        // Writing to a process that already exited must fail with an error, not kill the app with SIGPIPE.
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        let session = ProcessLineSession(process: process, stdin: stdin, stdout: stdout)
        try session.launch()
        return session
    }
}

private final class PendingBytes: @unchecked Sendable {
    var data = Data()
}

private final class ProcessLineSession: LineSession, @unchecked Sendable {
    private let process: Process
    private let stdin: Pipe
    private let stdout: Pipe
    private let lines: AsyncStream<String>
    private let continuation: AsyncStream<String>.Continuation
    private var iterator: AsyncStream<String>.Iterator
    private let lock = NSLock()
    private var closed = false

    init(process: Process, stdin: Pipe, stdout: Pipe) {
        self.process = process
        self.stdin = stdin
        self.stdout = stdout
        (lines, continuation) = AsyncStream<String>.makeStream()
        iterator = lines.makeAsyncIterator()
    }

    func launch() throws {
        // Only the readability handler touches it, and it never runs concurrently with itself.
        let pending = PendingBytes()
        let continuation = continuation
        stdout.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                if !pending.data.isEmpty { continuation.yield(String(decoding: pending.data, as: UTF8.self)) }
                continuation.finish()
                return
            }
            pending.data.append(data)
            while let newline = pending.data.firstIndex(of: UInt8(ascii: "\n")) {
                continuation.yield(String(decoding: pending.data[pending.data.startIndex..<newline], as: UTF8.self))
                pending.data.removeSubrange(pending.data.startIndex...newline)
            }
        }
        do {
            try process.run()
        } catch {
            stdout.fileHandleForReading.readabilityHandler = nil
            throw CommandError.launchFailed(error.localizedDescription)
        }
        // The parent's copy of the read end of stdin and write end of stdout would keep the pipes open.
        try? stdout.fileHandleForWriting.close()
        try? stdin.fileHandleForReading.close()
    }

    func send(_ line: String) throws {
        try stdin.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8))
    }

    func nextLine() async -> String? {
        await iterator.next()
    }

    func close() {
        lock.lock()
        if closed { lock.unlock(); return }
        closed = true
        lock.unlock()
        try? stdin.fileHandleForWriting.close()
        stdout.fileHandleForReading.readabilityHandler = nil
        continuation.finish()
        let process = process
        if process.isRunning {
            process.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
        }
    }

    deinit { close() }
}
