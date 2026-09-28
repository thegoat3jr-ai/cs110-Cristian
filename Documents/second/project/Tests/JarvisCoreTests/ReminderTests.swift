import XCTest
@testable import JarvisLocal

final class ReminderTests: XCTestCase {
    func testParsesTomorrowMorningReminder() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let result = ReminderParser.parse("Remind me tomorrow at 9 AM to call Mom", now: now)
        guard case .success(let draft) = result else { return XCTFail("Reminder did not parse") }
        XCTAssertEqual(draft.title, "call Mom")
        XCTAssertEqual(Calendar.current.component(.hour, from: draft.date), 9)
        let start = Calendar.current.startOfDay(for: now)
        let end = Calendar.current.startOfDay(for: draft.date)
        XCTAssertEqual(Calendar.current.dateComponents([.day], from: start, to: end).day, 1)
        XCTAssertEqual(draft.listName, "Reminders")
    }

    func testRejectsMissingTitle() {
        XCTAssertEqual(ReminderParser.parse("Remind me tomorrow at 9 AM"), .failure(.missingTitle))
    }
}
