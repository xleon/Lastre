import Foundation

/// One installed runtime as `xcrun simctl runtime list -j` reports it.
public struct SimRuntime: Sendable, Equatable {
    /// The UUID `simctl runtime delete` takes.
    public var identifier: String
    /// The id devices are listed under, such as `com.apple.CoreSimulator.SimRuntime.iOS-27-2`.
    public var runtimeIdentifier: String
    public var platformIdentifier: String
    public var version: String
    public var deletable: Bool
    public var lastUsedAt: Date?
    public var sizeBytes: Int64

    public init(
        identifier: String, runtimeIdentifier: String, platformIdentifier: String, version: String,
        deletable: Bool, lastUsedAt: Date? = nil, sizeBytes: Int64
    ) {
        self.identifier = identifier
        self.runtimeIdentifier = runtimeIdentifier
        self.platformIdentifier = platformIdentifier
        self.version = version
        self.deletable = deletable
        self.lastUsedAt = lastUsedAt
        self.sizeBytes = sizeBytes
    }

    /// `[27, 2]`, compared element by element. A part that isn't a number counts as 0.
    var versionNumbers: [Int] { version.split(separator: ".").map { Int($0) ?? 0 } }
    /// The script's family: platform and major version.
    var family: String { platformIdentifier + "/" + (version.split(separator: ".").first.map(String.init) ?? version) }
}

public enum SimRuntimes {
    private struct Entry: Decodable {
        var identifier: String
        var runtimeIdentifier: String
        var platformIdentifier: String
        var version: String
        var deletable: Bool?
        var lastUsedAt: String?
        var sizeBytes: Int64?
    }

    /// The runtimes of `simctl runtime list -j` (a dictionary keyed by identifier), oldest version first.
    public static func parse(_ data: Data) throws -> [SimRuntime] {
        let entries = try JSONDecoder().decode([String: Entry].self, from: data)
        let formatter = ISO8601DateFormatter()
        let runtimes = entries.values.map {
            SimRuntime(
                identifier: $0.identifier, runtimeIdentifier: $0.runtimeIdentifier,
                platformIdentifier: $0.platformIdentifier, version: $0.version,
                deletable: $0.deletable ?? false,
                lastUsedAt: $0.lastUsedAt.flatMap { formatter.date(from: $0) },
                sizeBytes: $0.sizeBytes ?? 0)
        }
        return runtimes.sorted {
            $0.versionNumbers == $1.versionNumbers ? $0.identifier < $1.identifier : $0.versionNumbers.lexicographicallyPrecedes($1.versionNumbers)
        }
    }
}
