import Foundation
import AppKit

struct OllamaInstalledModel: Identifiable, Hashable {
    let name: String
    let size: String
    var id: String { name }
}

struct OllamaToolInfo: Identifiable {
    let name: String
    let command: String
    let detail: String
    var id: String { name }
}

enum OllamaTools {
    /// Presets are selectable names only. Jarvis never downloads or installs them automatically.
    static let presetModels = ["llama3.2", "phi3.5", "qwen3:8b", "qwen3:14b"]

    private struct TagsResponse: Decodable {
        struct Model: Decodable {
            let name: String
            let size: Int64?
        }
        let models: [Model]
    }

    private struct RunningResponse: Decodable {
        struct Model: Decodable {
            let name: String
        }
        let models: [Model]
    }

    static let agents = [
        OllamaToolInfo(name: "Claude Code", command: "claude", detail: "Anthropic coding tool; install separately."),
        OllamaToolInfo(name: "OpenCode", command: "opencode", detail: "Open-source coding agent; install separately."),
        OllamaToolInfo(name: "Hermes Agent", command: "hermes", detail: "Third-party local agent; install separately."),
        OllamaToolInfo(name: "OpenClaw", command: "openclaw", detail: "Third-party personal AI tool; install separately.")
    ]

    static func isInstalled(_ command: String) -> Bool {
#if APP_STORE_BUILD
        return false
#else
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = [command]
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
#endif
    }

    static func installedModels() async -> [OllamaInstalledModel] {
#if APP_STORE_BUILD
        return []
#else
        guard let url = URL(string: "http://127.0.0.1:11434/api/tags") else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 2
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            let result = try JSONDecoder().decode(TagsResponse.self, from: data)
            return result.models.map { model in
                let size = model.size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "Size unavailable"
                return OllamaInstalledModel(name: model.name, size: size)
            }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch {
            return []
        }
#endif
    }

    static func runningModels() async -> [String] {
#if APP_STORE_BUILD
        return []
#else
        guard let url = URL(string: "http://127.0.0.1:11434/api/ps") else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 2
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            return try JSONDecoder().decode(RunningResponse.self, from: data).models.map(\.name)
        } catch {
            return []
        }
#endif
    }

    /// Runs only after the user explicitly presses the install button.
    /// It uses the standard Ollama executable and returns human-readable progress.
    static func pullModel(_ model: String, progress: @escaping @Sendable (String) -> Void) async -> Result<Void, Error> {
#if APP_STORE_BUILD
        return .failure(OllamaError.unavailableInAppStore)
#else
        guard model.range(of: #"^[A-Za-z0-9._:/-]+$"#, options: .regularExpression) != nil,
              model.count <= 120 else {
            return .failure(OllamaError.invalidModelName)
        }
        guard let executable = ["/opt/homebrew/bin/ollama", "/usr/local/bin/ollama", "/usr/bin/ollama"].first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            return .failure(OllamaError.notInstalled)
        }

        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["pull", model]
        process.standardOutput = output
        process.standardError = output
        do {
            try process.run()
            let handle = output.fileHandleForReading
            while process.isRunning {
                let data = handle.availableData
                if !data.isEmpty, let text = String(data: data, encoding: .utf8) {
                    progress(text.trimmingCharacters(in: .whitespacesAndNewlines))
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            let remaining = handle.readDataToEndOfFile()
            if !remaining.isEmpty, let text = String(data: remaining, encoding: .utf8) {
                progress(text.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            guard process.terminationStatus == 0 else { return .failure(OllamaError.pullFailed(process.terminationStatus)) }
            return .success(())
        } catch {
            return .failure(error)
        }
#endif
    }

    static func openOllamaDownloadPage() {
#if APP_STORE_BUILD
        return
#else
        guard let url = URL(string: "https://ollama.com/download/mac") else { return }
        NSWorkspace.shared.open(url)
#endif
    }

    static func openOllamaApp() {
#if APP_STORE_BUILD
        return
#else
        let appURL = NSWorkspace.shared.urlForApplication(toOpen: URL(fileURLWithPath: "/Applications/Ollama.app"))
        if let appURL { NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration()) }
        else { openOllamaDownloadPage() }
#endif
    }
}

enum OllamaError: LocalizedError {
    case invalidModelName
    case notInstalled
    case pullFailed(Int32)
    case unavailableInAppStore

    var errorDescription: String? {
        switch self {
        case .invalidModelName: return "That model name contains unsupported characters."
        case .notInstalled: return "The Ollama command-line tool was not found. Install Ollama first."
        case .pullFailed(let code): return "Ollama could not download the model (exit code \(code))."
        case .unavailableInAppStore: return "Local Ollama process control is unavailable in the App Store build."
        }
    }
}
