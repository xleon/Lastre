import Foundation

/// Sizes a directory tree as `du -sk` does (allocated bytes), without launching a process. It only
/// differs by counting hard links once per link, and it can be cancelled.
public enum DirectorySizer {
    /// How often (in entries) the loop checks for cancellation.
    static let cancellationStride = 1000

    /// Allocated bytes of `url` and everything below it. A missing path is 0.
    /// Synchronous on purpose (`FileManager.DirectoryEnumerator` can't be iterated from async code):
    /// call it from a detached task. Throws `CancellationError` if the task is cancelled.
    public static func allocatedBytes(of url: URL) throws -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey]
        var total = size(of: url)
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else { return total }
        var visited = 0
        for case let entry as URL in enumerator {
            visited += 1
            if visited % cancellationStride == 0 { try Task.checkCancellation() }
            total += size(of: entry)
        }
        return total
    }

    private static func size(of url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey])
        return Int64(values?.totalFileAllocatedSize ?? 0)
    }
}
