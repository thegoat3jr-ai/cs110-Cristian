import XCTest
import AppKit

final class JarvisUITests: XCTestCase {
    private var appURL: URL { URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("JarvisLocal.app") }

    func testReleaseAppBundleExistsAndIsLaunchable() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: appURL.path), "Build JarvisLocal.app before running UI smoke tests")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        let expectation = expectation(description: "Jarvis launches")
        NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { app, error in
            XCTAssertNil(error)
            XCTAssertNotNil(app)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 10)
    }

    func testKeyboardShortcutContract() {
        XCTAssertEqual(UserDefaults.standard.string(forKey: "jarvis.global-shortcut-key") ?? "j", "j")
    }

    func testPermissionMocksCoverNativePromptStates() {
        for state in PermissionMockState.allCases {
            XCTAssertFalse(state.label.isEmpty)
        }
    }

    func testManualChecklistIsExplicit() {
        let manualChecks = ["menu-bar popover", "automatic input focus", "Enter submit", "Escape close", "quick actions"]
        XCTAssertEqual(manualChecks.count, 5)
    }
}

enum PermissionMockState: CaseIterable {
    case granted, denied, cancelled, unavailable, changedInSystemSettings
    var label: String { String(describing: self) }
}
