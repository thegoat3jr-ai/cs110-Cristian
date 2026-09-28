import XCTest
@testable import JarvisLocal

private final class MockModelClient: JarvisModelClient {
    var answerCallCount = 0
    var statusCallCount = 0
    var answerText = "Hello."

    func selectModel(_ name: String) {}

    func status() async -> String {
        statusCallCount += 1
        return "Mock model ready"
    }

    func answer(question: String, screenContext: String, memory: String, activeApp: String) async -> String {
        answerCallCount += 1
        return answerText
    }

    func editText(_ text: String, instruction: String) async -> String { text }
    func humanize(_ text: String) async -> String { text }
    func makeSlides(topic: String) async -> String { topic }
    func summarize(document: String, name: String) async -> String { document }
}

@MainActor
final class JarvisPipelineTests: XCTestCase {
    private var memoryKey: String { "jarvis.local.memory.v1" }
    private var notesKey: String { "jarvis.local.notes.v1" }

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: memoryKey)
        UserDefaults.standard.removeObject(forKey: notesKey)
        UserDefaults.standard.removeObject(forKey: "jarvis.local.messages.v1")
        UserDefaults.standard.removeObject(forKey: "jarvis.local.recent.commands")
        UserDefaults.standard.removeObject(forKey: "jarvis.local.action-log.v1")
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: memoryKey)
        UserDefaults.standard.removeObject(forKey: notesKey)
        UserDefaults.standard.removeObject(forKey: "jarvis.local.messages.v1")
        UserDefaults.standard.removeObject(forKey: "jarvis.local.recent.commands")
        UserDefaults.standard.removeObject(forKey: "jarvis.local.action-log.v1")
        super.tearDown()
    }

    func testRememberSavesExactlyOneFactAndDoesNotCallModel() {
        let mock = MockModelClient()
        let store = AssistantStore(model: mock)

        store.handle("Remember I prefer short answers")

        XCTAssertEqual(store.savedMemories, ["I prefer short answers"])
        XCTAssertEqual(store.memoryCount, 1)
        XCTAssertEqual(store.messages.last?.text, "Saved: I prefer short answers")
        XCTAssertEqual(mock.answerCallCount, 0)
    }

    func testRecallReadsStoredFactsAndDoesNotCallModel() {
        UserDefaults.standard.set(["I prefer short answers"], forKey: memoryKey)
        let mock = MockModelClient()
        let store = AssistantStore(model: mock)

        store.handle("What do you know about me?")

        XCTAssertEqual(store.messages.last?.text, "Saved memories:\n- I prefer short answers")
        XCTAssertEqual(mock.answerCallCount, 0)
    }

    func testEmptyRecallNeverUsesUnrelatedModelContent() {
        let mock = MockModelClient()
        mock.answerText = "Unrelated model content."
        let store = AssistantStore(model: mock)

        store.handle("What do you remember?")

        XCTAssertEqual(store.messages.last?.text, "I don't have any saved memories")
        XCTAssertEqual(mock.answerCallCount, 0)
    }

    func testPersistenceThroughAssistantStoreRecreation() {
        let first = AssistantStore(model: MockModelClient())
        first.handle("Teach that I like concise answers")

        let recreated = AssistantStore(model: MockModelClient())
        XCTAssertEqual(recreated.savedMemories, ["I like concise answers"])
        XCTAssertEqual(recreated.memoryCount, 1)
    }

    func testNoteCommandCreatesExactContentWithoutCallingModel() {
        let mock = MockModelClient()
        let store = AssistantStore(model: mock)

        store.handle("Make a note that says buy milk")

        XCTAssertEqual(store.notes.count, 1)
        XCTAssertEqual(store.notes[0].content, "buy milk")
        XCTAssertEqual(store.messages.last?.text, "Saved note: buy milk")
        XCTAssertEqual(mock.answerCallCount, 0)
    }

    func testShowMyNotesReadsNotesDirectlyWithoutCallingModel() {
        let mock = MockModelClient()
        let store = AssistantStore(model: mock)
        store.handle("Make a note that says buy milk")
        store.handle("Make a note that says call dentist")

        store.handle("Show my notes")

        let reply = store.messages.last?.text ?? ""
        XCTAssertTrue(reply.contains("buy milk"))
        XCTAssertTrue(reply.contains("call dentist"))
        XCTAssertEqual(mock.answerCallCount, 0)
    }

    func testDeleteNoteCommandRemovesMatchingNoteWithoutCallingModel() {
        let mock = MockModelClient()
        let store = AssistantStore(model: mock)
        store.handle("Make a note that says buy milk")
        store.handle("Delete the note about buy milk")

        XCTAssertTrue(store.notes.isEmpty)
        XCTAssertEqual(store.messages.last?.text, "Deleted note: buy milk")
        XCTAssertEqual(mock.answerCallCount, 0)
    }

    func testNotesPersistAcrossAssistantStoreRecreation() {
        let first = AssistantStore(model: MockModelClient())
        first.handle("Make a note that says buy milk")
        first.handle("Make a note that says call dentist")

        let recreated = AssistantStore(model: MockModelClient())
        XCTAssertEqual(recreated.notes.map(\.content), ["call dentist", "buy milk"])
    }

    func testNormalModelRequestUsesMockAndPreservesOneSentenceResponse() async {
        let mock = MockModelClient()
        mock.answerText = "Hello."
        let store = AssistantStore(model: mock)
        store.setSkillEnabled(true, for: .ollama)

        store.handle("Say hello in one sentence")
        try? await Task.sleep(nanoseconds: 1_000_000_000)

        XCTAssertEqual(store.messages.last?.text, "Hello.")
        XCTAssertEqual(mock.answerCallCount, 1)
    }

    func testCleanupCreatesPreviewBeforeChangingAnything() throws {
        let mock = MockModelClient()
        let store = AssistantStore(model: mock)
        let url = temporaryHomeFile(name: "jarvis-cleanup-preview-\(UUID().uuidString).pkg")
        try Data("unchanged".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        store.cleanupCandidates = [CleanupCandidate(url: url, reason: "Installer archive", byteCount: 9)]
        store.cleanupSelectedPaths = [url.path]
        store.proposeCleanup()

        XCTAssertNotNil(store.pendingAction)
        XCTAssertEqual(try String(contentsOf: url), "unchanged")
        store.rejectPendingAction()
        XCTAssertEqual(try String(contentsOf: url), "unchanged")
        XCTAssertTrue(store.actionLog.contains { $0.summary.hasPrefix("Prepared for approval:") })
        XCTAssertTrue(store.actionLog.contains { $0.summary.hasPrefix("Cancelled:") })
    }

    func testApproveAppliesEditAndCancelLeavesFileUntouched() throws {
        let store = AssistantStore(model: MockModelClient())
        let url = temporaryHomeFile(name: "jarvis-edit-\(UUID().uuidString).txt")
        try Data("before".utf8).write(to: url)
        defer {
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent().appendingPathComponent(".jarvis-backups"))
        }

        let plan = try EditWorkspace.plan(for: url, proposedText: "after")
        store.pendingAction = PendingAction(action: .textEdit(plan), reason: "Test preview")
        store.rejectPendingAction()
        XCTAssertEqual(try String(contentsOf: url), "before")

        store.pendingAction = PendingAction(action: .textEdit(plan), reason: "Test preview")
        store.approvePendingAction()
        XCTAssertEqual(try String(contentsOf: url), "after")
        XCTAssertTrue(store.actionLog.contains { $0.summary.hasPrefix("Cancelled:") })
        XCTAssertTrue(store.actionLog.contains { $0.summary.hasPrefix("Approved:") })
    }

    private func temporaryHomeFile(name: String) -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".jarvis-test-\(name)")
    }
}
