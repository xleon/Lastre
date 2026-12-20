import Foundation

/// Whether Xcode is open. Categories the script marks as XCODE_SENSITIVE stay locked meanwhile.
public protocol XcodeStatus: Sendable {
    func isRunning() async -> Bool
}

/// `pgrep -xq Xcode`, as the script does (`xcode_running`).
public struct PgrepXcodeStatus: XcodeStatus {
    private let runner: any CommandRunning

    public init(runner: any CommandRunning = ProcessRunner()) {
        self.runner = runner
    }

    public func isRunning() async -> Bool {
        let result = try? await runner.run(URL(filePath: "/usr/bin/pgrep"), ["-xq", "Xcode"], timeout: .seconds(5))
        return result?.status == 0
    }
}
