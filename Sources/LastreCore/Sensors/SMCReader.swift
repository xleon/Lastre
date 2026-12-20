import Foundation
import IOKit

/// Decoding of the SMC value types this app reads.
public enum SMCValue {
    /// `flt ` (little-endian float), `fpe2` (big-endian unsigned 14.2), `ui8` and `ui16` (big-endian).
    /// `nil` for any other type or a short buffer.
    public static func decode(type: String, bytes: [UInt8]) -> Double? {
        switch type {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let bits = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
            return Double(Float(bitPattern: bits))
        case "fpe2":
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4
        case "ui8 ":
            guard let first = bytes.first else { return nil }
            return Double(first)
        case "ui16":
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
        default:
            return nil
        }
    }
}

/// A connection to `AppleSMC` that stays open and reads keys by their four-character name.
/// Works without root. Other sensor blocks (power per component) reuse it through `read(key:)`.
///
/// Not `Sendable`: the owner serializes the calls (see `SensorsClient`).
public final class SMCReader {
    // Layout of `SMCKeyData`, an 80-byte struct (the SMC's `kSMCHandleYPCEvent` selector).
    private static let structSize = 80
    private static let keyOffset = 0
    private static let dataSizeOffset = 28
    private static let dataTypeOffset = 32
    private static let data8Offset = 42
    private static let bytesOffset = 48
    private static let selector: UInt32 = 2
    private static let readKeyInfo: UInt8 = 9
    private static let readBytes: UInt8 = 5

    private var connection: io_connect_t = 0

    /// `nil` when `AppleSMC` can't be opened.
    public init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    }

    deinit {
        IOServiceClose(connection)
    }

    /// The numeric value of `key`, or `nil` if the key doesn't exist or has a type that isn't decoded.
    public func read(key: String) -> Double? {
        guard let code = Self.fourCharCode(key) else { return nil }

        var input = [UInt8](repeating: 0, count: Self.structSize)
        Self.put(code, into: &input, at: Self.keyOffset)
        input[Self.data8Offset] = Self.readKeyInfo
        guard let info = call(input) else { return nil }

        let size = Int(Self.uint32(info, at: Self.dataSizeOffset))
        let type = Self.string(Self.uint32(info, at: Self.dataTypeOffset))
        guard size > 0, size <= 32 else { return nil }

        var request = [UInt8](repeating: 0, count: Self.structSize)
        Self.put(code, into: &request, at: Self.keyOffset)
        Self.put(UInt32(size), into: &request, at: Self.dataSizeOffset)
        request[Self.data8Offset] = Self.readBytes
        guard let output = call(request) else { return nil }
        return SMCValue.decode(type: type, bytes: Array(output[Self.bytesOffset..<(Self.bytesOffset + size)]))
    }

    private func call(_ input: [UInt8]) -> [UInt8]? {
        var output = [UInt8](repeating: 0, count: Self.structSize)
        var outputSize = Self.structSize
        let status = input.withUnsafeBytes { inBuffer in
            output.withUnsafeMutableBytes { outBuffer in
                IOConnectCallStructMethod(
                    connection, Self.selector, inBuffer.baseAddress, Self.structSize, outBuffer.baseAddress, &outputSize
                )
            }
        }
        // Byte 40 is the SMC result: 0 is success, anything else (e.g. 132, key not found) is a miss.
        guard status == KERN_SUCCESS, output[40] == 0 else { return nil }
        return output
    }

    private static func fourCharCode(_ key: String) -> UInt32? {
        let bytes = Array(key.utf8)
        guard bytes.count == 4 else { return nil }
        return bytes.reduce(0) { $0 << 8 | UInt32($1) }
    }

    private static func string(_ code: UInt32) -> String {
        String(decoding: [UInt8(code >> 24 & 0xff), UInt8(code >> 16 & 0xff), UInt8(code >> 8 & 0xff), UInt8(code & 0xff)], as: UTF8.self)
    }

    /// The struct is in host byte order (little-endian on every supported Mac).
    private static func put(_ value: UInt32, into buffer: inout [UInt8], at offset: Int) {
        for index in 0..<4 { buffer[offset + index] = UInt8(value >> (8 * UInt32(index)) & 0xff) }
    }

    private static func uint32(_ buffer: [UInt8], at offset: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(buffer[offset + $1]) << (8 * UInt32($1)) }
    }
}
