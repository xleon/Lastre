import Foundation

/// A runtime older than the newest one of its major version.
public struct SupersededRuntime: Sendable, Equatable {
    public var runtime: SimRuntime
    /// The newest runtime of the same family, which stays.
    public var keeping: SimRuntime
}

public enum SupersededRuntimes {
    /// A literal copy of the script's rule. The family is the platform and the major version, and the
    /// newest runtime of each family is kept. The rest are candidates unless they aren't `deletable`
    /// or a booted device runs them (`bootedRuntimeIDs` are the keys booted devices are listed under).
    /// Oldest first. (One deliberate difference: a runtime with the same version as the newest isn't a candidate.)
    public static func select(_ runtimes: [SimRuntime], bootedRuntimeIDs: Set<String>) -> [SupersededRuntime] {
        let ordered = runtimes.sorted {
            $0.versionNumbers == $1.versionNumbers
                ? $0.identifier < $1.identifier
                : $0.versionNumbers.lexicographicallyPrecedes($1.versionNumbers)
        }
        // Ascending, so the last runtime of a family is its newest.
        var newest: [String: SimRuntime] = [:]
        for runtime in ordered { newest[runtime.family] = runtime }
        return ordered.compactMap { runtime in
            // Strictly older: a second runtime of the same version (a per-device build) isn't "superseded".
            guard let keeping = newest[runtime.family],
                  runtime.versionNumbers.lexicographicallyPrecedes(keeping.versionNumbers),
                  runtime.deletable,
                  !bootedRuntimeIDs.contains(where: { RuntimeName.device($0, uses: runtime.runtimeIdentifier) })
            else { return nil }
            return SupersededRuntime(runtime: runtime, keeping: keeping)
        }
    }
}
