#if DMG_BUILD || SWIFT_PACKAGE
import Foundation

struct JarvisBackupSettings: Codable, Equatable {
    let responseMode: String
    let selectedModel: String
    let accentName: String
    let backgroundStyleName: String
    let backgroundImagePath: String?
    let glassSurfacesEnabled: Bool
    let academicIntegrityMode: Bool
    let voiceProfile: String
    let selectedVoice: String
    let spokenRepliesEnabled: Bool
    let enabledSkills: [String]
    let integrationsEnabled: Bool
    let hiddenToolGroups: [String]
    let customToolIdeas: [String]
    let customSkills: [JarvisCustomSkill]
    let kokoroEnabled: Bool
    let kokoroVoice: String

    init(
        responseMode: String,
        selectedModel: String,
        accentName: String,
        backgroundStyleName: String,
        backgroundImagePath: String?,
        glassSurfacesEnabled: Bool,
        academicIntegrityMode: Bool,
        voiceProfile: String,
        selectedVoice: String,
        spokenRepliesEnabled: Bool,
        enabledSkills: [String],
        integrationsEnabled: Bool,
        hiddenToolGroups: [String],
        customToolIdeas: [String],
        customSkills: [JarvisCustomSkill],
        kokoroEnabled: Bool = false,
        kokoroVoice: String = KokoroTTSConfiguration.defaultVoice
    ) {
        self.responseMode = responseMode
        self.selectedModel = selectedModel
        self.accentName = accentName
        self.backgroundStyleName = backgroundStyleName
        self.backgroundImagePath = backgroundImagePath
        self.glassSurfacesEnabled = glassSurfacesEnabled
        self.academicIntegrityMode = academicIntegrityMode
        self.voiceProfile = voiceProfile
        self.selectedVoice = selectedVoice
        self.spokenRepliesEnabled = spokenRepliesEnabled
        self.enabledSkills = enabledSkills
        self.integrationsEnabled = integrationsEnabled
        self.hiddenToolGroups = hiddenToolGroups
        self.customToolIdeas = customToolIdeas
        self.customSkills = customSkills
        self.kokoroEnabled = kokoroEnabled
        self.kokoroVoice = kokoroVoice
    }

    private enum CodingKeys: String, CodingKey {
        case responseMode, selectedModel, accentName, backgroundStyleName, backgroundImagePath
        case glassSurfacesEnabled, academicIntegrityMode, voiceProfile, selectedVoice, spokenRepliesEnabled
        case enabledSkills, integrationsEnabled, hiddenToolGroups, customToolIdeas, customSkills
        case kokoroEnabled, kokoroVoice
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        responseMode = try values.decode(String.self, forKey: .responseMode)
        selectedModel = try values.decode(String.self, forKey: .selectedModel)
        accentName = try values.decode(String.self, forKey: .accentName)
        backgroundStyleName = try values.decode(String.self, forKey: .backgroundStyleName)
        backgroundImagePath = try values.decodeIfPresent(String.self, forKey: .backgroundImagePath)
        glassSurfacesEnabled = try values.decode(Bool.self, forKey: .glassSurfacesEnabled)
        academicIntegrityMode = try values.decode(Bool.self, forKey: .academicIntegrityMode)
        voiceProfile = try values.decode(String.self, forKey: .voiceProfile)
        selectedVoice = try values.decode(String.self, forKey: .selectedVoice)
        spokenRepliesEnabled = try values.decode(Bool.self, forKey: .spokenRepliesEnabled)
        enabledSkills = try values.decode([String].self, forKey: .enabledSkills)
        integrationsEnabled = try values.decode(Bool.self, forKey: .integrationsEnabled)
        hiddenToolGroups = try values.decode([String].self, forKey: .hiddenToolGroups)
        customToolIdeas = try values.decode([String].self, forKey: .customToolIdeas)
        customSkills = try values.decode([JarvisCustomSkill].self, forKey: .customSkills)
        kokoroEnabled = try values.decodeIfPresent(Bool.self, forKey: .kokoroEnabled) ?? false
        kokoroVoice = try values.decodeIfPresent(String.self, forKey: .kokoroVoice) ?? KokoroTTSConfiguration.defaultVoice
    }
}

struct JarvisBackupArchive: Codable {
    static let currentVersion = 1
    static let formatIdentifier = "com.jarvis.local.backup"
    static let maximumFileBytes = 100 * 1024 * 1024

    let format: String
    let version: Int
    let createdAt: Date
    let memories: [String]
    let lessons: [String]
    let tasks: [JarvisTask]
    let notes: [JarvisNote]
    let messages: [Message]
    let recentCommands: [String]
    let actionLog: [JarvisActionLog]
    let personal: PersonalData
    let student: StudentData
    let settings: JarvisBackupSettings
    let clipboardHistory: ClipboardHistoryArchive?

    init(
        memories: [String],
        lessons: [String],
        tasks: [JarvisTask],
        notes: [JarvisNote],
        messages: [Message],
        recentCommands: [String],
        actionLog: [JarvisActionLog],
        personal: PersonalData,
        student: StudentData,
        settings: JarvisBackupSettings,
        clipboardHistory: ClipboardHistoryArchive?
    ) {
        format = Self.formatIdentifier
        version = Self.currentVersion
        createdAt = Date()
        self.memories = Array(memories.prefix(500))
        self.lessons = Array(lessons.prefix(500))
        self.tasks = Array(tasks.prefix(100))
        self.notes = Array(notes.prefix(100))
        self.messages = Array(messages.suffix(100))
        self.recentCommands = Array(recentCommands.prefix(50))
        self.actionLog = Array(actionLog.prefix(100))
        self.personal = personal
        self.student = student
        self.settings = settings
        self.clipboardHistory = clipboardHistory
    }

    func validate() throws {
        guard format == Self.formatIdentifier else {
            throw JarvisBackupError.invalidFormat
        }
        guard version == Self.currentVersion else {
            throw JarvisBackupError.unsupportedVersion(version)
        }
        guard memories.count <= 500, lessons.count <= 500,
              tasks.count <= 100, notes.count <= 100,
              messages.count <= 100, recentCommands.count <= 50,
              actionLog.count <= 100 else {
            throw JarvisBackupError.invalidLimits
        }
        guard settings.customSkills.count <= 100,
              settings.customToolIdeas.count <= 20,
              settings.selectedModel.count <= 120,
              KokoroTTSConfiguration.isValidVoice(settings.kokoroVoice) else {
            throw JarvisBackupError.invalidLimits
        }
        let validResponseModes = ["Balanced", "Formal", "Casual", "Coach", "Teacher", "Coding", "Motivational", "Concise", "Detailed"]
        guard validResponseModes.contains(settings.responseMode),
              !settings.selectedModel.isEmpty,
              settings.selectedModel.count <= 120,
              settings.selectedModel.range(of: #"^[A-Za-z0-9._:/-]+$"#, options: .regularExpression) != nil,
              JarvisThemeCatalog.accentNames.contains(settings.accentName),
              JarvisThemeCatalog.backgroundNames.contains(settings.backgroundStyleName),
              settings.customSkills.allSatisfy({ skill in
                  let name = skill.name.trimmingCharacters(in: .whitespacesAndNewlines)
                  let trigger = skill.trigger.trimmingCharacters(in: .whitespacesAndNewlines)
                  return !name.isEmpty && name.count <= 120
                      && !trigger.isEmpty && trigger.count <= 240
                      && skill.detail.count <= 4_000
                      && !skill.actions.isEmpty && skill.actions.count <= 50
                      && skill.actions.allSatisfy { $0.count <= 2_000 }
              }) else {
            throw JarvisBackupError.unreadable
        }
        if let clipboardHistory {
            try clipboardHistory.validate()
        }
    }

    var preview: JarvisBackupPreview {
        JarvisBackupPreview(
            createdAt: createdAt,
            memoryCount: memories.count,
            lessonCount: lessons.count,
            taskCount: tasks.count,
            noteCount: notes.count,
            messageCount: messages.count,
            skillCount: settings.customSkills.count,
            includesClipboardHistory: clipboardHistory != nil,
            clipboardEntryCount: clipboardHistory?.entries.count ?? 0
        )
    }
}

struct JarvisBackupPreview: Equatable {
    let createdAt: Date
    let memoryCount: Int
    let lessonCount: Int
    let taskCount: Int
    let noteCount: Int
    let messageCount: Int
    let skillCount: Int
    let includesClipboardHistory: Bool
    let clipboardEntryCount: Int

    var summary: String {
        var parts = [
            "\(memoryCount) memories",
            "\(noteCount) notes",
            "\(taskCount) tasks",
            "\(messageCount) messages",
            "\(skillCount) custom skills"
        ]
        if includesClipboardHistory {
            parts.append("\(clipboardEntryCount) clipboard entries")
        } else {
            parts.append("clipboard history excluded")
        }
        return parts.joined(separator: " · ")
    }
}

enum JarvisBackupError: LocalizedError, Equatable {
    case invalidFormat
    case unsupportedVersion(Int)
    case invalidLimits
    case fileTooLarge
    case unreadable

    var errorDescription: String? {
        switch self {
        case .invalidFormat: return "This is not a Jarvis Local backup file."
        case .unsupportedVersion(let version): return "This backup version (\(version)) is not supported by this version of Jarvis."
        case .invalidLimits: return "The backup contains more data than Jarvis allows."
        case .fileTooLarge: return "The backup file is too large to open safely."
        case .unreadable: return "The backup could not be read."
        }
    }
}

extension JSONEncoder {
    static var jarvisBackup: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var jarvisBackup: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
#endif
