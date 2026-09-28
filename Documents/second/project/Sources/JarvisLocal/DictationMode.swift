// Dictation Mode — DMG only.
//
// Hold a configurable global hotkey, speak, release, and Jarvis transcribes the audio
// with the macOS Speech framework using on-device recognition, cleans the
// transcript, shows a brief preview, and types it into whatever app is
// frontmost. Audio never leaves this Mac, screenshots/microphone buffers are
// never persisted, and the only stored state is the on/off preference plus the
// chosen hotkey.

#if DMG_BUILD || SWIFT_PACKAGE
import AppKit
import AVFoundation
import KeyboardShortcuts
import Speech
import SwiftUI

let dictationEnabledKey = "jarvis.local.dictation.enabled.v1"
let dictationHotKeyOptionKey = "jarvis.local.dictation.hotkey.v1"
let dictationHotKeyMigrationKey = "jarvis.local.dictation.hotkey.keyboard-shortcuts-migrated.v1"

extension KeyboardShortcuts.Name {
    static let dictation = Self("jarvis-local-dictation", default: .init(.space, modifiers: [.control, .option]))
}

enum DictationHotKeyEvent {
    case pressed
    case released
}

enum DictationHotKeyAction: Equatable {
    case startListening
    case finishListening
    case cancelPreview
    case ignore
}

enum DictationHotKeyBehavior {
    static func action(enabled: Bool, phase: DictationPanelModel.Phase, event: DictationHotKeyEvent) -> DictationHotKeyAction {
        guard enabled else { return .ignore }
        switch (event, phase) {
        case (.pressed, .hidden): return .startListening
        case (.pressed, .preview): return .cancelPreview
        case (.pressed, .listening): return .ignore
        case (.released, .listening): return .finishListening
        case (.released, .hidden), (.released, .preview): return .ignore
        }
    }
}

enum DictationHotKeyCatalog {
    static let legacyPresetIDs = [
        "control-option-space",
        "control-option-d",
        "command-shift-d",
        "f6",
        "f5"
    ]

    static func migrateLegacyPreset(_ id: String) -> KeyboardShortcuts.Shortcut? {
        switch id {
        case "control-option-space": return .init(.space, modifiers: [.control, .option])
        case "control-option-d": return .init(.d, modifiers: [.control, .option])
        case "command-shift-d": return .init(.d, modifiers: [.command, .shift])
        case "f6": return .init(.f6)
        case "f5": return .init(.f5)
        default: return nil
        }
    }
}

/// Removes filler words and obvious stumble repeats while preserving meaning.
/// Pure and side-effect free so it can be unit tested.
enum DictationTextCleaner {
    private static let fillerWords: Set<String> = [
        "um", "umm", "ummm", "uh", "uhh", "uhhh", "er", "erm", "err",
        "hmm", "hm", "mhm", "mm-hmm", "uh-huh", "uhhuh", "ahem"
    ]
    /// Duplicated words that are legitimate English and must not be collapsed.
    private static let duplicateWhitelist: Set<String> = ["had", "that", "very", "no"]

    static func clean(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let normalized = trimmed.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        let tokens = normalized.split(separator: " ").map(String.init)
        var kept: [String] = []
        var lastBare = ""
        for token in tokens {
            let bare = token.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:"))
            let bareLower = bare.lowercased()
            if fillerWords.contains(bareLower) { continue }
            let isStumbleRepeat = kept.last != nil
                && lastBare == bareLower
                && (bareLower.count >= 2 || bareLower == "i")
                && !duplicateWhitelist.contains(bareLower)
            if isStumbleRepeat { continue }
            kept.append(token)
            lastBare = bareLower
        }
        guard !kept.isEmpty else { return "" }
        return capitalizeSentences(kept.joined(separator: " "))
    }

    private static func capitalizeSentences(_ text: String) -> String {
        var characters = Array(text)
        guard !characters.isEmpty else { return text }
        characters[0] = Character(characters[0].uppercased())
        let terminators: Set<Character> = [".", "?", "!"]
        var capitalizeNext = false
        if characters.count > 1 {
            for index in 1..<characters.count {
                let character = characters[index]
                if terminators.contains(characters[index - 1]) {
                    capitalizeNext = true
                    continue
                }
                if capitalizeNext, character.isLetter {
                    characters[index] = Character(character.uppercased())
                    capitalizeNext = false
                }
            }
        }
        return String(characters)
    }
}

/// On-device speech recognition session. The microphone tap only feeds the
/// in-memory recognition request; no buffer is written to disk or network.
final class DictationSession: NSObject {
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var durationTimer: Timer?
    private var finalizationTimer: Timer?
    private var latest = ""
    private var stopped = true
    private var isFinishing = false
    private(set) var isRunning = false
    private(set) var isCapturingAudio = false

    var onPartial: ((String) -> Void)?
    var onStatus: ((String) -> Void)?
    var onError: ((String) -> Void)?
    var onFinished: ((String) -> Void)?

    func start() {
        guard !isRunning else { return }
        isRunning = true
        stopped = false
        latest = ""
        guard let recognizer = SFSpeechRecognizer(locale: Locale.current) else {
            fail("Speech recognition is not available for this Mac’s current language.")
            return
        }
        guard recognizer.supportsOnDeviceRecognition else {
            fail("On-device speech recognition is not installed for your language. Jarvis keeps audio on this Mac, so it will not send your voice to Apple servers. Add the language in System Settings → Keyboard → Dictation, then try again.")
            return
        }
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
            DispatchQueue.main.async {
                guard let self, !self.stopped else { return }
                guard granted else {
                    self.fail("Microphone access is needed for dictation. Enable it for JarvisLocal in System Settings → Privacy & Security → Microphone.")
                    return
                }
                SFSpeechRecognizer.requestAuthorization { [weak self] authorization in
                    DispatchQueue.main.async {
                        guard let self, !self.stopped else { return }
                        guard authorization == .authorized else {
                            self.fail("Speech recognition permission is needed. Enable it for JarvisLocal in System Settings → Privacy & Security → Speech Recognition.")
                            return
                        }
                        self.beginRecognition(recognizer)
                    }
                }
            }
        }
    }

    private func beginRecognition(_ recognizer: SFSpeechRecognizer) {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        let input = audioEngine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            fail("No microphone input is available. Choose a microphone in System Settings → Sound.")
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // Hard requirement: transcription must never leave this Mac.
        request.requiresOnDeviceRecognition = true
        self.request = request
        input.installTap(onBus: 0, bufferSize: 1_024, format: format) { buffer, _ in
            request.append(buffer)
        }
        do {
            try audioEngine.start()
            isCapturingAudio = true
        } catch {
            fail("Microphone could not start: \(error.localizedDescription)")
            return
        }
        onStatus?("Listening — release the hotkey to preview")
        // Safety cap so a forgotten session cannot keep the microphone open.
        durationTimer = Timer.scheduledTimer(withTimeInterval: 120, repeats: false) { [weak self] _ in
            DispatchQueue.main.async { self?.finish() }
        }
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self, !self.stopped else { return }
                if let result {
                    let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        self.latest = text
                        self.onPartial?(text)
                    }
                    if result.isFinal {
                        if self.isFinishing {
                            self.complete()
                        }
                        return
                    }
                }
                if error != nil {
                    if self.isFinishing {
                        self.complete()
                    } else if self.latest.isEmpty {
                        self.fail("Dictation stopped before any speech was captured. Try again.")
                    } else {
                        self.finish()
                    }
                }
            }
        }
    }

    /// Stops microphone capture and gives Speech a brief window to finalize
    /// the last audio buffers before delivering the best transcript.
    func finish() {
        guard !stopped, !isFinishing else { return }
        isFinishing = true
        isCapturingAudio = false
        durationTimer?.invalidate()
        durationTimer = nil
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        finalizationTimer?.invalidate()
        finalizationTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            self?.complete()
        }
    }

    private func complete() {
        guard !stopped else { return }
        stopped = true
        isFinishing = false
        isRunning = false
        cleanup()
        let captured = latest
        latest = ""
        if captured.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            onError?("No speech captured — dictation ended without typing anything.")
        } else {
            onFinished?(captured)
        }
    }

    /// Stops listening and delivers nothing.
    func cancel() {
        guard !stopped else { return }
        stopped = true
        isFinishing = false
        isRunning = false
        latest = ""
        cleanup()
    }

    private func fail(_ message: String) {
        stopped = true
        isFinishing = false
        isRunning = false
        latest = ""
        cleanup()
        onError?(message)
    }

    private func cleanup() {
        isCapturingAudio = false
        durationTimer?.invalidate()
        durationTimer = nil
        finalizationTimer?.invalidate()
        finalizationTimer = nil
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        task?.cancel()
        task = nil
        request = nil
    }

    deinit {
        durationTimer?.invalidate()
        finalizationTimer?.invalidate()
    }
}

@MainActor
final class DictationPanelModel: ObservableObject {
    enum Phase: Equatable {
        case hidden
        case listening
        case preview
    }

    @Published var phase: Phase = .hidden
    @Published var statusText = ""
    @Published var previewText = ""
    @Published var countdownSeconds = 0
    @Published var requiresAccessibility = false
}

/// Small non-activating floating panel. It never steals key focus, so the
/// dictated text keeps flowing into the app the user was typing in.
final class DictationIndicatorPanel: NSPanel {
    init(model: DictationPanelModel, onTypeNow: @escaping () -> Void, onCancel: @escaping () -> Void, onOpenAccessibility: @escaping () -> Void) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 220),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        level = .floating
        isFloatingPanel = true
        isMovable = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        contentView = NSHostingView(
            rootView: DictationIndicatorContent(model: model, onTypeNow: onTypeNow, onCancel: onCancel, onOpenAccessibility: onOpenAccessibility)
        )
    }

    func positionAtBottomCenterOfMainScreen() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let width: CGFloat = 440
        let height: CGFloat = 220
        let frame = NSRect(
            x: visible.midX - width / 2,
            y: visible.minY + 24,
            width: width,
            height: height
        )
        setFrame(frame, display: true)
    }
}

struct DictationIndicatorContent: View {
    @ObservedObject var model: DictationPanelModel
    let onTypeNow: () -> Void
    let onCancel: () -> Void
    let onOpenAccessibility: () -> Void

    var body: some View {
        Group {
            switch model.phase {
            case .hidden:
                EmptyView()
            case .listening:
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "waveform.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.red)
                        Text(model.statusText)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(2)
                    }
                    Text("Audio is transcribed on this Mac and never uploaded.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            case .preview:
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.requiresAccessibility ? "Preview kept — Accessibility required" : "Dictated text — typing in \(model.countdownSeconds)s…")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(model.previewText)
                        .font(.system(size: 13))
                        .lineLimit(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("Cleaned dictation preview")
                    if model.requiresAccessibility {
                        Text(model.statusText)
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Button(model.requiresAccessibility ? "Retry typing" : "Type now", action: onTypeNow)
                            .keyboardShortcut(.defaultAction)
                            .accessibilityLabel("Type the previewed dictation text now")
                        if model.requiresAccessibility {
                            Button("Accessibility settings", action: onOpenAccessibility)
                                .accessibilityLabel("Open Accessibility privacy settings")
                        }
                        Button("Cancel", action: onCancel)
                            .accessibilityLabel("Cancel dictation without typing")
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: 410, maxHeight: .infinity, alignment: model.phase == .preview ? .top : .center)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
    }
}

// MARK: - AssistantStore lifecycle (stored state lives in Main.swift)

@MainActor
extension AssistantStore {
    var dictationHotKeyTitle: String {
        KeyboardShortcuts.getShortcut(for: .dictation)?.description ?? "No hotkey set"
    }

    func setDictationEnabled(_ enabled: Bool) {
        guard enabled != dictationEnabled else { return }
        if enabled {
            guard KeyboardShortcuts.getShortcut(for: .dictation) != nil else {
                dictationStatus = "Set a dictation hotkey in Settings before using dictation."
                return
            }
            guard isSkillEnabled(.voice) else {
                dictationStatus = "Enable the Voice skill in Settings before using dictation."
                return
            }
            dictationEnabled = true
            UserDefaults.standard.set(true, forKey: dictationEnabledKey)
            KeyboardShortcuts.enable(.dictation)
            if KeyboardShortcuts.getShortcut(for: .dictation) != nil {
                dictationStatus = "Dictation is on. Hold \(dictationHotKeyTitle) while speaking; release to preview."
            } else {
                dictationStatus = "Set a dictation hotkey in Settings before using dictation."
            }
        } else {
            dictationEnabled = false
            UserDefaults.standard.set(false, forKey: dictationEnabledKey)
            stopDictationCompletely()
            dictationStatus = "Dictation is off."
        }
    }

    func dictationHotKeyDidChange(_ shortcut: KeyboardShortcuts.Shortcut?) {
        if dictationPanelModel.phase == .listening {
            dictationSession.cancel()
            isDictating = false
            dictationPanelModel.phase = .hidden
            hideDictationPanel()
            dictationStatus = "Dictation was cancelled because its hotkey changed."
        }
        if dictationEnabled, shortcut == nil {
            setDictationEnabled(false)
            dictationStatus = "Dictation was turned off because its hotkey was cleared. Set a hotkey in Settings to enable it again."
        } else if dictationEnabled {
            dictationStatus = "Dictation hotkey changed to \(dictationHotKeyTitle). Hold it while speaking; release to preview."
        } else {
            dictationStatus = shortcut.map { "Dictation hotkey set to \($0.description). Enable dictation to use it." }
                ?? "No dictation hotkey is set."
        }
    }

    func openMicrophoneSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") else { return }
        NSWorkspace.shared.open(url)
    }

    func openSpeechRecognitionSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition") else { return }
        NSWorkspace.shared.open(url)
    }

    func registerDictationHotKey() {
        KeyboardShortcuts.removeAllHandlers()
        KeyboardShortcuts.onKeyDown(for: .dictation) { [weak self] in
            Task { @MainActor in
                self?.handleDictationHotKey()
            }
        }
        KeyboardShortcuts.onKeyUp(for: .dictation) { [weak self] in
            Task { @MainActor in
                guard let self, self.dictationPanelModel.phase == .listening else { return }
                self.finishDictationHold()
            }
        }
        if dictationEnabled, KeyboardShortcuts.getShortcut(for: .dictation) != nil {
            KeyboardShortcuts.enable(.dictation)
            dictationStatus = "Dictation is on. Hold \(dictationHotKeyTitle) while speaking; release to preview."
        } else {
            KeyboardShortcuts.disable(.dictation)
            if dictationEnabled {
                dictationStatus = "Set a dictation hotkey in Settings before using dictation."
            }
        }
    }

    private func handleDictationHotKey() {
        switch DictationHotKeyBehavior.action(enabled: dictationEnabled, phase: dictationPanelModel.phase, event: .pressed) {
        case .startListening:
            beginDictation()
        case .cancelPreview:
            cancelDictationPreview()
        case .finishListening, .ignore:
            break
        }
    }

    private func finishDictationHold() {
        guard DictationHotKeyBehavior.action(enabled: dictationEnabled, phase: dictationPanelModel.phase, event: .released) == .finishListening else { return }
        guard dictationSession.isCapturingAudio else {
            // On the first run, macOS may be showing its permission prompts.
            // Releasing must not cause recording to begin after the user has let
            // go; cancel this attempt and invite a fresh hold after permission.
            dictationSession.cancel()
            isDictating = false
            dictationPanelModel.phase = .hidden
            hideDictationPanel()
            dictationStatus = "Hold ended before the microphone was ready. Grant the requested permissions, then hold the hotkey again."
            return
        }
        dictationSession.finish()
    }

    private func beginDictation() {
        guard isSkillEnabled(.voice) else {
            dictationStatus = "The Voice skill is disabled in Settings, so dictation cannot start."
            return
        }
        guard !dictationSession.isRunning else { return }
        if !AXIsProcessTrusted() {
            dictationStatus = "Heads up: Accessibility permission is needed before dictated text can be typed. Jarvis will ask you to enable it if typing fails."
        }
        cancelDictationTypeTimer()
        dictationPanelModel.phase = .listening
        dictationPanelModel.statusText = "Requesting microphone access…"
        dictationPanelModel.previewText = ""
        dictationPanelModel.requiresAccessibility = false
        dictationPreview = nil
        dictationPreviewText = ""
        isDictating = true
        dictationSession.onPartial = { [weak self] text in
            self?.dictationPanelModel.statusText = "Listening — \(text)"
        }
        dictationSession.onStatus = { [weak self] status in
            self?.dictationPanelModel.statusText = status
        }
        dictationSession.onError = { [weak self] message in
            self?.dictationFailed(message)
        }
        dictationSession.onFinished = { [weak self] raw in
            self?.dictationTranscribed(raw)
        }
        showDictationPanel()
        dictationSession.start()
    }

    func dictationTranscribed(_ raw: String) {
        isDictating = false
        let cleaned = DictationTextCleaner.clean(raw)
        guard !cleaned.isEmpty else {
            dictationPreview = nil
            dictationPreviewText = ""
            dictationPanelModel.phase = .hidden
            hideDictationPanel()
            dictationStatus = "Nothing to type — the cleaned transcript was empty."
            return
        }
        dictationPreviewText = cleaned
        dictationPreview = cleaned
        dictationPanelModel.requiresAccessibility = false
        dictationPanelModel.phase = .preview
        dictationPanelModel.previewText = cleaned
        dictationPanelModel.countdownSeconds = 3
        dictationStatus = "Review the dictated text — it will be typed shortly. Hold the hotkey again or choose Cancel to discard it."
        startDictationTypeTimer()
    }

    private func dictationFailed(_ message: String) {
        isDictating = false
        dictationPreviewText = ""
        dictationPreview = nil
        dictationPanelModel.previewText = ""
        dictationPanelModel.phase = .hidden
        hideDictationPanel()
        dictationStatus = message
        addAssistant("Dictation: \(message)")
    }

    func cancelDictationPreview() {
        cancelDictationTypeTimer()
        dictationPreviewText = ""
        dictationPreview = nil
        dictationPanelModel.previewText = ""
        dictationPanelModel.phase = .hidden
        hideDictationPanel()
        dictationPanelModel.requiresAccessibility = false
        dictationStatus = "Dictation cancelled. Nothing was typed."
    }

    func performDictationTyping() {
        cancelDictationTypeTimer()
        let text = dictationPreviewText
        guard !text.isEmpty else { return }
        guard AXIsProcessTrusted() else {
            dictationPanelModel.requiresAccessibility = true
            dictationPanelModel.statusText = "Enable Accessibility for Jarvis in System Settings → Privacy & Security → Accessibility. Your preview stays on this Mac and will not be typed until you retry."
            dictationPanelModel.countdownSeconds = 0
            dictationStatus = "Accessibility permission is required to type dictation. The preview is still available; grant access, then choose Retry typing."
            return
        }
        let targetApp = NSWorkspace.shared.frontmostApplication?.localizedName ?? "the current app"
        let result = dictationTyper.perform(.typeText(text))
        guard result == "Typed the requested text." else {
            // Preserve the locally held text if permission changed or posting
            // failed; nothing should disappear or enter conversation history.
            dictationPanelModel.requiresAccessibility = result.localizedCaseInsensitiveContains("Accessibility")
            dictationPanelModel.statusText = result
            dictationPanelModel.countdownSeconds = 0
            dictationStatus = result
            showDictationPanel()
            return
        }
        dictationPreviewText = ""
        dictationPreview = nil
        dictationPanelModel.previewText = ""
        dictationPanelModel.requiresAccessibility = false
        dictationPanelModel.phase = .hidden
        hideDictationPanel()
        dictationStatus = "Typed dictation into \(targetApp). The transcript was not saved in Jarvis."
    }

    private func startDictationTypeTimer() {
        cancelDictationTypeTimer()
        dictationTypeTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            DispatchQueue.main.async {
                self?.dictationCountdownTick()
            }
        }
    }

    private func dictationCountdownTick() {
        guard dictationPanelModel.phase == .preview else {
            cancelDictationTypeTimer()
            return
        }
        if dictationPanelModel.countdownSeconds <= 1 {
            performDictationTyping()
        } else {
            dictationPanelModel.countdownSeconds -= 1
        }
    }

    private func cancelDictationTypeTimer() {
        dictationTypeTimer?.invalidate()
        dictationTypeTimer = nil
    }

    private func showDictationPanel() {
        let panel = dictationPanel ?? makeDictationPanel()
        panel.positionAtBottomCenterOfMainScreen()
        panel.orderFrontRegardless()
    }

    private func makeDictationPanel() -> DictationIndicatorPanel {
        let panel = DictationIndicatorPanel(
            model: dictationPanelModel,
            onTypeNow: { [weak self] in self?.performDictationTyping() },
            onCancel: { [weak self] in self?.cancelDictationPreview() },
            onOpenAccessibility: { [weak self] in self?.openAccessibilitySettings() }
        )
        dictationPanel = panel
        return panel
    }

    private func hideDictationPanel() {
        dictationPanel?.orderOut(nil)
    }

    /// Full stop used by the settings toggle, Emergency Stop, and teardown.
    /// Disables the shortcut, cancels recognition, and clears the preview.
    func stopDictationCompletely() {
        dictationEnabled = false
        UserDefaults.standard.set(false, forKey: dictationEnabledKey)
        dictationSession.cancel()
        isDictating = false
        cancelDictationTypeTimer()
        dictationPreviewText = ""
        dictationPreview = nil
        dictationPanelModel.previewText = ""
        dictationPanelModel.phase = .hidden
        hideDictationPanel()
        dictationPanelModel.requiresAccessibility = false
        KeyboardShortcuts.disable(.dictation)
    }

    /// Routes dictation commands. Returns false when the text does not belong
    /// to these routes so normal handling continues.
    func handleDictationCommand(_ text: String, lower: String) -> Bool {
        if lower == "start dictation" || lower == "begin dictation" || lower == "dictate" || lower == "dictation" {
            addAssistant(dictationEnabled
                ? "Hold \(dictationHotKeyTitle) while speaking, then release to preview and type. Dictated text is not saved in Jarvis."
                : "Dictation is off. Enable it in Settings → Dictation mode, then hold \(dictationHotKeyTitle) while speaking.")
            return true
        }
        if lower == "stop dictation" || lower == "cancel dictation" {
            if dictationSession.isRunning {
                dictationSession.cancel()
                isDictating = false
                dictationPanelModel.phase = .hidden
                hideDictationPanel()
                dictationPanelModel.previewText = ""
                dictationPanelModel.requiresAccessibility = false
                dictationStatus = "Dictation cancelled. Nothing was typed."
            } else if dictationPanelModel.phase == .preview {
                cancelDictationPreview()
            } else {
                addAssistant("Dictation is not active right now.")
            }
            return true
        }
        return false
    }
}
#endif
