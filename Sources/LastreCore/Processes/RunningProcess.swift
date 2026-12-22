import Foundation

/// Where a process runs from: what tells whether a folder is being used.
public struct RunningProcess: Equatable, Sendable {
    public var executable: URL
    /// `nil` when it can't be read.
    public var workingDirectory: URL?

    public init(executable: URL, workingDirectory: URL?) {
        self.executable = executable
        self.workingDirectory = workingDirectory
    }
}
