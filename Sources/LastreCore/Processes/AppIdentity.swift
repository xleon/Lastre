import Darwin
import Foundation

/// The name and bundle of the app a process belongs to.
public struct AppIdentity: Equatable, Sendable {
    public var name: String
    /// The outermost `.app` containing the executable, if any.
    public var bundlePath: String?

    public init(name: String, bundlePath: String?) {
        self.name = name
        self.bundlePath = bundlePath
    }

    /// Resolves a pid through `proc_pidpath`. Falls back to `fallbackName` if the path can't be read.
    public static func resolve(pid: pid_t, fallbackName: String = "") -> AppIdentity {
        guard let path = executablePath(pid: pid) else {
            return AppIdentity(name: fallbackName.isEmpty ? "\(pid)" : fallbackName, bundlePath: nil)
        }
        return resolve(executablePath: path)
    }

    /// The absolute path `proc_pidpath` gives, however the program was launched.
    static func executablePath(pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        // `length` counts the path's bytes, without the terminating null.
        return String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// Pure part of `resolve(pid:)`: a `Code.app/…/Code Helper.app/…/Code Helper` path
    /// resolves to the outermost `.app`; with none, to the executable's name.
    public static func resolve(executablePath: String) -> AppIdentity {
        let components = executablePath.split(separator: "/", omittingEmptySubsequences: true)
        guard let index = components.firstIndex(where: { $0.hasSuffix(".app") }) else {
            return AppIdentity(name: components.last.map(String.init) ?? executablePath, bundlePath: nil)
        }
        let bundlePath = "/" + components[...index].joined(separator: "/")
        let fallback = String(components[index].dropLast(".app".count))
        let info = Bundle(path: bundlePath)?.infoDictionary
        let name = (info?["CFBundleDisplayName"] as? String).flatMap(nonEmpty)
            ?? (info?["CFBundleName"] as? String).flatMap(nonEmpty)
            ?? fallback
        return AppIdentity(name: name, bundlePath: bundlePath)
    }

    private static func nonEmpty(_ string: String) -> String? { string.isEmpty ? nil : string }
}
