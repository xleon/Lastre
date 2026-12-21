import Foundation

/// Finds an agent's CLI executable. An app opened from Finder doesn't inherit the terminal's `PATH`.
public struct BinaryLocator: Sendable {
    var name: String
    /// Absolute paths to try first; a leading `~/` stands for the home folder.
    var candidates: [String]
    var home: String
    var isExecutable: @Sendable (String) -> Bool
    var runShell: @Sendable (String) -> String?

    public init(name: String, candidates: [String]) {
        self.init(
            name: name,
            candidates: candidates,
            home: NSHomeDirectory(),
            isExecutable: { FileManager.default.isExecutableFile(atPath: $0) },
            runShell: { Self.loginShellLookup($0) }
        )
    }

    init(
        name: String,
        candidates: [String],
        home: String,
        isExecutable: @escaping @Sendable (String) -> Bool,
        runShell: @escaping @Sendable (String) -> String?
    ) {
        self.name = name
        self.candidates = candidates
        self.home = home
        self.isExecutable = isExecutable
        self.runShell = runShell
    }

    public func locate() -> URL? {
        let paths = candidates.map { $0.hasPrefix("~/") ? home + $0.dropFirst() : $0 }
        if let path = paths.first(where: isExecutable) { return URL(fileURLWithPath: path) }
        guard let found = runShell(name)?.trimmingCharacters(in: .whitespacesAndNewlines),
              found.hasPrefix("/"), isExecutable(found) else { return nil }
        return URL(fileURLWithPath: found)
    }

    private static func loginShellLookup(_ name: String) -> String? {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        // The name is passed as a positional parameter, never interpolated into the script.
        process.arguments = ["-lc", "command -v \"$1\"", "sh", name]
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
