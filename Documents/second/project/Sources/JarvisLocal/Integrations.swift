import Foundation
import AppKit

struct JarvisIntegration: Identifiable {
    let id: String
    let name: String
    let icon: String
    let detail: String
    let setupURL: URL?
    let capabilities: String

    static let all: [JarvisIntegration] = [
        JarvisIntegration(id: "gmail", name: "Gmail", icon: "envelope", detail: "Draft and review email before sending.", setupURL: URL(string: "https://myaccount.google.com/permissions"), capabilities: "Draft, summarize, and prepare replies; sending remains confirmation-gated."),
        JarvisIntegration(id: "calendar", name: "Google Calendar", icon: "calendar", detail: "Prepare events and review schedule context.", setupURL: URL(string: "https://myaccount.google.com/permissions"), capabilities: "Draft events; nothing is created until you approve it."),
        JarvisIntegration(id: "slack", name: "Slack", icon: "number", detail: "Prepare messages and summarize approved channels.", setupURL: URL(string: "https://api.slack.com/apps"), capabilities: "Draft messages; sending remains confirmation-gated."),
        JarvisIntegration(id: "notion", name: "Notion", icon: "doc.text", detail: "Read or prepare updates for selected pages.", setupURL: URL(string: "https://www.notion.so/my-integrations"), capabilities: "Only explicitly connected pages; changes require approval."),
        JarvisIntegration(id: "linear", name: "Linear", icon: "checkmark.circle", detail: "Prepare project issues and status updates.", setupURL: URL(string: "https://linear.app/settings/api"), capabilities: "Draft issue changes; nothing is submitted automatically."),
        JarvisIntegration(id: "mcp", name: "MCP servers", icon: "puzzlepiece.extension", detail: "Add compatible tools with per-tool permission previews.", setupURL: nil, capabilities: "Connector framework only; every tool must be reviewed before use.")
    ]
}

enum IntegrationSupport {
    static func openSetup(for integration: JarvisIntegration) {
        guard let url = integration.setupURL else { return }
        NSWorkspace.shared.open(url)
    }
}
