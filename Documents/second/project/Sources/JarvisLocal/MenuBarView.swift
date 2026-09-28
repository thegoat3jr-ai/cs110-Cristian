import SwiftUI
import AVFoundation
import CoreGraphics
import AppKit

struct MenuBarView: View {
    let compact: Bool
    /// When true the panel uses the top-centre notch chrome (menu-bar popover).
    /// Secondary windows such as the mini chat keep the plain rounded surface.
    let notchStyle: Bool

    init(compact: Bool = false, notchStyle: Bool = true) {
        self.compact = compact
        self.notchStyle = notchStyle
    }

    @EnvironmentObject private var assistant: AssistantStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var commandIsFocused: Bool
    @State private var command = ""
    @State private var hoveredAction: String?
    @State private var feedback = ""
    @State private var toast: JarvisToast?
    @State private var errorMessage: String?
    @State private var lastSubmittedCommand = ""
    @State private var responseText = ""
    @State private var responseState: PopoverRequestState = .ready
    @State private var submittedMessageCount = 0
    @State private var isSubmitting = false
    @State private var hoveredHeaderIcon = false
    @FocusState private var headerIconIsFocused: Bool
    @FocusState private var focusedKeyboardControl: PopoverKeyboardControl?
    @State private var permissionPrompt: PermissionPrompt?
    @State private var voicePhase: PopoverVoicePhase = .ready
    @State private var voiceHoldActive = false
    @State private var suppressNextMicTap = false
    @State private var spaceMonitor: Any?
#if DMG_BUILD || SWIFT_PACKAGE
    @StateObject private var clipboardHistory = ClipboardHistoryStore()
    @State private var showClipboardHistory = false
    @State private var clipboardSearch = ""
    @State private var showClearClipboardConfirmation = false
#endif

    private let quickActions: [(title: String, icon: String, command: String)] = [
        ("See my screen", "eye", "what is on my screen"),
        ("Read clipboard", "doc.on.clipboard", "read my clipboard")
    ]

    var body: some View {
        Group {
            if notchStyle {
                NotchPanelSurface {
                    panelContent
                }
                .background(NotchWindowConfigurator())
            } else {
                panelContent
                    .background {
                        ZStack {
                            Rectangle().fill(.ultraThinMaterial)
                            LinearGradient(
                                colors: [assistant.accentColor.opacity(0.14), .clear, Color.blue.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .blendMode(.screen)
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.38 : 0.18), radius: 22, y: 10)
            }
        }
        .frame(width: compact ? 340 : 380, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) { toastOverlay }
        .tint(assistant.accentColor)
        .onChange(of: feedback) { value in
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            feedback = ""
            showToast(text)
        }
        .onAppear {
            DispatchQueue.main.async {
                commandIsFocused = true
                installSpacePushToTalk()
            }
        }
        .onDisappear {
            if let spaceMonitor { NSEvent.removeMonitor(spaceMonitor) }
            spaceMonitor = nil
        }
        .onChange(of: assistant.voiceTranscript) { transcript in
            guard assistant.isTalking || voicePhase == .transcribing else { return }
            command = transcript
        }
        .onChange(of: assistant.isThinking) { thinking in
            if thinking {
                responseState = .thinking
            } else if !responseText.isEmpty {
                responseState = .responding
                isSubmitting = false
            }
        }
        .onChange(of: assistant.messages.count) { _ in
            refreshResponse()
        }
        .onExitCommand {
            if assistant.isThinking || assistant.isTalking {
                assistant.emergencyStop()
                feedback = "Stopped"
            }
        }
        .accessibilityElement(children: .contain)
        .onMoveCommand { direction in
            let controls = PopoverKeyboardControl.allCases
            let current = focusedKeyboardControl.flatMap { controls.firstIndex(of: $0) } ?? 0
            let next: Int
            switch direction {
            case .down, .right: next = min(current + 1, controls.count - 1)
            case .up, .left: next = max(current - 1, 0)
            @unknown default: next = current
            }
            focusedKeyboardControl = controls[next]
        }
        .confirmationDialog(permissionPrompt?.title ?? "Permission", isPresented: Binding(
            get: { permissionPrompt != nil },
            set: { if !$0 { permissionPrompt = nil } }
        ), titleVisibility: .visible) {
            if permissionPrompt == .screen {
                Button("Allow Screen Recording") {
                    permissionPrompt = nil
                    if CGPreflightScreenCaptureAccess() { assistant.captureScreen() }
                    else if CGRequestScreenCaptureAccess() { feedback = "Screen Recording permission requested" }
                    else { feedback = "Screen Recording permission was denied or cancelled" }
                }
                Button("Open Privacy & Permissions") { openPrivacySettings() }
            } else if permissionPrompt == .clipboard {
                Button("Read Clipboard") {
                    permissionPrompt = nil
                    assistant.inspectClipboard()
                    feedback = "Clipboard read locally"
                }
            }
            Button("Cancel", role: .cancel) { permissionPrompt = nil }
        } message: {
            Text(permissionPrompt?.message ?? "")
        }
#if DMG_BUILD || SWIFT_PACKAGE
        .confirmationDialog("Clear clipboard history?", isPresented: $showClearClipboardConfirmation, titleVisibility: .visible) {
            Button("Clear Unpinned Entries") {
                clipboardHistory.clearUnpinned()
            }
            Button("Clear All (Including Pinned)", role: .destructive) {
                clipboardHistory.clearAll()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Clear Unpinned keeps your pinned entries. Clear All permanently removes every locally stored entry from this Mac.")
        }
#endif
    }

    private var panelContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            input
            if !responseText.isEmpty {
                responseView
            }
            errorArea
            quickActionsView
#if DMG_BUILD || SWIFT_PACKAGE
            dictationQuickSection
            clipboardHistorySection
#endif
            footer
        }
        .padding(.horizontal, compact ? JarvisDesign.Spacing.sm : JarvisDesign.Spacing.md)
        .padding(.top, compact ? JarvisDesign.Spacing.xs : JarvisDesign.Spacing.sm)
        .padding(.bottom, JarvisDesign.Spacing.xs)
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let toast {
            JarvisToastPill(toast: toast)
                .padding(.horizontal, JarvisDesign.Spacing.sm)
                .padding(.bottom, JarvisDesign.Spacing.md)
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func showToast(_ text: String, systemName: String = "checkmark.circle.fill", tint: Color = .green) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.82)) {
            toast = JarvisToast(text: text, systemName: systemName, tint: tint)
        }
        let token = toast?.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            guard toast?.id == token else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                toast = nil
            }
        }
    }

    private var header: some View {
        HStack(spacing: JarvisDesign.Spacing.xs) {
            Button {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
                feedback = "Command center opened"
            } label: {
                JarvisRoundGlyph(
                    size: 28,
                    tint: assistant.isTalking ? .blue : assistant.isThinking ? .orange : assistant.accentColor,
                    isActive: assistant.isThinking || assistant.isTalking,
                    isFocused: headerIconIsFocused
                )
            }
            .buttonStyle(JarvisPressStyle())
            .focused($headerIconIsFocused)
            .onHover { hoveredHeaderIcon = $0 }
            .help("Open Jarvis AI command center")
            .accessibilityLabel("Open Jarvis AI")
            .accessibilityHint("Opens the full Jarvis command center")
            VStack(alignment: .leading, spacing: 1) {
                Text("Jarvis Local")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .tracking(-0.2)
                Text(statusText.uppercased())
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Circle()
                .fill(statusColor)
                .frame(width: 7, height: 7)
                .overlay {
                    if (assistant.isThinking || assistant.isTalking) && !reduceMotion {
                        Circle()
                            .stroke(statusColor.opacity(0.45), lineWidth: 2)
                            .scaleEffect(1.6)
                            .opacity(0.7)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: assistant.isThinking || assistant.isTalking)
                .accessibilityLabel(statusText)
        }
        .padding(.bottom, JarvisDesign.Spacing.xs)
    }

    private var input: some View {
        let trimmedCommand = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let canSubmit = !trimmedCommand.isEmpty && !assistant.isThinking && !isSubmitting

        return HStack(spacing: JarvisDesign.Spacing.xs) {
            Image(systemName: "bolt.circle.fill")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(assistant.accentColor.opacity(0.70))
                .accessibilityHidden(true)
            TextField("Ask Jarvis anything…", text: $command, prompt: Text("Ask Jarvis anything…").foregroundColor(Color.primary.opacity(0.72)))
                .foregroundStyle(Color.primary.opacity(0.98))
                .textFieldStyle(.plain)
                .focused($commandIsFocused)
                .focused($focusedKeyboardControl, equals: .input)
                .onSubmit { submit() }
                .accessibilityLabel("Command input")
            if assistant.isThinking {

                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Jarvis is thinking")
                Button {
                    assistant.emergencyStop()
                    feedback = "Stopped"
                } label: {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.red)
                .help("Stop response")
                .accessibilityLabel("Stop response")
            } else {
                Button {
                    if suppressNextMicTap {
                        suppressNextMicTap = false
                    } else if assistant.isTalking {
                        cancelVoiceCapture()
                    } else {
                        beginVoiceCapture()
                    }
                } label: {
                    Image(systemName: assistant.isTalking ? "stop.fill" : "mic.fill")
                        .foregroundStyle(assistant.isTalking ? .white : assistant.accentColor)
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                        .background(assistant.isTalking ? Color.blue : assistant.accentColor.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .help(assistant.isTalking ? "Stop listening" : "Record command")
                .accessibilityLabel(assistant.isTalking ? "Cancel voice recording" : "Hold to record voice command")
                .onLongPressGesture(minimumDuration: 0, pressing: { pressing in
                    voiceHoldActive = pressing
                    if pressing {
                        beginVoiceCapture()
                    } else if assistant.isTalking {
                        suppressNextMicTap = true
                        cancelVoiceCapture()
                    }
                }, perform: {})
            }
            Button(action: submit) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(canSubmit ? Color.white : Color.secondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
                    .background(canSubmit ? assistant.accentColor : Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSubmit)
            .keyboardShortcut(.return, modifiers: [.command])
            .help("Send command (Command-Return)")
            .accessibilityLabel("Send command")
        }
        .padding(.horizontal, compact ? JarvisDesign.Spacing.xs : JarvisDesign.Spacing.sm)
        .padding(.vertical, compact ? JarvisDesign.Spacing.xxs : JarvisDesign.Spacing.xs)

        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.thinMaterial)
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [assistant.accentColor.opacity(0.08), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(commandIsFocused ? assistant.accentColor.opacity(0.48) : Color.white.opacity(0.10), lineWidth: 1)
        }
        .shadow(color: commandIsFocused ? assistant.accentColor.opacity(0.10) : .clear, radius: 5)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: commandIsFocused)
    }

    private var responseView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: responseState == .responding ? "checkmark.circle.fill" : "circle.dotted")
                    .foregroundStyle(responseState == .responding ? .green : assistant.accentColor)
                Text(responseState.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            ScrollView {
                Text(responseText)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 120)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Jarvis response: \(responseText)")
    }

    @ViewBuilder
    private var errorArea: some View {
        if let errorMessage {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 5) {
                    Text(errorMessage)
                        .font(.caption)
                    if !lastSubmittedCommand.isEmpty {
                        Button("Retry") { retry() }
                            .buttonStyle(.link)
                            .font(.caption)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(JarvisDesign.Spacing.sm)
            .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
                    .strokeBorder(Color.orange.opacity(0.32), lineWidth: 1)
            }
            .padding(.top, JarvisDesign.Spacing.xs)
        }
    }

    private var quickActionsView: some View {
        VStack(alignment: .leading, spacing: JarvisDesign.Spacing.xs) {
            Text("QUICK ACTIONS")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(.secondary)
                .padding(.top, compact ? JarvisDesign.Spacing.sm : JarvisDesign.Spacing.md)
            ForEach(quickActions, id: \.title) { action in
                actionRow(title: action.title, icon: action.icon) {
                    feedback = ""
                    errorMessage = nil
                    permissionPrompt = action.title == "See my screen" ? .screen : .clipboard
                }
            }
            actionRow(title: "Open command center", icon: "rectangle.expand.diagonal") {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
                feedback = "Command center opened"
            }
#if DMG_BUILD || SWIFT_PACKAGE
            actionRow(title: "Ask about a screen region", icon: "rectangle.dashed") {
                feedback = ""
                errorMessage = nil
                assistant.askAboutScreenRegion()
            }
#endif
            Button("Privacy & Permissions", systemImage: "lock.shield") {
                openPrivacySettings()
            }
            .buttonStyle(JarvisSecondaryButtonStyle())
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("Open Privacy and Permissions settings")
        }
    }

#if DMG_BUILD || SWIFT_PACKAGE
    private var dictationQuickSection: some View {
        VStack(alignment: .leading, spacing: JarvisDesign.Spacing.xs) {
            HStack(spacing: JarvisDesign.Spacing.sm) {
                JarvisIconChip(systemName: "keyboard.macbook", color: assistant.accentColor, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dictation")
                        .font(.system(size: 12, weight: .semibold))
                    Text(assistant.dictationEnabled ? "On · hotkey \(assistant.dictationHotKeyTitle)" : "Off by default")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { assistant.dictationEnabled },
                    set: { assistant.setDictationEnabled($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(!assistant.isSkillEnabled(.voice))
                .labelsHidden()
                .accessibilityLabel("Enable dictation")
            }
            if assistant.dictationEnabled {
                Label(assistant.dictationStatus, systemImage: "keyboard")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, JarvisDesign.Spacing.sm)
        .padding(.vertical, JarvisDesign.Spacing.xs)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var clipboardHistorySection: some View {
        VStack(alignment: .leading, spacing: JarvisDesign.Spacing.xs) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                    showClipboardHistory.toggle()
                }
            } label: {
                HStack(spacing: JarvisDesign.Spacing.sm) {
                    JarvisIconChip(systemName: "clock.arrow.circlepath", color: assistant.accentColor, size: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Clipboard History")
                            .font(.system(size: 12, weight: .semibold))
                        Text(clipboardHistory.isEnabled ? "\(clipboardHistory.entries.count) saved locally" : "Off by default")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: showClipboardHistory ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(assistant.accentColor.opacity(0.65))
                }
                .padding(.horizontal, JarvisDesign.Spacing.sm)
                .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(JarvisPressStyle())
            .accessibilityLabel("Clipboard History")
            .accessibilityHint("Shows locally stored clipboard entries")

            if showClipboardHistory {
                VStack(alignment: .leading, spacing: 8) {
                    Text(clipboardHistory.privacyNotice)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Toggle("Enable local capture", isOn: Binding(
                            get: { clipboardHistory.isEnabled },
                            set: { clipboardHistory.setEnabled($0) }
                        ))
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        Spacer()
                        if clipboardHistory.isEnabled {
                            Button("Ignore Next Copy") {
                                clipboardHistory.ignoreNextCopy()
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                            .disabled(clipboardHistory.isPaused)
                            .accessibilityLabel("Ignore the next clipboard copy")
                            Button(clipboardHistory.isPaused ? "Resume" : "Pause") {
                                clipboardHistory.togglePaused()
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                            .accessibilityLabel(clipboardHistory.isPaused ? "Resume clipboard capture" : "Pause clipboard capture")
                        }
                    }

                    HStack {
                        Label(clipboardHistory.status, systemImage: clipboardHistory.isPaused ? "pause.circle" : "lock.shield")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button("Clear…") {
                            showClearClipboardConfirmation = true
                        }
                        .buttonStyle(.borderless)
                        .font(.caption2)
                        .disabled(clipboardHistory.entries.isEmpty)
                        .accessibilityLabel("Clear clipboard history")
                    }

                    if clipboardHistory.isEnabled {
                        TextField("Search history…", text: $clipboardSearch)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                            .accessibilityLabel("Search clipboard history")

                        let filtered = clipboardHistory.matchingEntries(for: clipboardSearch)
                        if filtered.isEmpty {
                            Text(clipboardSearch.isEmpty ? "No clipboard entries yet." : "No matching entries.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 4)
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 5) {
                                    ForEach(filtered) { entry in
                                        clipboardEntryRow(entry)
                                    }
                                }
                            }
                            .frame(maxHeight: compact ? 150 : 190)
                        }
                    } else {
                        Text("Clipboard capture is disabled. Nothing is being watched or saved.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, JarvisDesign.Spacing.sm)
                .padding(.vertical, JarvisDesign.Spacing.xs)
                .background(Color.black.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.top, JarvisDesign.Spacing.xs)
    }

    private func clipboardEntryRow(_ entry: ClipboardHistoryEntry) -> some View {
        HStack(spacing: 7) {
            if entry.kind == .image, let data = entry.imageData, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Image(systemName: "doc.plaintext")
                    .frame(width: 28, height: 28)
                    .foregroundStyle(assistant.accentColor)
                    .background(assistant.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.preview)
                    .font(.caption)
                    .lineLimit(2)
                    .truncationMode(.tail)
                Text(entry.createdAt, style: .relative)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button {
                clipboardHistory.togglePin(entry)
                showToast(entry.pinned ? "Unpinned" : "Pinned to top", systemName: "pin.fill", tint: assistant.accentColor)
            } label: {
                Image(systemName: entry.pinned ? "pin.fill" : "pin")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(entry.pinned ? assistant.accentColor : .secondary)
            .help(entry.pinned ? "Unpin entry" : "Pin entry to the top")
            .accessibilityLabel(entry.pinned ? "Unpin clipboard entry" : "Pin clipboard entry")
            Button {
                clipboardHistory.copy(entry)
                showToast("Copied ✓")
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .help("Copy entry")
            .accessibilityLabel("Copy clipboard entry")
            Button {
                clipboardHistory.delete(entry)
                showToast("Deleted", systemName: "trash.fill", tint: .red)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.red.opacity(0.85))
            .help("Delete entry")
            .accessibilityLabel("Delete clipboard entry")
        }
        .padding(.vertical, 3)
        .help(entry.kind == .text ? String((entry.text ?? entry.preview).prefix(600)) : "Image clipboard entry")
    }
#endif

    private func openPrivacySettings() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        feedback = "Open Settings → Permissions to review access"
    }

    private func actionRow(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: JarvisDesign.Spacing.sm) {
                JarvisIconChip(systemName: icon, color: assistant.accentColor, size: 28)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Spacer(minLength: JarvisDesign.Spacing.xs)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(assistant.accentColor.opacity(0.58))
                    .frame(width: 24, height: 24)
            }
            .padding(.horizontal, JarvisDesign.Spacing.sm)
            .padding(.vertical, JarvisDesign.Spacing.xxs)
            .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(hoveredAction == title ? assistant.accentColor.opacity(0.12) : Color.white.opacity(0.035))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(hoveredAction == title ? assistant.accentColor.opacity(0.28) : Color.white.opacity(0.06), lineWidth: 1)
                    }
            }
        }
        .buttonStyle(JarvisPressStyle())
        .onHover { hovering in
            hoveredAction = hovering ? title : nil
        }
        .focused($focusedKeyboardControl, equals: title == "See my screen" ? .screen : title == "Read clipboard" ? .clipboard : .commandCenter)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Divider()
                .padding(.top, compact ? JarvisDesign.Spacing.sm : JarvisDesign.Spacing.md)
            HStack(spacing: JarvisDesign.Spacing.xs) {
                Circle()
                    .fill(assistant.ambientStatus.color)
                    .frame(width: 7, height: 7)
                    .shadow(color: assistant.ambientStatus.color == .green ? .green.opacity(0.55) : .clear, radius: 5)
                Text(assistant.ambientStatus.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 5) {
                    Circle()
                        .fill(modelStatusPresentation.color)
                        .frame(width: 5, height: 5)
                    Text(modelStatusPresentation.label)
                        .font(.caption2)
                        .foregroundStyle(modelStatusPresentation.color.opacity(0.9))
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Ambient status: \(assistant.ambientStatus.label). AI model status: \(modelStatusPresentation.label)")
            }
        }
    }

    private var modelState: JarvisModelState { assistant.modelState }

    private var modelStatusPresentation: (label: String, color: Color) {
        switch modelState {
        case .ready: return ("Model ready", .green)
        case .loading: return ("Model loading…", .orange)
        case .offline: return ("Model offline", .secondary)
        }
    }

    private var statusText: String {
        if assistant.isTalking || voicePhase == .listening { return "Listening" }
        if voicePhase == .transcribing { return "Transcribing" }
        if voicePhase == .error { return "Error" }
        if assistant.isThinking || responseState == .thinking { return "Thinking" }
        return responseState.label
    }

    private var statusColor: Color {
        if assistant.isTalking { return .blue }
        if assistant.isThinking { return .orange }
        return modelStatusPresentation.color
    }

    private func submit() {
        guard !assistant.isThinking, !isSubmitting else { return }
        let value = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            errorMessage = "Type a question or command first."
            responseState = .error
            feedback = ""
            commandIsFocused = true
            return
        }
        command = ""
        lastSubmittedCommand = value
        submittedMessageCount = assistant.messages.count
        responseText = ""
        responseState = .thinking
        isSubmitting = true
        errorMessage = nil
        feedback = ""
        assistant.handle(value)
        refreshResponse()
        commandIsFocused = true
    }

    private func beginVoiceCapture() {
        guard !assistant.isThinking else { return }
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        guard status != .denied, status != .restricted else {
            voicePhase = .error
            feedback = "Microphone permission denied. Open Privacy & Permissions to retry."
            return
        }
        voicePhase = .listening
        feedback = "Listening — release to edit"
        assistant.beginPushToTalk()
    }

    private func cancelVoiceCapture() {
        assistant.cancelPushToTalkForEditing()
        voicePhase = .transcribing
        command = assistant.voiceTranscript
        DispatchQueue.main.async {
            voicePhase = command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .error : .ready
            feedback = command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "No speech detected. Try again." : "Transcription ready to edit"
            commandIsFocused = true
        }
    }

    private func installSpacePushToTalk() {
        guard spaceMonitor == nil else { return }
        spaceMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
            guard commandIsFocused, event.keyCode == 49 else { return event }
            if event.type == .keyDown, !event.isARepeat {
                beginVoiceCapture()
                return nil
            }
            if event.type == .keyUp {
                cancelVoiceCapture()
                return nil
            }
            return nil
        }
    }

    private func retry() {
        guard !lastSubmittedCommand.isEmpty, !assistant.isThinking, !isSubmitting else { return }
        command = lastSubmittedCommand
        errorMessage = nil
        submit()
    }

    private func refreshResponse() {
        guard assistant.messages.count > submittedMessageCount else { return }
        guard let latest = assistant.messages.reversed().first(where: { $0.role == .assistant }) else { return }
        responseText = latest.text
        responseState = .responding
        isSubmitting = false
    }
}

enum PopoverKeyboardControl: String, CaseIterable {
    case input, screen = "See my screen", clipboard = "Read clipboard", commandCenter = "Open command center"
}

enum PopoverVoicePhase: Equatable { case ready, listening, transcribing, error }

enum PermissionPrompt: Identifiable, Equatable {
    case screen, clipboard
    var id: String { title }
    var title: String { self == .screen ? "Screen Recording Permission" : "Read Clipboard" }
    var message: String { self == .screen ? "Jarvis needs Screen Recording access to inspect your screen locally." : "Jarvis will read the current text clipboard locally for this request." }
}

enum PopoverRequestState {
    case ready, thinking, responding, error

    var label: String {
        switch self {
        case .ready: return "Ready"
        case .thinking: return "Thinking"
        case .responding: return "Responding"
        case .error: return "Error"
        }
    }
}
