import XCTest
@testable import JarvisLocal

private final class BackupMockModel: JarvisModelClient {
    func selectModel(_ name: String) {}
    func status() async -> String { "Backup test model ready" }
    func answer(question: String, screenContext: String, memory: String, activeApp: String) async -> String { "Backup test answer." }
    func editText(_ text: String, instruction: String) async -> String { text }
    func humanize(_ text: String) async -> String { text }
    func makeSlides(topic: String) async -> String { topic }
    func summarize(document: String, name: String) async -> String { document }
}

@MainActor
final class BackupTests: XCTestCase {
    private let keys = [
        "jarvis.local.memory.v1",
        "jarvis.local.knowledge.v1",
        "jarvis.local.tasks.v1",
        "jarvis.local.notes.v1",
        "jarvis.local.messages.v1",
        "jarvis.local.recent.commands",
        "jarvis.local.action-log.v1",
        "jarvis.local.personal.v1",
        "jarvis.local.student.v1",
        "jarvis.local.custom-skills.v1",
        "jarvis.local.custom-tool-ideas.v1",
        "jarvis.local.hidden-tool-groups.v1",
        "jarvis.local.integrations.enabled.v1",
        "jarvis.local.response-mode",
        "jarvis.local.model",
        "jarvis.local.theme.accent",
        "jarvis.local.theme.background",
        "jarvis.local.theme.image-path",
        "jarvis.local.theme.glass",
        "jarvis.local.academic-integrity",
        "jarvis.local.voice-profile",
        "jarvis.local.voice",
        "jarvis.local.spoken-replies",
        SpokenResponsePreferenceKey.kokoroEnabled,
        SpokenResponsePreferenceKey.legacyKokoroAddress,
        SpokenResponsePreferenceKey.kokoroVoice,
        "jarvis.local.skills.v1",
        "jarvis.local.agent-skills.migrated.v1",
        "jarvis.local.clipboard-history.entries.v1",
        "jarvis.local.clipboard-history.enabled.v1",
        "jarvis.local.clipboard-history.paused.v1"
    ]

    private var originalDefaults: [String: Any] = [:]

    override func setUp() {
        super.setUp()
        let defaults = UserDefaults.standard
        originalDefaults = Dictionary(uniqueKeysWithValues: keys.compactMap { key in
            defaults.object(forKey: key).map { (key, $0) }
        })
        keys.forEach { defaults.removeObject(forKey: $0) }
    }

    override func tearDown() {
        let defaults = UserDefaults.standard
        keys.forEach { defaults.removeObject(forKey: $0) }
        originalDefaults.forEach { defaults.set($1, forKey: $0) }
        originalDefaults.removeAll()
        super.tearDown()
    }

    func testExportRoundTripIncludesRequiredDataAndOptionalClipboardHistory() throws {
        let store = AssistantStore(model: BackupMockModel())
        store.handle("Remember I prefer local backups")
        store.addNote("Keep the backup on my Mac")
        store.saveCustomSkill(JarvisCustomSkill(
            name: "Backup check",
            trigger: "run backup check",
            detail: "A local test skill",
            actions: ["show my notes"]
        ))
        store.setAccent("Purple")

        let clipboard = ClipboardHistoryStore(autoStartPolling: false)
        clipboard.setEnabled(true)
        clipboard.recordText("private local clipboard item")

        let withoutClipboard = store.makeBackup(includeClipboardHistory: false)
        XCTAssertNil(withoutClipboard.clipboardHistory)

        let archive = store.makeBackup(includeClipboardHistory: true)
        XCTAssertEqual(archive.memories, ["I prefer local backups"])
        XCTAssertEqual(archive.notes.first?.content, "Keep the backup on my Mac")
        XCTAssertEqual(archive.settings.customSkills.count, 1)
        XCTAssertEqual(archive.settings.accentName, "Purple")
        XCTAssertFalse(archive.settings.kokoroEnabled)
        XCTAssertEqual(archive.settings.kokoroVoice, KokoroTTSConfiguration.defaultVoice)
        let encodedSettings = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(archive.settings)) as? [String: Any])
        XCTAssertNil(encodedSettings["kokoroServerAddress"], "Backups must not retain the obsolete server configuration")
        XCTAssertEqual(archive.clipboardHistory?.entries.first?.text, "private local clipboard item")

        let data = try JSONEncoder.jarvisBackup.encode(archive)
        let decoded = try JSONDecoder.jarvisBackup.decode(JarvisBackupArchive.self, from: data)
        try decoded.validate()
        XCTAssertEqual(decoded.preview.memoryCount, 1)
        XCTAssertTrue(decoded.preview.includesClipboardHistory)
    }

    func testKokoroPreferencesRoundTripThroughBackupSettings() throws {
        let settings = JarvisBackupSettings(
            responseMode: "Balanced",
            selectedModel: "llama3.2",
            accentName: "Cyan",
            backgroundStyleName: "Aurora",
            backgroundImagePath: nil,
            glassSurfacesEnabled: true,
            academicIntegrityMode: true,
            voiceProfile: "Natural Calm",
            selectedVoice: "",
            spokenRepliesEnabled: true,
            enabledSkills: JarvisSkill.allCases.map(\.rawValue),
            integrationsEnabled: false,
            hiddenToolGroups: [],
            customToolIdeas: [],
            customSkills: [],
            kokoroEnabled: true,
            kokoroVoice: "bf_emma"
        )
        let data = try JSONEncoder.jarvisBackup.encode(settings)
        let decoded = try JSONDecoder.jarvisBackup.decode(JarvisBackupSettings.self, from: data)
        XCTAssertTrue(decoded.kokoroEnabled)
        XCTAssertEqual(decoded.kokoroVoice, "bf_emma")

        var legacyObject = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        legacyObject["kokoroServerAddress"] = "http://127.0.0.1:8091"
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let legacyDecoded = try JSONDecoder().decode(JarvisBackupSettings.self, from: legacyData)
        XCTAssertTrue(legacyDecoded.kokoroEnabled)
        XCTAssertEqual(legacyDecoded.kokoroVoice, "bf_emma")
        XCTAssertNil(try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(legacyDecoded)) as? [String: Any])["kokoroServerAddress"])
    }

    func testVersionOneBackupSettingsWithoutKokoroFieldsUseSafeDefaults() throws {
        let settings = JarvisBackupSettings(
            responseMode: "Balanced",
            selectedModel: "llama3.2",
            accentName: "Cyan",
            backgroundStyleName: "Aurora",
            backgroundImagePath: nil,
            glassSurfacesEnabled: true,
            academicIntegrityMode: true,
            voiceProfile: "Natural Calm",
            selectedVoice: "",
            spokenRepliesEnabled: false,
            enabledSkills: JarvisSkill.allCases.map(\.rawValue),
            integrationsEnabled: false,
            hiddenToolGroups: [],
            customToolIdeas: [],
            customSkills: []
        )
        let currentData = try JSONEncoder().encode(settings)
        var oldSettings = try XCTUnwrap(JSONSerialization.jsonObject(with: currentData) as? [String: Any])
        oldSettings.removeValue(forKey: "kokoroEnabled")
        oldSettings.removeValue(forKey: "kokoroServerAddress")
        oldSettings.removeValue(forKey: "kokoroVoice")
        let oldData = try JSONSerialization.data(withJSONObject: oldSettings)

        let decoded = try JSONDecoder().decode(JarvisBackupSettings.self, from: oldData)
        XCTAssertFalse(decoded.kokoroEnabled)
        XCTAssertEqual(decoded.kokoroVoice, KokoroTTSConfiguration.defaultVoice)
    }

    func testInvalidBackupIsRejectedWithoutChangingCurrentData() throws {
        let store = AssistantStore(model: BackupMockModel())
        store.handle("Remember keep my current data")
        store.addNote("Current note")
        let beforeMemories = store.savedMemories
        let beforeNotes = store.notes.map(\.content)

        XCTAssertThrowsError(try store.previewBackupData(Data("not a Jarvis backup".utf8)))
        XCTAssertEqual(store.savedMemories, beforeMemories)
        XCTAssertEqual(store.notes.map(\.content), beforeNotes)
        XCTAssertNil(store.backupPreview)
    }

    func testInvalidClipboardBackupIsRejectedWithoutChangingCurrentData() throws {
        let store = AssistantStore(model: BackupMockModel())
        store.handle("Remember keep this fact")
        let currentMemories = store.savedMemories
        let invalidClipboard = ClipboardHistoryArchive(
            enabled: true,
            paused: false,
            entries: [ClipboardHistoryEntry(
                id: UUID(),
                kind: .text,
                createdAt: Date(),
                text: "",
                imageData: nil,
                preview: "invalid"
            )]
        )
        let validSettings = JarvisBackupSettings(
            responseMode: "Balanced",
            selectedModel: "llama3.2",
            accentName: "Cyan",
            backgroundStyleName: "Aurora",
            backgroundImagePath: nil,
            glassSurfacesEnabled: true,
            academicIntegrityMode: true,
            voiceProfile: "Natural Calm",
            selectedVoice: "",
            spokenRepliesEnabled: false,
            enabledSkills: JarvisSkill.allCases.map(\.rawValue),
            integrationsEnabled: false,
            hiddenToolGroups: [],
            customToolIdeas: [],
            customSkills: []
        )
        let archive = JarvisBackupArchive(
            memories: currentMemories,
            lessons: [],
            tasks: [],
            notes: [],
            messages: store.messages,
            recentCommands: [],
            actionLog: [],
            personal: PersonalData(),
            student: StudentData(),
            settings: validSettings,
            clipboardHistory: invalidClipboard
        )
        let data = try JSONEncoder.jarvisBackup.encode(archive)

        XCTAssertThrowsError(try store.stageBackupData(data))
        XCTAssertEqual(store.savedMemories, currentMemories)
        XCTAssertNil(store.backupPreview)
    }

    func testPreviewAndCancelDoNotOverwriteUntilConfirmed() throws {
        let source = AssistantStore(model: BackupMockModel())
        source.handle("Remember restore this fact")
        source.addNote("Restored note")
        let archive = source.makeBackup(includeClipboardHistory: false)
        let data = try JSONEncoder.jarvisBackup.encode(archive)

        let target = AssistantStore(model: BackupMockModel())
        target.handle("Remember keep this current fact")
        target.addNote("Current note")
        let currentMemories = target.savedMemories
        let currentNotes = target.notes.map(\.content)

        let preview = try target.stageBackupData(data)
        XCTAssertEqual(preview.memoryCount, 1)
        XCTAssertEqual(target.savedMemories, currentMemories)
        XCTAssertEqual(target.notes.map(\.content), currentNotes)

        target.cancelPendingBackupImport()
        XCTAssertNil(target.backupPreview)
        XCTAssertEqual(target.savedMemories, currentMemories)
        XCTAssertEqual(target.notes.map(\.content), currentNotes)
    }

    func testConfirmedImportPersistsAfterStoreRecreation() throws {
        let source = AssistantStore(model: BackupMockModel())
        source.handle("Remember restore after relaunch")
        source.addNote("This note should survive restore")
        source.saveCustomSkill(JarvisCustomSkill(
            name: "Restored skill",
            trigger: "run restored skill",
            detail: "Restored locally",
            actions: ["show my notes"]
        ))
        let clipboard = ClipboardHistoryStore(autoStartPolling: false)
        clipboard.setEnabled(true)
        clipboard.recordText("restored clipboard text")
        clipboard.togglePaused()
        let data = try JSONEncoder.jarvisBackup.encode(source.makeBackup(includeClipboardHistory: true))

        let target = AssistantStore(model: BackupMockModel())
        _ = try target.stageBackupData(data)
        target.confirmPendingBackupImport()

        XCTAssertEqual(target.savedMemories, ["restore after relaunch"])
        XCTAssertEqual(target.notes.map(\.content), ["This note should survive restore"])
        XCTAssertEqual(target.customSkills.map(\.name), ["Restored skill"])

        let restoredClipboard = ClipboardHistoryStore(autoStartPolling: false)
        XCTAssertTrue(restoredClipboard.isEnabled)
        XCTAssertTrue(restoredClipboard.isPaused)
        XCTAssertEqual(restoredClipboard.entries.first?.text, "restored clipboard text")

        let recreated = AssistantStore(model: BackupMockModel())
        XCTAssertEqual(recreated.savedMemories, ["restore after relaunch"])
        XCTAssertEqual(recreated.notes.map(\.content), ["This note should survive restore"])
        XCTAssertEqual(recreated.customSkills.map(\.name), ["Restored skill"])
    }

    func testConfirmAndCancelWithoutPendingImportAreSafeNoOps() {
        let store = AssistantStore(model: BackupMockModel())
        store.handle("Remember stay untouched")
        let memoriesBefore = store.savedMemories
        let messagesBefore = store.messages.count

        store.confirmPendingBackupImport()
        XCTAssertEqual(store.backupStatus, "There is no backup waiting for confirmation.")
        store.cancelPendingBackupImport()
        XCTAssertEqual(store.backupStatus, "Backup import cancelled. No data changed.")

        XCTAssertNil(store.backupPreview)
        XCTAssertEqual(store.savedMemories, memoriesBefore, "Cancel/confirm without a pending import must not touch data")
        XCTAssertEqual(store.messages.count, messagesBefore, "No stray assistant messages should be added")
    }
}
