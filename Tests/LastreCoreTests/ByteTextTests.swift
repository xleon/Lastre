import Foundation
import Testing

@testable import LastreCore

struct ByteTextTests {
    @Test func zeroIsWrittenInDigits() {
        #expect(ByteText.file(0).hasPrefix("0"))
        #expect(!ByteText.file(0).localizedCaseInsensitiveContains("byte"))
    }

    @Test(arguments: [Int64(1), 400, 1_000, 23_400_000_000])
    func otherValuesFollowTheSystemFormat(bytes: Int64) {
        #expect(ByteText.file(bytes) == ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
    }
}
