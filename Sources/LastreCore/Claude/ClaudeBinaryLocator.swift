import Foundation

/// Finds the `claude` executable. An app opened from Finder doesn't inherit the terminal's `PATH`.
public struct ClaudeBinaryLocator: Sendable {
    var home: String
    var isExecutable: @Sendable (String) -> Bool
    var runShell: @Sendable () -> String?

    public init() {
        self.init(
            home: NSHomeDirectory(),
            isExecutable: { FileManager.default.isExecutableFile(atPath: $0) },
            runShell: { Self.loginShellLookup() }
        )
    }

    init(
        home: String,
        isExecutable: @escaping @Sendable (String) -> Bool,
        runShell: @escaping @Sendable () -> String?
    ) {
        self.home = home
        self.isExecutable = isExecutable
        self.runShell = runShell
    }

    public func locate() -> URL? {
        let candidates = [
            "\(home)/.local/bin/claude",
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
            "\(home)/.claude/local/claude",
        ]
        if let path = candidates.first(where: isExecutable) { return URL(fileURLWithPath: path) }
        guard let found = runShell()?.trimmingCharacters(in: .whitespacesAndNewlines),
              found.hasPrefix("/"), isExecutable(found) else { return nil }
        return URL(fileURLWithPath: found)
    }

    private static func loginShellLookup() -> String? {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-lc", "command -v claude"]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        do { try process.run() } catch { return nil }
        let timer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 3, execute: timer)
        let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
        process.waitUntilExit()
        timer.cancel()
        guard process.terminationStatus == 0 else { return nil }
        // Interactive shells may print noise first; the path is the last line.
        return String(decoding: data, as: UTF8.self)
            .split(separator: "\n").last.map(String.init)
    }
}
