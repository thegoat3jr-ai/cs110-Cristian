import XCTest
import KeyboardShortcuts
@testable import JarvisLocal

#if DMG_BUILD || SWIFT_PACKAGE
@MainActor
final class DictationModeTests: XCTestCase {
    private let enabledKey = "jarvis.local.dictation.enabled.v1"
    private let hotKeyKey = "jarvis.local.dictation.hotkey.v1"
    private let hotKeyMigrationKey = "jarvis.local.dictation.hotkey.keyboard-shortcuts-migrated.v1"
    private let keyboardShortcutsKey = "KeyboardShortcuts_jarvis-local-dictation"
    private let skillsKey = "jarvis.local.skills.v1"
    private let migrationKey = "jarvis.local.agent-skills.migrated.v1"
    private let messagesKey = "jarvis.local.messages.v1"
    private let spokenRepliesKey = SpokenResponsePreferenceKey.repliesEnabled
    private let kokoroEnabledKey = SpokenResponsePreferenceKey.kokoroEnabled
    private let legacyKokoroAddressKey = SpokenResponsePreferenceKey.legacyKokoroAddress
    private let kokoroVoiceKey = SpokenResponsePreferenceKey.kokoroVoice
    private var originalEnabled: Any?
    private var originalHotKey: Any?
    private var originalHotKeyMigration: Any?
    private var originalKeyboardShortcut: Any?
    private var originalSkills: Any?
    private var originalMigration: Any?
    private var originalMessages: Any?
    private var originalSpokenReplies: Any?
    private var originalKokoroEnabled: Any?
    private var originalLegacyKokoroAddress: Any?
    private var originalKokoroVoice: Any?

    override func setUp() {
        super.setUp()
        let defaults = UserDefaults.standard
        originalEnabled = defaults.object(forKey: enabledKey)
        originalHotKey = defaults.object(forKey: hotKeyKey)
        originalHotKeyMigration = defaults.object(forKey: hotKeyMigrationKey)
        originalKeyboardShortcut = defaults.object(forKey: keyboardShortcutsKey)
        originalSkills = defaults.object(forKey: skillsKey)
        originalMigration = defaults.object(forKey: migrationKey)
        originalMessages = defaults.object(forKey: messagesKey)
        originalSpokenReplies = defaults.object(forKey: spokenRepliesKey)
        originalKokoroEnabled = defaults.object(forKey: kokoroEnabledKey)
        originalLegacyKokoroAddress = defaults.object(forKey: legacyKokoroAddressKey)
        originalKokoroVoice = defaults.object(forKey: kokoroVoiceKey)
        defaults.removeObject(forKey: enabledKey)
        defaults.removeObject(forKey: hotKeyKey)
        defaults.removeObject(forKey: hotKeyMigrationKey)
        defaults.removeObject(forKey: keyboardShortcutsKey)
        defaults.removeObject(forKey: messagesKey)
        defaults.removeObject(forKey: spokenRepliesKey)
        defaults.removeObject(forKey: kokoroEnabledKey)
        defaults.removeObject(forKey: legacyKokoroAddressKey)
        defaults.removeObject(forKey: kokoroVoiceKey)
        // Remove saved skills so every store starts with the all-skills default;
        // tests that disable the Voice skill must not leak into later stores.
        defaults.removeObject(forKey: skillsKey)
    }

    override func tearDown() {
        let defaults = UserDefaults.standard
        let restore: (String, Any?) -> Void = { key, value in
            if let value {
                defaults.set(value, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        restore(enabledKey, originalEnabled)
        restore(hotKeyKey, originalHotKey)
        restore(hotKeyMigrationKey, originalHotKeyMigration)
        restore(keyboardShortcutsKey, originalKeyboardShortcut)
        restore(skillsKey, originalSkills)
        restore(migrationKey, originalMigration)
        restore(messagesKey, originalMessages)
        restore(spokenRepliesKey, originalSpokenReplies)
        restore(kokoroEnabledKey, originalKokoroEnabled)
        restore(legacyKokoroAddressKey, originalLegacyKokoroAddress)
        restore(kokoroVoiceKey, originalKokoroVoice)
        super.tearDown()
    }

    // MARK: - Transcript cleaner

    func testCleanerRemovesFillerWordsAndKeepsMeaning() {
        XCTAssertEqual(DictationTextCleaner.clean("um so uh can you email John"), "So can you email John")
        XCTAssertEqual(DictationTextCleaner.clean("the the meeting is at noon"), "The meeting is at noon")
        XCTAssertEqual(DictationTextCleaner.clean("i i think we should ship"), "I think we should ship")
        XCTAssertEqual(DictationTextCleaner.clean("erm it's uhh working okay"), "It's working okay")
    }

    func testCleanerPreservesLegitimateDuplicatesAndPunctuation() {
        XCTAssertEqual(DictationTextCleaner.clean("I had had hope that that would work"), "I had had hope that that would work")
        XCTAssertEqual(DictationTextCleaner.clean("um, hello! uh, how are you?"), "Hello! How are you?")
    }

    func testCleanerHandlesEmptyAndFillerOnlyInput() {
        XCTAssertEqual(DictationTextCleaner.clean(""), "")
        XCTAssertEqual(DictationTextCleaner.clean("   "), "")
        XCTAssertEqual(DictationTextCleaner.clean("um uh er"), "")
        XCTAssertEqual(DictationTextCleaner.clean("um."), "")
    }

    func testCleanerCapitalizesSentences() {
        XCTAssertEqual(DictationTextCleaner.clean("good morning. how are you? i'm fine"), "Good morning. How are you? I'm fine")
    }

    // MARK: - Hotkey catalog

    func testLegacyHotkeyPresetsMigrateToKeyboardShortcuts() {
        XCTAssertEqual(
            DictationHotKeyCatalog.migrateLegacyPreset("control-option-space"),
            KeyboardShortcuts.Shortcut(.space, modifiers: [.control, .option])
        )
        XCTAssertEqual(
            DictationHotKeyCatalog.migrateLegacyPreset("command-shift-d"),
            KeyboardShortcuts.Shortcut(.d, modifiers: [.command, .shift])
        )
        XCTAssertEqual(DictationHotKeyCatalog.migrateLegacyPreset("f6"), KeyboardShortcuts.Shortcut(.f6))
        XCTAssertNil(DictationHotKeyCatalog.migrateLegacyPreset("unknown"))
    }

    func testHoldToTalkStartsOnPressAndFinishesOnRelease() {
        XCTAssertEqual(
            DictationHotKeyBehavior.action(enabled: true, phase: .hidden, event: .pressed),
            .startListening
        )
        XCTAssertEqual(
            DictationHotKeyBehavior.action(enabled: true, phase: .listening, event: .pressed),
            .ignore
        )
        XCTAssertEqual(
            DictationHotKeyBehavior.action(enabled: true, phase: .listening, event: .released),
            .finishListening
        )
        XCTAssertEqual(
            DictationHotKeyBehavior.action(enabled: true, phase: .preview, event: .pressed),
            .cancelPreview
        )
        XCTAssertEqual(
            DictationHotKeyBehavior.action(enabled: false, phase: .hidden, event: .pressed),
            .ignore
        )
    }

    // MARK: - Store behavior

    func testDictationIsOffByDefaultAndPersistsOnlyTheFlag() {
        let store = AssistantStore(model: DictationMockModel())
        XCTAssertFalse(store.dictationEnabled, "Dictation must be off by default")
        XCTAssertNil(store.dictationPreview)
        XCTAssertFalse(UserDefaults.standard.bool(forKey: enabledKey))

        store.setDictationEnabled(true)
        XCTAssertTrue(store.dictationEnabled)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: enabledKey))
        // The default shortcut is registered only in response to opt-in.
        XCTAssertNotNil(KeyboardShortcuts.getShortcut(for: .dictation))

        store.setDictationEnabled(false)
        XCTAssertFalse(store.dictationEnabled)
        XCTAssertFalse(UserDefaults.standard.bool(forKey: enabledKey))
        XCTAssertFalse(store.isDictating)
        XCTAssertNil(store.dictationPreview)
    }

    func testDictationShortcutChangeUpdatesStatusAndKeepsCustomBinding() {
        let store = AssistantStore(model: DictationMockModel())
        let shortcut = KeyboardShortcuts.Shortcut(.k, modifiers: [.command, .option])
        KeyboardShortcuts.setShortcut(shortcut, for: .dictation)
        store.dictationHotKeyDidChange(shortcut)
        XCTAssertEqual(store.dictationHotKeyTitle, shortcut.description)
        XCTAssertTrue(store.dictationStatus.contains(shortcut.description))

        store.dictationEnabled = false
        KeyboardShortcuts.setShortcut(nil, for: .dictation)
        store.dictationHotKeyDidChange(nil)
        XCTAssertEqual(store.dictationHotKeyTitle, "No hotkey set")
        XCTAssertTrue(store.dictationStatus.contains("No dictation hotkey"))
    }

    func testDictationCommandsRouteWithoutPollingOtherHandlers() {
        let store = AssistantStore(model: DictationMockModel())
        XCTAssertTrue(store.handleDictationCommand("start dictation", lower: "start dictation"))
        XCTAssertTrue(store.handleDictationCommand("stop dictation", lower: "stop dictation"))
        XCTAssertTrue(store.handleDictationCommand("cancel dictation", lower: "cancel dictation"))
        XCTAssertFalse(store.handleDictationCommand("what time is it", lower: "what time is it"))
    }

    func testTranscriptStaysInPreviewAndIsNotPersistedToConversation() {
        let store = AssistantStore(model: DictationMockModel())
        let messagesBefore = store.messages.map(\.text)
        let persistedBefore = UserDefaults.standard.data(forKey: messagesKey)

        store.dictationTranscribed("um hello the the world")

        XCTAssertEqual(store.dictationPreview, "Hello the world")
        XCTAssertEqual(store.dictationPreviewText, "Hello the world")
        XCTAssertEqual(store.messages.map(\.text), messagesBefore)
        XCTAssertEqual(UserDefaults.standard.data(forKey: messagesKey), persistedBefore)
        XCTAssertFalse(store.messages.contains(where: { $0.text.contains("Hello the world") }))
        store.cancelDictationPreview()
        XCTAssertNil(store.dictationPreview)
        XCTAssertEqual(UserDefaults.standard.data(forKey: messagesKey), persistedBefore)
    }

    func testCancellingPreviewDiscardsTextWithoutSavingIt() {
        let store = AssistantStore(model: DictationMockModel())
        let messageCountBefore = store.messages.count
        store.dictationPreview = "Draft"
        store.dictationPreviewText = "Draft"
        store.dictationPanelModel.phase = .preview

        store.cancelDictationPreview()

        XCTAssertNil(store.dictationPreview)
        XCTAssertTrue(store.dictationPreviewText.isEmpty)
        XCTAssertFalse(store.isDictating)
        XCTAssertEqual(store.messages.count, messageCountBefore)
        XCTAssertFalse(store.messages.contains(where: { $0.text.contains("Draft") }))
    }

    func testVoiceSkillDisabledBlocksEnablingDictation() {
        let store = AssistantStore(model: DictationMockModel())
        store.setSkillEnabled(false, for: .voice)
        store.setDictationEnabled(true)
        XCTAssertFalse(store.dictationEnabled, "Dictation must not enable when the Voice skill is disabled")
        XCTAssertFalse(UserDefaults.standard.bool(forKey: enabledKey))
    }

    func testAccessibilityDenialKeepsPreviewAvailableForRetry() throws {
        guard !AXIsProcessTrusted() else {
            throw XCTSkip("This environment already grants Accessibility; avoid posting a real keyboard event in a unit test.")
        }
        let store = AssistantStore(model: DictationMockModel())
        store.dictationPreview = "Keep this local preview"
        store.dictationPreviewText = "Keep this local preview"
        store.dictationPanelModel.phase = .preview

        store.performDictationTyping()

        XCTAssertEqual(store.dictationPreview, "Keep this local preview")
        XCTAssertEqual(store.dictationPreviewText, "Keep this local preview")
        XCTAssertTrue(store.dictationPanelModel.requiresAccessibility)
        XCTAssertEqual(store.dictationPanelModel.phase, .preview, "The preview should stay visible while permission is granted")
        XCTAssertTrue(store.dictationStatus.contains("Accessibility"))
        XCTAssertFalse(store.messages.contains(where: { $0.text.contains("Keep this local preview") }))
    }
}

private final class DictationMockModel: JarvisModelClient {
    func selectModel(_ name: String) {}
    func status() async -> String { "mock ready" }
    func answer(question: String, screenContext: String, memory: String, activeApp: String) async -> String { "" }
    func editText(_ text: String, instruction: String) async -> String { text }
    func humanize(_ text: String) async -> String { text }
    func makeSlides(topic: String) async -> String { "" }
    func summarize(document: String, name: String) async -> String { "" }
}
#endif
