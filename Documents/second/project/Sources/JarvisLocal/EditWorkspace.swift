import Foundation

struct TextEditPlan {
    let sourceURL: URL
    let proposedText: String
    let backupURL: URL
    let summary: String
}

enum EditWorkspace {
    static let allowedExtensions: Set<String> = [
        "txt", "md", "markdown", "rtf", "csv", "json", "xml", "yaml", "yml",
        "swift", "js", "ts", "jsx", "tsx", "py", "java", "c", "h", "cpp", "hpp",
        "html", "css", "scss", "sh", "zsh", "toml", "ini", "env.example"
    ]
    static let maxTextFileSize = 1_000_000

    static func validateTextFile(_ url: URL) -> String? {
        let fileURL = url.standardizedFileURL
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        guard fileURL.path.hasPrefix(home + "/") else { return "For safety, Jarvis can only edit files inside your home folder." }
        guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isRegularFile == true, values.isSymbolicLink != true else {
            return "That is not a regular local file."
        }
        guard (values.fileSize ?? 0) <= maxTextFileSize else { return "That file is larger than the safe 1 MB editing limit." }
        let extensionName = fileURL.pathExtension.lowercased()
        guard allowedExtensions.contains(extensionName) else { return "That file type is not supported for text editing yet." }
        return nil
    }

    static func plan(for url: URL, proposedText: String) throws -> TextEditPlan {
        if let error = validateTextFile(url) { throw EditWorkspaceError.invalidFile(error) }
        guard let original = try? String(contentsOf: url, encoding: .utf8) else {
            throw EditWorkspaceError.unreadable
        }
        guard original != proposedText else { throw EditWorkspaceError.noChanges }
        let backupDirectory = url.deletingLastPathComponent().appendingPathComponent(".jarvis-backups", isDirectory: true)
        let timestamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backupURL = backupDirectory.appendingPathComponent("\(url.lastPathComponent).\(timestamp).bak")
        return TextEditPlan(sourceURL: url, proposedText: proposedText, backupURL: backupURL, summary: diffSummary(original: original, proposed: proposedText))
    }

    static func apply(_ plan: TextEditPlan) throws -> String {
        try FileManager.default.createDirectory(at: plan.backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: plan.sourceURL, to: plan.backupURL)
        let temporaryURL = plan.sourceURL.deletingLastPathComponent().appendingPathComponent(".\(plan.sourceURL.lastPathComponent).jarvis.tmp")
        try plan.proposedText.write(to: temporaryURL, atomically: true, encoding: .utf8)
        do {
            _ = try FileManager.default.replaceItemAt(plan.sourceURL, withItemAt: temporaryURL)
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw error
        }
        return "Applied the edit to \(plan.sourceURL.lastPathComponent). A backup was created at:\n\(plan.backupURL.path)"
    }

    static func diffSummary(original: String, proposed: String) -> String {
        let oldLines = original.split(whereSeparator: \.isNewline).count
        let newLines = proposed.split(whereSeparator: \.isNewline).count
        let oldWords = original.split(whereSeparator: { $0.isWhitespace }).count
        let newWords = proposed.split(whereSeparator: { $0.isWhitespace }).count
        return "Preview: \(oldLines) → \(newLines) lines; \(oldWords) → \(newWords) words. Jarvis will create a backup before saving."
    }
}

enum EditWorkspaceError: LocalizedError {
    case invalidFile(String), unreadable, noChanges

    var errorDescription: String? {
        switch self {
        case .invalidFile(let message): return message
        case .unreadable: return "I could not read that file as UTF-8 text."
        case .noChanges: return "The proposed edit does not change the file."
        }
    }
}
