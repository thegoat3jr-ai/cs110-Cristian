import Foundation

enum JarvisSkill: String, CaseIterable, Identifiable {
    case voice = "Voice input and replies"
    case screen = "Screen context"
    case computer = "Approved computer control"
    case research = "Public research"
    case editing = "File and media editing"
    case ollama = "Local Ollama model"
    #if DMG_BUILD || SWIFT_PACKAGE
    case agentMemory = "Agent memory"
    case browser = "Agent browser"
    #endif

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .voice: return "waveform"
        case .screen: return "eye"
        case .computer: return "cursorarrow.click"
        case .research: return "globe.americas"
        case .editing: return "pencil.and.outline"
        case .ollama: return "cpu"
        #if DMG_BUILD || SWIFT_PACKAGE
        case .agentMemory: return "memorychip"
        case .browser: return "safari"
        #endif
        }
    }

    var detail: String {
        switch self {
        case .voice: return "Microphone input and spoken replies."
        case .screen: return "Local screen capture and OCR when requested."
        case .computer: return "Mouse, keyboard, app, and URL actions after approval."
        case .research: return "Public source lookups only when you ask."
        case .editing: return "Previewed document and exported media edits."
        case .ollama: return "Broader local answers through 127.0.0.1."
        #if DMG_BUILD || SWIFT_PACKAGE
        case .agentMemory: return "Replayable workflows that carry context across tasks."
        case .browser: return "Plan reviewable browser steps; opening and typing still require approval."
        #endif
        }
    }
}

enum AgentActivityState: String, Codable {
    case running
    case completed
    case failed
    case cancelled

    var label: String {
        switch self {
        case .running: return "Running"
        case .completed: return "Completed"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        }
    }
}

struct AgentActivity: Identifiable, Codable {
    let id: UUID
    let title: String
    let startedAt: Date
    var finishedAt: Date?
    var state: AgentActivityState
    var detail: String

    init(title: String, detail: String = "") {
        id = UUID()
        self.title = title
        startedAt = Date()
        finishedAt = nil
        state = .running
        self.detail = detail
    }
}
