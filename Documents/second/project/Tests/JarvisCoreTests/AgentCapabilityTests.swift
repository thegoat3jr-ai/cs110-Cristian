import XCTest
@testable import JarvisLocal

@MainActor
final class AgentCapabilityTests: XCTestCase {
    private let workflowsKey = "jarvis.local.agent-workflows.v1"
    private let skillsKey = "jarvis.local.skills.v1"
    private let migrationKey = "jarvis.local.agent-skills.migrated.v1"
    private var originalWorkflows: Any?
    private var originalSkills: Any?
    private var originalMigration: Any?

    override func setUp() {
        super.setUp()
        let defaults = UserDefaults.standard
        originalWorkflows = defaults.object(forKey: workflowsKey)
        originalSkills = defaults.object(forKey: skillsKey)
        originalMigration = defaults.object(forKey: migrationKey)
        defaults.removeObject(forKey: workflowsKey)
        defaults.removeObject(forKey: skillsKey)
        defaults.removeObject(forKey: migrationKey)
        defaults.removeObject(forKey: "jarvis.local.messages.v1")
        defaults.removeObject(forKey: "jarvis.local.action-log.v1")
    }

    override func tearDown() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: workflowsKey)
        if let originalWorkflows { defaults.set(originalWorkflows, forKey: workflowsKey) }
        defaults.removeObject(forKey: skillsKey)
        if let originalSkills { defaults.set(originalSkills, forKey: skillsKey) }
        defaults.removeObject(forKey: migrationKey)
        if let originalMigration { defaults.set(originalMigration, forKey: migrationKey) }
        defaults.removeObject(forKey: "jarvis.local.messages.v1")
        defaults.removeObject(forKey: "jarvis.local.action-log.v1")
        super.tearDown()
    }

    // MARK: - Agent memory workflows (item 2)

    func testWorkflowSavePersistAndReloadSurvivesRecreation() {
        let store = AgentMemoryStore()
        let saved = store.saveWorkflow(name: "Morning", steps: ["computer status", "show tasks"])
        XCTAssertNotNil(saved)
        XCTAssertEqual(saved?.steps.map(\.command), ["computer status", "show tasks"])

        let reloaded = AgentMemoryStore()
        XCTAssertEqual(reloaded.workflows.first?.name, "Morning")
        XCTAssertEqual(reloaded.workflows.first?.steps.count, 2)
    }

    func testWorkflowSaveRejectsInvalidInput() {
        let store = AgentMemoryStore()
        XCTAssertNil(store.saveWorkflow(name: "   ", steps: ["show tasks"]))
        XCTAssertNil(store.saveWorkflow(name: "Broken", steps: ["   "]))
        XCTAssertNil(store.saveWorkflow(name: "Too many", steps: Array(repeating: "show tasks", count: AgentWorkflow.maximumSteps + 1)))
        XCTAssertTrue(store.workflows.isEmpty)
    }

    func testWorkflowWithUnsafeStepCommandIsDiscardedOnLoad() throws {
        let oversized = AgentWorkflow(name: "Bad", steps: [String(repeating: "x", count: 501)])
        let data = try JSONEncoder().encode([oversized])
        UserDefaults.standard.set(data, forKey: workflowsKey)

        let store = AgentMemoryStore()
        XCTAssertTrue(store.workflows.isEmpty, "Workflows with invalid persisted steps must be discarded")
    }

    func testRunWorkflowReplaysStepsThroughHandleAndMarksRunCount() {
        let store = AssistantStore(model: AgentMockModel())
        store.handle("save workflow Check steps: show tasks, my notes")
        XCTAssertEqual(store.agentMemory.workflows.count, 1)

        let messagesBefore = store.messages.count
        store.handle("run workflow check steps")
        XCTAssertEqual(store.agentMemory.workflows.first?.runCount, 1)
        XCTAssertNotNil(store.agentMemory.workflows.first?.lastRunAt)
        XCTAssertGreaterThan(store.messages.count, messagesBefore, "Each workflow step should produce conversation output via handle()")
        XCTAssertTrue(store.messages.contains { $0.text.contains("Running saved workflow") })
    }

    func testSaveWorkflowCommandIsNotSwallowedByMemoryRoute() {
        let store = AssistantStore(model: AgentMockModel())
        store.handle("save workflow Groceries: show tasks")
        XCTAssertEqual(store.agentMemory.workflows.count, 1)
        XCTAssertEqual(store.agentMemory.workflows.first?.name, "Groceries")
        XCTAssertTrue(store.savedMemories.isEmpty, "The workflow text must not be stored as a personal memory")
    }

    func testWorkflowDeleteRemovesPersistedEntry() {
        let store = AgentMemoryStore()
        guard let saved = store.saveWorkflow(name: "Temp", steps: ["show tasks"]) else {
            return XCTFail("Expected the workflow to save")
        }
        XCTAssertTrue(store.deleteWorkflow(id: saved.id))
        XCTAssertFalse(store.deleteWorkflow(id: saved.id))
        XCTAssertTrue(AgentMemoryStore().workflows.isEmpty)
    }

    // MARK: - Browser planner (item 1)

    func testBrowserPlannerProducesReviewableReadOnlyPlan() {
        let planned = AgentBrowserPlanner.plan(from: "github.com, read the page")
        XCTAssertNotNil(planned)
        XCTAssertEqual(planned?.steps.first, .openURL(URL(string: "https://github.com")!))
        XCTAssertEqual(planned?.steps.last, .readPage)
        XCTAssertTrue(planned!.steps.allSatisfy(\.isReadOnly))
        XCTAssertFalse(planned!.removedUnsafeStep)
    }

    func testBrowserPlannerNeverEmitsUnsafeTyping() {
        let planned = AgentBrowserPlanner.plan(from: "example.com, type my password here, read the page")
        XCTAssertNotNil(planned)
        let containsPassword = planned!.steps.contains { step in
            if case .typeText(let text) = step { return text.lowercased().contains("password") }
            return false
        }
        XCTAssertFalse(containsPassword)
        XCTAssertTrue(planned!.removedUnsafeStep, "The unsafe step must be reported as dropped")
    }

    func testBrowserPlannerCapsStepCountAndRejectsGarbage() {
        let planned = AgentBrowserPlanner.plan(from: "github.com, read, read, read, read, read, read, read")
        XCTAssertNotNil(planned)
        XCTAssertLessThanOrEqual(planned!.steps.count, AgentBrowserPlanner.maximumSteps)

        XCTAssertNil(AgentBrowserPlanner.plan(from: "   "))
        XCTAssertNil(AgentBrowserPlanner.plan(from: String(repeating: "x", count: 300)))
        let unknown = AgentBrowserPlanner.plan(from: "do a backflip")
        XCTAssertNil(unknown, "Plans made only of unknown verbs must be rejected")
    }

    func testBrowseCommandRequiresSkillAndCreatesApprovalFlow() {
        let store = AssistantStore(model: AgentMockModel())
        store.enabledSkills.remove(.browser)
        store.handle("browse github.com, read the page")
        XCTAssertNil(store.pendingAction)
        XCTAssertTrue(store.messages.last?.text.contains("disabled") == true)

        store.setSkillEnabled(true, for: .browser)
        store.handle("browse github.com")
        XCTAssertNotNil(store.pendingAction, "The open step should become an approval-gated pending action")
        if case .openURL(let url)? = store.pendingAction?.action {
            XCTAssertEqual(url.absoluteString, "https://github.com")
        } else {
            XCTFail("Expected an openURL pending action")
        }
    }

    // MARK: - Skill defaults on upgraded installs

    func testRoutesRequireTheLibrarySkillWhenPersistedPreferenceOmitsIt() {
        // Simulates an install upgraded from a build that had no agent skills:
        // the stored preference exists but does not mention the new cases.
        UserDefaults.standard.set(["Voice input and replies", "Public research"], forKey: skillsKey)
        let store = AssistantStore(model: AgentMockModel())
        XCTAssertTrue(store.isSkillEnabled(.agentMemory), "New agent skills must default to enabled on upgraded installs")
        XCTAssertTrue(store.isSkillEnabled(.browser))
    }

    func testRemovedSkillLibraryRoutesAreGone() {
        // The skill-library collections were removed; their commands must no
        // longer be recognized as agent routes.
        let store = AssistantStore(model: AgentMockModel())
        store.handle("agent skills")
        XCTAssertFalse(store.messages.contains { $0.text.contains("Scientific agent skills") })
        XCTAssertFalse(store.messages.contains { $0.text.contains("Agent skill library") })
    }
}

/// Local mock so this file stays self-contained.
private final class AgentMockModel: JarvisModelClient {
    func selectModel(_ name: String) {}

    func status() async -> String { "Mock model ready" }

    func answer(question: String, screenContext: String, memory: String, activeApp: String) async -> String {
        "Diagram draft\n1. Step one\n2. Step two"
    }

    func editText(_ text: String, instruction: String) async -> String { text }
    func humanize(_ text: String) async -> String { text }
    func makeSlides(topic: String) async -> String { topic }
    func summarize(document: String, name: String) async -> String { document }
}
