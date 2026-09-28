import XCTest
import AppKit
@testable import JarvisLocal

@MainActor
final class ClipboardHistoryTests: XCTestCase {
    private let entriesKey = "jarvis.local.clipboard-history.entries.v1"
    private let enabledKey = "jarvis.local.clipboard-history.enabled.v1"
    private let pausedKey = "jarvis.local.clipboard-history.paused.v1"
    private var originalEntries: Any?
    private var originalEnabled: Any?
    private var originalPaused: Any?

    override func setUp() {
        super.setUp()
        let defaults = UserDefaults.standard
        originalEntries = defaults.object(forKey: entriesKey)
        originalEnabled = defaults.object(forKey: enabledKey)
        originalPaused = defaults.object(forKey: pausedKey)
        defaults.removeObject(forKey: entriesKey)
        defaults.removeObject(forKey: enabledKey)
        defaults.removeObject(forKey: pausedKey)
    }

    override func tearDown() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: entriesKey)
        defaults.removeObject(forKey: enabledKey)
        defaults.removeObject(forKey: pausedKey)
        if let originalEntries { defaults.set(originalEntries, forKey: entriesKey) }
        if let originalEnabled { defaults.set(originalEnabled, forKey: enabledKey) }
        if let originalPaused { defaults.set(originalPaused, forKey: pausedKey) }
        super.tearDown()
    }

    func testHistoryIsOffByDefaultAndExplainsPrivacy() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        XCTAssertFalse(history.isEnabled)
        XCTAssertTrue(history.entries.isEmpty)
        XCTAssertTrue(history.privacyNotice.contains("locally"))
        XCTAssertTrue(history.privacyNotice.contains("never sent to the AI automatically"))

        history.recordText("This must not be captured while disabled")
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testEnablePauseDisablePersistsOnlyTheOptInState() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        XCTAssertTrue(history.isEnabled)
        XCTAssertTrue(history.status.contains("Capturing"))

        history.togglePaused()
        XCTAssertTrue(history.isPaused)
        XCTAssertTrue(history.status.contains("Paused"))
        history.recordText("Paused text")
        XCTAssertTrue(history.entries.isEmpty)

        history.togglePaused()
        history.recordText("Captured text")
        XCTAssertEqual(history.entries.count, 1)

        history.setEnabled(false)
        XCTAssertFalse(history.isEnabled)
        XCTAssertTrue(history.status.contains("off"))
        history.recordText("Disabled text")
        XCTAssertEqual(history.entries.count, 1)
    }

    func testEnabledAndPausedStateSurviveRecreation() {
        let suiteName = "jarvis.clipboard-history.state.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let first = ClipboardHistoryStore(defaults: defaults, autoStartPolling: false)
        first.setEnabled(true)
        first.recordText("persisted state")
        first.togglePaused()

        let recreated = ClipboardHistoryStore(defaults: defaults, autoStartPolling: false)
        XCTAssertTrue(recreated.isEnabled)
        XCTAssertTrue(recreated.isPaused)
        XCTAssertEqual(recreated.entries.first?.text, "persisted state")

        recreated.togglePaused()
        recreated.recordText("after resume")
        XCTAssertEqual(recreated.entries.count, 2)
    }

    func testMalformedPersistedEntriesAreDiscardedSafely() throws {
        let malformed = ClipboardHistoryEntry(
            id: UUID(),
            kind: .text,
            createdAt: Date(),
            text: nil,
            imageData: nil,
            preview: "invalid"
        )
        do {
            let data = try JSONEncoder().encode([malformed])
            UserDefaults.standard.set(data, forKey: entriesKey)
        }

        let restored = ClipboardHistoryStore(autoStartPolling: false)
        XCTAssertTrue(restored.entries.isEmpty)
        XCTAssertNil(UserDefaults.standard.data(forKey: entriesKey))
    }

    func testCaptureSearchDeleteAndPersistenceAreLocal() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        history.recordText("buy milk")
        history.recordText("study Swift")
        history.recordImage(Data([1, 2, 3]))

        XCTAssertEqual(history.entries.count, 3)
        XCTAssertEqual(history.matchingEntries(for: "swift").count, 1)
        XCTAssertEqual(history.matchingEntries(for: "image").count, 1)

        let savedText = try? XCTUnwrap(history.entries.first(where: { $0.text == "buy milk" }))
        if let savedText {
            history.delete(savedText)
        }
        XCTAssertEqual(history.entries.count, 2)

        let restored = ClipboardHistoryStore(autoStartPolling: false)
        XCTAssertEqual(restored.entries.count, 2)
        XCTAssertFalse(restored.entries.contains(where: { $0.text == "buy milk" }))
        XCTAssertTrue(restored.entries.contains(where: { $0.text == "study Swift" }))
        XCTAssertTrue(restored.entries.contains(where: { $0.kind == .image && $0.imageData == Data([1, 2, 3]) }))
    }

    func testHistoryKeepsAtMostOneHundredEntries() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        for index in 0...100 {
            history.recordText("entry \(index)")
        }

        XCTAssertEqual(history.entries.count, ClipboardHistoryStore.maximumEntries)
        XCTAssertEqual(history.entries.first?.text, "entry 100")
        XCTAssertFalse(history.entries.contains(where: { $0.text == "entry 0" }))
    }

    func testClearAllDeletesPersistedEntries() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        history.recordText("private clipboard item")
        XCTAssertEqual(history.entries.count, 1)

        history.clearAll()

        XCTAssertTrue(history.entries.isEmpty)
        let restored = ClipboardHistoryStore(autoStartPolling: false)
        XCTAssertTrue(restored.entries.isEmpty)
    }

    func testEntryRoundTripKeepsTextAndImageKindsLocal() throws {
        let entries = [
            ClipboardHistoryEntry(id: UUID(), kind: .text, createdAt: Date(), text: "buy milk", imageData: nil, preview: "buy milk"),
            ClipboardHistoryEntry(id: UUID(), kind: .image, createdAt: Date(), text: nil, imageData: Data([1, 2, 3]), preview: "Image clipboard entry")
        ]
        let data = try JSONEncoder().encode(entries)
        let restored = try JSONDecoder().decode([ClipboardHistoryEntry].self, from: data)
        XCTAssertEqual(restored, entries)
    }

    private func makePasteboard() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("jarvis.clipboard-history.tests.\(UUID().uuidString)"))
    }

    func testPinnedEntriesStayOnTopAndSurviveClearUnpinned() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        history.recordText("keep me")
        history.recordText("temp one")
        history.togglePin(history.entries.first(where: { $0.text == "keep me" })!)

        XCTAssertEqual(history.entries.map(\.text), ["keep me", "temp one"])
        history.recordText("temp two")
        XCTAssertEqual(history.entries.map(\.text), ["keep me", "temp two", "temp one"])

        history.clearUnpinned()
        XCTAssertEqual(history.entries.map(\.text), ["keep me"])
        XCTAssertTrue(history.entries[0].pinned)

        history.clearAll()
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testTogglePinMovesEntriesBetweenPinnedAndUnpinnedGroups() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        history.recordText("one")
        history.recordText("two")
        history.recordText("three")

        history.togglePin(history.entries.first(where: { $0.text == "one" })!)
        XCTAssertEqual(history.entries.map(\.text), ["one", "three", "two"])
        XCTAssertTrue(history.entries[0].pinned)

        history.togglePin(history.entries[0])
        XCTAssertFalse(history.entries[0].pinned)
        XCTAssertEqual(history.entries.count, 3)
        XCTAssertEqual(history.entries.map(\.text), ["one", "three", "two"])
    }

    func testPinnedStateSurvivesPersistenceAndLegacyEntriesDecodeAsUnpinned() throws {
        let suiteName = "jarvis.clipboard-history.pins.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let first = ClipboardHistoryStore(defaults: defaults, autoStartPolling: false)
        first.setEnabled(true)
        first.recordText("pin me")
        first.togglePin(first.entries[0])

        let recreated = ClipboardHistoryStore(defaults: defaults, autoStartPolling: false)
        XCTAssertEqual(recreated.entries.map(\.text), ["pin me"])
        XCTAssertEqual(recreated.entries.map(\.pinned), [true])

        // Entries saved before pinning existed decode as unpinned.
        let pinnedEntry = ClipboardHistoryEntry(
            id: UUID(), kind: .text, createdAt: Date(), text: "saved", imageData: nil, preview: "saved", pinned: true
        )
        let data = try JSONEncoder().encode([pinnedEntry])
        var objects = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        objects[0].removeValue(forKey: "pinned")
        let legacyData = try JSONSerialization.data(withJSONObject: objects)
        let legacyDecoded = try JSONDecoder().decode([ClipboardHistoryEntry].self, from: legacyData)
        XCTAssertEqual(legacyDecoded.map(\.text), ["saved"])
        XCTAssertEqual(legacyDecoded.map(\.pinned), [false])
    }

    func testClearUnpinnedKeepsPinnedWhileClearAllRemovesEverything() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        history.recordText("pinned one")
        history.recordText("plain one")
        history.togglePin(history.entries.first(where: { $0.text == "pinned one" })!)

        history.clearUnpinned()
        XCTAssertEqual(history.entries.map(\.text), ["pinned one"])
        XCTAssertTrue(history.status.contains("Unpinned"))

        history.clearAll()
        XCTAssertTrue(history.entries.isEmpty)
        XCTAssertTrue(history.status.contains("deleted"))
    }

    func testSensitivePasteboardTypesAreNeverCaptured() {
        let board = makePasteboard()
        let history = ClipboardHistoryStore(defaults: UserDefaults.standard, pasteboard: board, autoStartPolling: false)
        history.setEnabled(true)

        board.clearContents()
        board.setString("password123", forType: .string)
        board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        history.captureIfNeeded()
        XCTAssertTrue(history.entries.isEmpty)
        XCTAssertTrue(history.status.contains("not saved"))

        board.clearContents()
        board.setString("public text", forType: .string)
        history.captureIfNeeded()
        XCTAssertEqual(history.entries.map(\.text), ["public text"])
    }

    func testIgnoreNextCopySkipsExactlyOneCapture() {
        let board = makePasteboard()
        let history = ClipboardHistoryStore(defaults: UserDefaults.standard, pasteboard: board, autoStartPolling: false)
        history.setEnabled(true)
        history.ignoreNextCopy()

        board.clearContents()
        board.setString("first", forType: .string)
        history.captureIfNeeded()
        XCTAssertTrue(history.entries.isEmpty)

        board.clearContents()
        board.setString("second", forType: .string)
        history.captureIfNeeded()
        XCTAssertEqual(history.entries.map(\.text), ["second"])
    }

    func testRecopyingAnEntryMovesItToTheTopWithoutDuplicating() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        history.recordText("repeat me")
        history.recordText("other")
        history.recordText("repeat me")

        XCTAssertEqual(history.entries.count, 2)
        XCTAssertEqual(history.entries.map(\.text), ["repeat me", "other"])
    }

    func testSearchMatchesFullTextBeyondThePreviewWindow() throws {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        let filler = String(repeating: "filler ", count: 60)
        history.recordText(filler + "needle-in-the-tail")

        let entry = try XCTUnwrap(history.entries.first)
        XCTAssertFalse(entry.preview.contains("needle"))
        XCTAssertEqual(history.matchingEntries(for: "needle").count, 1)
        XCTAssertEqual(history.matchingEntries(for: "filler").count, 1)
        XCTAssertTrue(history.matchingEntries(for: "missing").isEmpty)
    }

    func testCopyingAnEntryMovesItToTheTopOfItsGroup() {
        let board = makePasteboard()
        let history = ClipboardHistoryStore(defaults: UserDefaults.standard, pasteboard: board, autoStartPolling: false)
        history.setEnabled(true)
        history.recordText("older")
        history.recordText("newer")

        history.copy(history.entries.first(where: { $0.text == "older" })!)

        XCTAssertEqual(history.entries.map(\.text), ["older", "newer"])
        XCTAssertEqual(board.string(forType: .string), "older")
    }

    func testFullPinnedHistoryRejectsNewCapturesUntilSomethingIsUnpinned() {
        let history = ClipboardHistoryStore(autoStartPolling: false)
        history.setEnabled(true)
        for index in 0..<ClipboardHistoryStore.maximumEntries {
            history.recordText("pinned \(index)")
        }
        for entry in history.entries {
            history.togglePin(entry)
        }
        XCTAssertEqual(history.entries.filter(\.pinned).count, ClipboardHistoryStore.maximumEntries)

        history.recordText("overflow")
        XCTAssertEqual(history.entries.count, ClipboardHistoryStore.maximumEntries)
        XCTAssertFalse(history.entries.contains(where: { $0.text == "overflow" }))
        XCTAssertTrue(history.status.contains("Unpin"))
    }
}
