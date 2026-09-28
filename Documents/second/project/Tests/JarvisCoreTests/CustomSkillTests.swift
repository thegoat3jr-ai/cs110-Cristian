import XCTest
@testable import JarvisLocal

final class CustomSkillTests: XCTestCase {
    func testSkillStoresOrderedActionsAndCanBeDisabled() {
        var skill = JarvisCustomSkill(name: "Morning", trigger: "start my morning", detail: "", actions: ["what time is it", "add task review email"])
        XCTAssertEqual(skill.actions, ["what time is it", "add task review email"])
        skill.isEnabled = false
        XCTAssertFalse(skill.isEnabled)
    }

    func testSkillRoundTripsThroughCodable() throws {
        let skill = JarvisCustomSkill(name: "Study", trigger: "study mode", detail: "Focus", actions: ["add task open notes"])
        let data = try JSONEncoder().encode([skill])
        let restored = try JSONDecoder().decode([JarvisCustomSkill].self, from: data)
        XCTAssertEqual(restored, [skill])
    }
}
