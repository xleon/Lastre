import Testing
@testable import LastreCore

@Suite struct SMCDecodingTests {
    @Test func decodesLittleEndianFloat() {
        // 1234.5 as an IEEE 754 float is 0x449A5000.
        #expect(SMCValue.decode(type: "flt ", bytes: [0x00, 0x50, 0x9A, 0x44]) == 1234.5)
    }

    @Test func decodesFPE2AsBigEndianFixedPoint() {
        // 0x1AF4 = 6900, / 4 = 1725 rpm.
        #expect(SMCValue.decode(type: "fpe2", bytes: [0x1A, 0xF4]) == 1725)
        #expect(SMCValue.decode(type: "fpe2", bytes: [0x00, 0x03]) == 0.75)
    }

    @Test func decodesIntegers() {
        #expect(SMCValue.decode(type: "ui8 ", bytes: [2]) == 2)
        #expect(SMCValue.decode(type: "ui16", bytes: [0x01, 0x02]) == 258)
    }

    @Test func rejectsUnknownTypesAndShortBuffers() {
        #expect(SMCValue.decode(type: "sp78", bytes: [0, 0]) == nil)
        #expect(SMCValue.decode(type: "flt ", bytes: [0, 0]) == nil)
        #expect(SMCValue.decode(type: "ui16", bytes: [1]) == nil)
        #expect(SMCValue.decode(type: "ui8 ", bytes: []) == nil)
    }
}
