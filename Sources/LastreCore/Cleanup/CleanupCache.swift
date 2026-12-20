import Foundation

/// The result of one section's last scan.
public struct CleanupSnapshot: Codable, Sendable, Equatable {
    public var scannedAt: Date
    public var categories: [CleanupCategory]
    /// What the scan depended on besides time (`CleanupScanner.cacheKey`); a snapshot whose key no
    /// longer matches is stale. Missing in files written before it existed, which reads as `nil`.
    public var key: String?

    public init(scannedAt: Date, categories: [CleanupCategory], key: String? = nil) {
        self.scannedAt = scannedAt
        self.categories = categories
        self.key = key
    }

    /// The cache is refreshed when the popover opens if it is older than 10 minutes (docs/DESIGN.md).
    public static let staleInterval: TimeInterval = 600

    public func isStale(now: Date) -> Bool {
        now.timeIntervalSince(scannedAt) >= Self.staleInterval
    }
}

/// `~/Library/Caches/Lastre/cleanup.json`: `{version: 1, sections: {id: snapshot}}`. Reads are
/// forgiving (a corrupt file or another version is ignored); writes are atomic and serialized.
public actor CleanupCache {
    struct File: Codable {
        var version: Int
        var sections: [String: CleanupSnapshot]
    }

    static let version = 1

    private let url: URL

    /// `directory` is `~/Library/Caches/Lastre` in the app.
    public init(directory: URL) {
        url = directory.appending(path: "cleanup.json")
    }

    public func load() -> [String: CleanupSnapshot] {
        guard
            let data = try? Data(contentsOf: url),
            let file = try? Self.decoder.decode(File.self, from: data),
            file.version == Self.version
        else { return [:] }
        return file.sections
    }

    public func save(_ snapshot: CleanupSnapshot, for id: String) {
        var sections = load()
        sections[id] = snapshot
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try Self.encoder.encode(File(version: Self.version, sections: sections))
            try data.write(to: url, options: .atomic)
        } catch {
            // The cache is an optimization: a failed write only means a scan next time.
        }
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
