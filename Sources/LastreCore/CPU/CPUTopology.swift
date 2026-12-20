import Foundation

/// Works out which logical CPUs are performance and which are efficiency cores.
public enum CPUTopology {
    /// Decodes the IORegistry `cluster-type` property, a NUL-terminated string stored as data (`"E"`, `"P"`).
    public static func decodeClusterType(_ data: Data) -> String? {
        let bytes = data.filter { $0 != 0 }
        guard !bytes.isEmpty else { return nil }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// The kind of each of `count` logical CPUs.
    ///
    /// The IORegistry is the source of truth (`clusterTypes` maps a logical CPU index to `"P"` or `"E"`).
    /// Without it, the first `efficiencyCount` CPUs are efficiency cores (`hw.perflevel1.logicalcpu`) and the rest
    /// performance. Without either (Intel), every CPU is `unknown`.
    public static func kinds(clusterTypes: [Int: String], efficiencyCount: Int?, count: Int) -> [CoreKind] {
        guard count > 0 else { return [] }
        if (0..<count).allSatisfy({ clusterTypes[$0] == "P" || clusterTypes[$0] == "E" }) {
            return (0..<count).map { clusterTypes[$0] == "E" ? .efficiency : .performance }
        }
        guard let efficiencyCount, efficiencyCount > 0, efficiencyCount < count else {
            return Array(repeating: .unknown, count: count)
        }
        return (0..<count).map { $0 < efficiencyCount ? .efficiency : .performance }
    }
}
