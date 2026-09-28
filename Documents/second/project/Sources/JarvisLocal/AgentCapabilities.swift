#if DMG_BUILD || SWIFT_PACKAGE
import Foundation

// MARK: - Agent Memory workflows (item 2)

/// A deterministic, model-free step plan for a recurring local workflow.
/// Workflows are stored in UserDefaults and replayed through the same
/// approval-gated command pipeline as manual commands.
struct AgentWorkflowStep: Codable, Equatable {
    static let maximumCommandLength = 500

    var command: String

    var trimmedCommand: String {
        command.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isValid: Bool {
        let value = trimmedCommand
        return !value.isEmpty && value.count <= Self.maximumCommandLength
    }
}

struct AgentWorkflow: Codable, Identifiable, Equatable {
    static let maximumTitleLength = 120
    static let maximumSteps = 20

    let id: UUID
    var name: String
    var steps: [AgentWorkflowStep]
    var runCount: Int
    var lastRunAt: Date?
    var createdAt: Date

    init(name: String, steps: [String], runCount: Int = 0, lastRunAt: Date? = nil, createdAt: Date = Date()) {
        id = UUID()
        self.name = name
        self.steps = steps.map { AgentWorkflowStep(command: $0) }
        self.runCount = runCount
        self.lastRunAt = lastRunAt
        self.createdAt = createdAt
    }

    var summary: String {
        let runPart = runCount == 1 ? "run once" : "run \(runCount) times"
        return "\(name) • \(steps.count) step(s) • \(runPart)"
    }
}

/// Persistent memory that survives across tasks: explicit facts/lessons
/// (existing LocalMemory/LocalKnowledge) plus replayable multi-step workflows.
/// Nothing here calls the model; every replayed step re-enters `handle()`.
final class AgentMemoryStore {
    static let workflowsKey = "jarvis.local.agent-workflows.v1"
    static let maximumWorkflows = 50

    private(set) var workflows: [AgentWorkflow]

    init(defaults: UserDefaults = .standard) {
        if let data = defaults.data(forKey: Self.workflowsKey),
           let saved = try? JSONDecoder().decode([AgentWorkflow].self, from: data) {
            workflows = saved.filter { workflow in
                !workflow.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && workflow.name.count <= AgentWorkflow.maximumTitleLength
                    && workflow.steps.count <= AgentWorkflow.maximumSteps
                    && workflow.steps.allSatisfy(\.isValid)
            }
        } else {
            workflows = []
        }
    }

    @discardableResult
    func saveWorkflow(name: String, steps: [String]) -> AgentWorkflow? {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty, cleanedName.count <= AgentWorkflow.maximumTitleLength else { return nil }
        let cleanedSteps = steps.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !cleanedSteps.isEmpty, cleanedSteps.count <= AgentWorkflow.maximumSteps else { return nil }
        guard cleanedSteps.allSatisfy({ $0.count <= AgentWorkflowStep.maximumCommandLength }) else { return nil }
        if let existing = workflows.first(where: { $0.name.caseInsensitiveCompare(cleanedName) == .orderedSame }) {
            var updated = existing
            updated.steps = cleanedSteps.map { AgentWorkflowStep(command: $0) }
            replace(updated)
            return updated
        }
        let workflow = AgentWorkflow(name: cleanedName, steps: cleanedSteps)
        workflows.insert(workflow, at: 0)
        if workflows.count > Self.maximumWorkflows { workflows.removeLast(workflows.count - Self.maximumWorkflows) }
        persist()
        return workflow
    }

    func workflow(named name: String) -> AgentWorkflow? {
        workflows.first { $0.name.caseInsensitiveCompare(name.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame }
    }

    func markRun(_ workflow: AgentWorkflow) {
        guard let index = workflows.firstIndex(where: { $0.id == workflow.id }) else { return }
        workflows[index].runCount += 1
        workflows[index].lastRunAt = Date()
        persist()
    }

    @discardableResult
    func deleteWorkflow(id: UUID) -> Bool {
        let before = workflows.count
        workflows.removeAll { $0.id == id }
        if workflows.count != before {
            persist()
            return true
        }
        return false
    }

    func summary() -> String {
        guard !workflows.isEmpty else {
            return "No saved agent workflows yet. Say “save workflow laundry: check the washer, start the dryer” to store one."
        }
        return "Saved agent workflows (\(workflows.count)):" + workflows.enumerated().map { offset, workflow in
            "\(offset + 1). \(workflow.summary)"
        }.joined(separator: "\n")
    }

    private func replace(_ workflow: AgentWorkflow) {
        if let index = workflows.firstIndex(where: { $0.id == workflow.id }) {
            workflows[index] = workflow
        } else {
            workflows.insert(workflow, at: 0)
            if workflows.count > Self.maximumWorkflows { workflows.removeLast(workflows.count - Self.maximumWorkflows) }
        }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(workflows) {
            UserDefaults.standard.set(data, forKey: Self.workflowsKey)
        }
    }
}

// MARK: - Browser step planner (item 1)

/// One reviewable step in a browser workflow.
enum AgentBrowserStep: Equatable {
    case openURL(URL)
    case search(String)
    case readPage
    case typeText(String)
    case pressKey(String)

    var title: String {
        switch self {
        case .openURL(let url): return "Open \(url.absoluteString)"
        case .search(let query): return "Search the web for “\(query)”"
        case .readPage: return "Read the visible page text"
        case .typeText(let text): return "Type “\(text)” on the page"
        case .pressKey(let key): return "Press \(key)"
        }
    }

    var isReadOnly: Bool {
        switch self {
        case .openURL, .search, .readPage: return true
        case .typeText, .pressKey: return false
        }
    }
}

/// Turns phrases like "browse to github.com, read the page" into an ordered
/// list of reviewable steps. It never launches a browser or drives one:
/// opening/typing still go through the existing approval pipeline
/// (.openURL / .typeText / .pressKey pending actions).
enum AgentBrowserPlanner {
    static let maximumSteps = 6
    static let maximumQueryLength = 240

    static func plan(from instruction: String) -> (steps: [AgentBrowserStep], removedUnsafeStep: Bool)? {
        let cleaned = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count <= maximumQueryLength else { return nil }
        let segments = cleaned
            .components(separatedBy: CharacterSet(charactersIn: ",;\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !segments.isEmpty else { return nil }

        var steps: [AgentBrowserStep] = []
        var removedUnsafeStep = false
        for segment in segments.prefix(maximumSteps) {
            let lower = segment.lowercased()
            if let url = extractURL(from: segment) {
                steps.append(.openURL(url))
            } else if lower.hasPrefix("search") {
                let query = segment.dropFirst(6).trimmingCharacters(in: CharacterSet(charactersIn: " :"))
                if !query.isEmpty { steps.append(.search(query)) }
            } else if lower.hasPrefix("read") {
                steps.append(.readPage)
            } else if lower.hasPrefix("type ") {
                let value = String(segment.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                if !value.isEmpty {
                    if value.count <= 200, !value.lowercased().contains("password") {
                        steps.append(.typeText(value))
                    } else {
                        removedUnsafeStep = true
                    }
                }
            } else if lower.hasPrefix("press ") {
                let key = String(segment.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                if !key.isEmpty, key.count <= 40 { steps.append(.pressKey(key)) }
            } else if let url = URL(string: "https://\(segment)"), let host = url.host, host.contains(".") {
                steps.append(.openURL(url))
            } else {
                // Unknown verbs are never guessed into actions.
                removedUnsafeStep = true
            }
        }
        guard !steps.isEmpty else { return nil }
        return (steps, removedUnsafeStep)
    }

    static func instructions(for steps: [AgentBrowserStep]) -> String {
        steps.enumerated().map { offset, step in
            "\(offset + 1). \(step.title)"
        }.joined(separator: "\n")
    }

    private static func extractURL(from segment: String) -> URL? {
        let candidate = segment.contains("://") ? segment : "https://\(segment)"
        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = url.host,
              host.contains(".") else { return nil }
        return url
    }
}
#endif
