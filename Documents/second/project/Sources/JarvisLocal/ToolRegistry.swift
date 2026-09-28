import Foundation

/// Capabilities a Jarvis tool must declare before it can be enabled.
enum JarvisToolPermission: String, CaseIterable, Codable, Hashable {
    case localRead
    case localWrite
    case network
    case screenCapture
    case accessibility

    var label: String {
        switch self {
        case .localRead: return "Read local data"
        case .localWrite: return "Change local data"
        case .network: return "Use the network"
        case .screenCapture: return "Capture the screen"
        case .accessibility: return "Control apps"
        }
    }
}

struct JarvisToolDescriptor: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let detail: String
    let permissions: Set<JarvisToolPermission>
    let requiresConfirmation: Bool
    let isExternal: Bool

    init(
        id: String,
        name: String,
        detail: String,
        permissions: Set<JarvisToolPermission> = [],
        requiresConfirmation: Bool = false,
        isExternal: Bool = false
    ) {
        self.id = id
        self.name = name
        self.detail = detail
        self.permissions = permissions
        self.requiresConfirmation = requiresConfirmation
        self.isExternal = isExternal
    }
}

enum JarvisToolAvailability: Equatable {
    case disabled
    case needsPermission(Set<JarvisToolPermission>)
    case available

    var label: String {
        switch self {
        case .disabled: return "Disabled"
        case .needsPermission: return "Permission needed"
        case .available: return "Available"
        }
    }
}

struct JarvisToolPreview: Equatable {
    let toolID: String
    let title: String
    let detail: String
    let permissions: Set<JarvisToolPermission>
    let requiresConfirmation: Bool
}

/// Registry foundation for Composio-like skills/connectors.
/// It deliberately does not execute tools, contact providers, or grant permissions.
final class JarvisToolRegistry {
    static let persistenceKey = "jarvis.local.tool-registry.enabled.v1"

    let tools: [JarvisToolDescriptor]
    private(set) var enabledToolIDs: Set<String>

    init(
        tools: [JarvisToolDescriptor] = JarvisToolRegistry.defaultTools,
        defaults: UserDefaults = .standard
    ) {
        self.tools = tools
        let saved = defaults.stringArray(forKey: Self.persistenceKey) ?? []
        enabledToolIDs = Set(saved).intersection(Set(tools.map(\.id)))
    }

    static let defaultTools: [JarvisToolDescriptor] = [
        JarvisToolDescriptor(
            id: "local.notes",
            name: "Local notes",
            detail: "Create, list, edit, and delete notes stored on this Mac.",
            permissions: [.localRead, .localWrite],
            requiresConfirmation: true
        ),
        JarvisToolDescriptor(
            id: "local.tasks",
            name: "Local tasks",
            detail: "Read and update the private local task list.",
            permissions: [.localRead, .localWrite],
            requiresConfirmation: true
        ),
        JarvisToolDescriptor(
            id: "local.file-search",
            name: "Safe file search",
            detail: "Search approved local folders without changing files.",
            permissions: [.localRead]
        ),
        JarvisToolDescriptor(
            id: "local.cleanup-preview",
            name: "Cleanup preview",
            detail: "Find reviewable clutter and preview a safe cleanup action.",
            permissions: [.localRead, .localWrite],
            requiresConfirmation: true
        ),
        JarvisToolDescriptor(
            id: "external.connector",
            name: "External app connector",
            detail: "Reserved for explicitly authorized app integrations; no provider is connected yet.",
            permissions: [.network],
            requiresConfirmation: true,
            isExternal: true
        ),
        JarvisToolDescriptor(
            id: "agent.browser",
            name: "Agent browser planner",
            detail: "Turns a described browser task into reviewable steps. Opening or typing still requires an explicit approval; nothing is automated silently.",
            permissions: [.network],
            requiresConfirmation: true,
            isExternal: true
        )
    ]

    func descriptor(for id: String) -> JarvisToolDescriptor? {
        tools.first { $0.id == id }
    }

    func availability(of id: String, grantedPermissions: Set<JarvisToolPermission> = []) -> JarvisToolAvailability {
        guard enabledToolIDs.contains(id), let tool = descriptor(for: id) else { return .disabled }
        let missing = tool.permissions.subtracting(grantedPermissions)
        return missing.isEmpty ? .available : .needsPermission(missing)
    }

    @discardableResult
    func setEnabled(_ enabled: Bool, for id: String, defaults: UserDefaults = .standard) -> Bool {
        guard descriptor(for: id) != nil else { return false }
        if enabled {
            enabledToolIDs.insert(id)
        } else {
            enabledToolIDs.remove(id)
        }
        defaults.set(Array(enabledToolIDs).sorted(), forKey: Self.persistenceKey)
        return true
    }

    /// Produces a reviewable action description. It never invokes the tool.
    func preview(_ id: String, request: String) -> JarvisToolPreview? {
        guard let tool = descriptor(for: id), enabledToolIDs.contains(id) else { return nil }
        let trimmedRequest = String(request.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        return JarvisToolPreview(
            toolID: tool.id,
            title: "Preview: \(tool.name)",
            detail: trimmedRequest.isEmpty ? tool.detail : trimmedRequest,
            permissions: tool.permissions,
            requiresConfirmation: tool.requiresConfirmation
        )
    }
}
