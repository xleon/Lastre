import Testing
@testable import LastreCore

@Suite struct HistoryTests {
    @Test func startsEmpty() {
        let history = History<Int>(capacity: 3)
        #expect(history.isEmpty)
        #expect(history.count == 0)
        #expect(history.latest == nil)
        #expect(history.values.isEmpty)
    }

    @Test func keepsOrderBelowCapacity() {
        var history = History<Int>(capacity: 5)
        [1, 2, 3].forEach { history.append($0) }
        #expect(history.values == [1, 2, 3])
        #expect(history.latest == 3)
        #expect(history.count == 3)
    }

    @Test func wrapsAroundDroppingOldest() {
        var history = History<Int>(capacity: 3)
        (1...5).forEach { history.append($0) }
        #expect(history.values == [3, 4, 5])
        #expect(history.latest == 5)
        #expect(history.count == 3)
        history.append(6)
        #expect(history.values == [4, 5, 6])
    }

    @Test func capacityOne() {
        var history = History<Int>(capacity: 1)
        history.append(1)
        history.append(2)
        #expect(history.values == [2])
        #expect(history.latest == 2)
    }

    @Test func defaultCapacityIsSixty() {
        var history = History<Int>()
        (0..<100).forEach { history.append($0) }
        #expect(history.count == 60)
        #expect(history.values.first == 40)
        #expect(history.values.last == 99)
    }

    @Test func equalityIgnoresTheRotationOfTheBuffer() {
        var rotated = History<Int>(capacity: 3)
        [9, 1, 2, 3].forEach { rotated.append($0) }
        var plain = History<Int>(capacity: 3)
        [1, 2, 3].forEach { plain.append($0) }
        #expect(rotated.values == plain.values)
        #expect(rotated == plain)
        plain.append(4)
        #expect(rotated != plain)
    }
}
