import XCTest
@testable import GymManager

final class DateUtilityTests: XCTestCase {
    func testDateKeyRoundTrip() throws {
        let original = try XCTUnwrap(GMDate.fromDateKey("2026-08-24"))
        XCTAssertEqual(GMDate.dateKey(original), "2026-08-24")
    }

    @MainActor
    func testWeekRangeContainsSevenDays() {
        let range = CalendarViewModel.range(for: Date(timeIntervalSince1970: 1_777_000_000), mode: .week)
        XCTAssertEqual(range.duration, 7 * 24 * 60 * 60, accuracy: 1)
    }
}
