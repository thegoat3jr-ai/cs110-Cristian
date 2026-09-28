import XCTest
@testable import JarvisLocal

final class JarvisCoreTests: XCTestCase {
    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: "jarvis.local.memory.v1")
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: "jarvis.local.memory.v1")
        super.tearDown()
    }

    func testMemoryPersistsAcrossStoreRecreation() {
        let first = LocalMemory()
        first.remember("I prefer short answers")

        let recreated = LocalMemory()
        XCTAssertEqual(recreated.values, ["I prefer short answers"])
    }

    func testEmptyMemoryIsExplicit() {
        XCTAssertEqual(LocalMemory().summary, "No saved memories.")
    }

    func testPermissionStateMapping() {
        XCTAssertEqual(JarvisPermissionState.resolve(granted: true, previouslyGranted: true), .granted)
        XCTAssertEqual(JarvisPermissionState.resolve(granted: false, previouslyGranted: false), .denied)
        XCTAssertEqual(JarvisPermissionState.resolve(granted: false, previouslyGranted: true), .revoked)
    }

    func testToolRegistryStartsDisabledAndRequiresExplicitEnablement() {
        let suiteName = "jarvis.tool-registry.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let registry = JarvisToolRegistry(defaults: defaults)

        XCTAssertEqual(registry.availability(of: "local.notes"), .disabled)
        XCTAssertTrue(registry.setEnabled(true, for: "local.notes", defaults: defaults))
        XCTAssertEqual(registry.availability(of: "local.notes"), .needsPermission([.localRead, .localWrite]))
        XCTAssertEqual(registry.availability(of: "local.notes", grantedPermissions: [.localRead, .localWrite]), .available)
    }

    func testToolRegistryPersistsEnablementAndOnlyCreatesPreviews() {
        let suiteName = "jarvis.tool-registry.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let first = JarvisToolRegistry(defaults: defaults)
        XCTAssertTrue(first.setEnabled(true, for: "local.cleanup-preview", defaults: defaults))

        let recreated = JarvisToolRegistry(defaults: defaults)
        let preview = recreated.preview("local.cleanup-preview", request: "Review Downloads")
        XCTAssertEqual(preview?.title, "Preview: Cleanup preview")
        XCTAssertEqual(preview?.detail, "Review Downloads")
        XCTAssertTrue(preview?.requiresConfirmation == true)
        XCTAssertEqual(recreated.availability(of: "local.cleanup-preview", grantedPermissions: [.localRead, .localWrite]), .available)
    }
}
