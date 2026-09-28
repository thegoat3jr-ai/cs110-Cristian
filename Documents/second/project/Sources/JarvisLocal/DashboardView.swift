#if DMG_BUILD
import LaunchAtLogin
#endif
#if DMG_BUILD || SWIFT_PACKAGE
import KeyboardShortcuts
#endif
import SwiftUI
import AppKit
import AVFoundation
import Speech
import ApplicationServices
import CoreGraphics

enum CommandMode: String, CaseIterable, Identifiable {
    case ask = "Ask"
    case notes = "Notes"
    case study = "Study"
    case vision = "Vision"
    case tools = "Tools"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .ask: return "bubble.left.and.bubble.right"
        case .notes: return "note.text"
        case .study: return "book.closed"
        case .vision: return "eye"
        case .tools: return "wrench.and.screwdriver"
        }
    }
}

enum OverviewWidget: String, CaseIterable, Codable, Identifiable {
    case dayAndTime
    case localAIModel
    case systemHealth
    case battery
    case voiceStatus
    case screenContext
    case tasks
    case localMemory

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dayAndTime: return "Day & time"
        case .localAIModel: return "Local AI model"
        case .systemHealth: return "System health"
        case .battery: return "Battery"
        case .voiceStatus: return "Voice status"
        case .screenContext: return "Screen context"
        case .tasks: return "Tasks"
        case .localMemory: return "Local memory"
        }
    }

    var icon: String {
        switch self {
        case .dayAndTime: return "clock"
        case .localAIModel: return "cpu"
        case .systemHealth: return "gauge.with.dots.needle.67percent"
        case .battery: return "battery.75percent"
        case .voiceStatus: return "mic"
        case .screenContext: return "eye"
        case .tasks: return "checklist"
        case .localMemory: return "archivebox"
        }
    }

    static let defaults: [OverviewWidget] = [.dayAndTime, .localAIModel, .systemHealth, .battery, .voiceStatus]
}

struct ContentView: View {
    @EnvironmentObject private var assistant: AssistantStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var command = ""
    @State private var activeSection = "Overview"
    @State private var commandMode: CommandMode = .ask
    @State private var noteSearchText = ""
    @State private var newNoteTitle = ""
    @State private var newNoteContent = ""
    @State private var showNewNoteEditor = false
    @AppStorage("jarvis.active.section.v1") private var storedActiveSection = "Overview"
    @State private var humanizeText = ""
    @State private var slideTopic = ""
    @State private var taskText = ""
    @State private var noteText = ""
    @State private var fileSearchText = ""
    @State private var showDeleteDataConfirmation = false
#if DMG_BUILD || SWIFT_PACKAGE
    @State private var includeClipboardInBackup = false
#endif
    @State private var showConversationHistory = false
    @State private var studentAssignmentText = ""
    @State private var editInstruction = ""
    @State private var glowPhase = false
    @State private var showAllRAMUsers = false
    @State private var showAllCodingAgents = false
    @State private var showAllRAMAdvice = false
    @State private var showResponseVoice = false
    @State private var showOverviewDetails = false
    @State private var showOverviewCustomizer = false
    @State private var expandedSettingsRow: String?
    @State private var activityFilter = "Commands"
    @AppStorage("jarvis.overview.widgets.v1") private var storedOverviewWidgets = ""
    @State private var overviewWidgets = OverviewWidget.defaults
    @State private var draftOverviewWidgets = OverviewWidget.defaults + OverviewWidget.allCases.filter { !OverviewWidget.defaults.contains($0) }
    @State private var draftEnabledOverviewWidgets = Set(OverviewWidget.defaults)
    @FocusState private var commandIsFocused: Bool

    private var accentColor: Color { assistant.accentColor }

    private var panelFill: AnyShapeStyle {
        assistant.glassSurfacesEnabled ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Color.white.opacity(0.055))
    }

    @ViewBuilder
    private var themeBackground: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()
            if assistant.backgroundStyleName == "Picture",
               let path = assistant.backgroundImagePath,
               let image = NSImage(contentsOfFile: path) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .opacity(0.24)
                    .blur(radius: assistant.glassSurfacesEnabled ? 0 : 1)
                    .ignoresSafeArea()
                (colorScheme == .dark ? Color.black : Color.white)
                    .opacity(colorScheme == .dark ? (assistant.glassSurfacesEnabled ? 0.38 : 0.52) : 0.18)
                    .ignoresSafeArea()
            } else if assistant.backgroundStyleName == "Midnight" {
                LinearGradient(colors: [.black, .indigo.opacity(0.55), accentColor.opacity(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
            } else if assistant.backgroundStyleName == "Sunset" {
                LinearGradient(colors: [.orange.opacity(0.22), .pink.opacity(0.14), .purple.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
            } else if assistant.backgroundStyleName == "Plain" {
                Color(nsColor: .windowBackgroundColor)
                    .ignoresSafeArea()
            } else {
                LinearGradient(colors: [accentColor.opacity(0.22), .clear, Color.blue.opacity(0.13)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                Rectangle()
                    .fill(.black.opacity(colorScheme == .dark ? 0.10 : 0.02))
                    .ignoresSafeArea()
            }
            if !reduceMotion {
                Circle()
                    .fill(RadialGradient(colors: [accentColor.opacity(0.12), .clear], center: .center, startRadius: 4, endRadius: 180))
                    .frame(width: 360, height: 360)
                    .blur(radius: 20)
                    .offset(x: glowPhase ? 150 : -120, y: glowPhase ? -90 : 80)
                    .opacity(0.7)
                    .animation(.easeInOut(duration: 8).repeatForever(autoreverses: true), value: glowPhase)
                    .allowsHitTesting(false)
            }
        }
    }

    private let sections = [
        ("Overview", "square.grid.2x2", "Live Jarvis snapshot"),
        ("Command", "command", "Ask, see, remember, or study"),
        ("Tools", "wrench.and.screwdriver", "Create and clean"),
        ("Settings", "slider.horizontal.3", "Permissions and voice")
    ]

    var body: some View {
        ZStack {
            themeBackground

            HStack(spacing: 0) {
                sidebar
                Divider().opacity(0.35)
                mainSurface
                Divider().opacity(0.35)
                contextRail
            }
            .padding(14)
        }
        .frame(minWidth: 860, minHeight: 560)
        .tint(accentColor)
        .sheet(item: $assistant.pendingAction) { pending in
            ApprovalView(pending: pending) {
                assistant.approvePendingAction()
            } onCancel: {
                assistant.rejectPendingAction()
            }
        }
        .sheet(isPresented: $assistant.showWelcome) {
            WelcomeView {
                assistant.dismissWelcome()
            }
        }
#if DMG_BUILD || SWIFT_PACKAGE
        .sheet(isPresented: Binding(
            get: { assistant.backupPreview != nil },
            set: { isPresented in
                if !isPresented, assistant.backupPreview != nil {
                    assistant.cancelPendingBackupImport()
                }
            }
        )) {
            if let preview = assistant.backupPreview {
                BackupPreviewSheet(
                    preview: preview,
                    onImport: { assistant.confirmPendingBackupImport() },
                    onCancel: { assistant.cancelPendingBackupImport() }
                )
                .environmentObject(assistant)
            }
        }
#endif
        .onAppear {
            let validSections = sections.map(\.0)
            activeSection = validSections.contains(storedActiveSection) ? storedActiveSection : "Overview"
            loadOverviewWidgets()
            NSApp.activate(ignoringOtherApps: true)
            if !reduceMotion {
                glowPhase = true
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                JarvisIconChip(systemName: "bolt.circle.fill", color: JarvisDesign.ColorToken.accent, size: 38)
                    .shadow(color: JarvisDesign.Shadow.glow, radius: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text("JARVIS")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                    Text("LOCAL INTELLIGENCE")
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 30)

#if DMG_BUILD || SWIFT_PACKAGE
            HStack(spacing: 6) {
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 9, weight: .semibold))
                Text("Version \(JarvisAppVersion.display)")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(0.4)
            }
            .foregroundStyle(.secondary)
            .padding(.bottom, 22)
            .accessibilityLabel("Jarvis version \(JarvisAppVersion.display)")
#endif

            Text("WORKSPACE")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(.secondary)
                .padding(.bottom, 10)

            VStack(spacing: 6) {
                ForEach(sections, id: \.0) { section in
                    sidebarButton(title: section.0, icon: section.1, subtitle: section.2)
                }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(assistant.voiceEnabled ? Color.green : Color.secondary.opacity(0.5))
                        .frame(width: 7, height: 7)
                    Text("VOICE \(voiceState.label.uppercased())")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(assistant.voiceEnabled ? .green : .secondary)
                }
                Text("Private by design")
                    .font(.headline)
                Text("Screen context, memories, and commands stay on this Mac unless you start a local model.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(JarvisDesign.Spacing.md)
            .background(panelFill, in: RoundedRectangle(cornerRadius: JarvisDesign.Radius.medium, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.08), radius: 10, y: 4)
        }
        .padding(JarvisDesign.Spacing.lg)
        .frame(width: 232)
    }

    private func sidebarButton(title: String, icon: String, subtitle: String) -> some View {
        Button {
            selectSection(title)
        } label: {
            HStack(spacing: JarvisDesign.Spacing.sm) {
                JarvisIconChip(systemName: icon, color: activeSection == title ? accentColor : .secondary, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, JarvisDesign.Spacing.sm)
            .padding(.vertical, JarvisDesign.Spacing.xs)
            .foregroundStyle(activeSection == title ? .primary : .secondary)
            .background(activeSection == title ? accentColor.opacity(0.14) : Color.white.opacity(0.025), in: RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous))
            .overlay {
                if activeSection == title {
                    RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
                        .strokeBorder(accentColor.opacity(0.28), lineWidth: 1)
                }
            }
            .shadow(color: activeSection == title ? accentColor.opacity(0.12) : .clear, radius: 8)
            .overlay(alignment: .leading) {
                if activeSection == title {
                    Capsule()
                        .fill(.cyan)
                        .frame(width: 3)
                }
            }
        }
        .buttonStyle(JarvisPressStyle())
        .keyboardShortcut(sectionShortcut(for: title), modifiers: .command)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }

    private func selectSection(_ title: String) {
        guard sections.contains(where: { $0.0 == title }) else { return }
        if reduceMotion {
            activeSection = title
        } else {
            withAnimation(.easeInOut(duration: 0.22)) {
                activeSection = title
            }
        }
        storedActiveSection = title
        if title == "Command" { commandMode = .ask }
        if title == "Tools" { commandMode = .tools }
    }

    private func sectionShortcut(for title: String) -> KeyEquivalent {
        switch title {
        case "Overview": return "1"
        case "Command": return "2"
        case "Tools": return "3"
        default: return "4"
        }
    }

    private var mainSurface: some View {
        VStack(spacing: 0) {
            topBar
            Divider().opacity(0.35)

            if activeSection == "Overview" {
                overviewView
            } else if activeSection == "Command" || activeSection == "Tools" {
                commandView
            } else {
                settingsView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: JarvisDesign.Radius.large, style: .continuous)
                .fill(.thinMaterial)
                .overlay {
                    RoundedRectangle(cornerRadius: JarvisDesign.Radius.large, style: .continuous)
                        .fill(LinearGradient(colors: [accentColor.opacity(0.055), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: JarvisDesign.Radius.large, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: JarvisDesign.Radius.large, style: .continuous))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.07), radius: 18, y: 7)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: activeSection)
    }

    private var topBar: some View {
        HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(activeSection == "Command" || activeSection == "Tools" ? commandMode.rawValue : activeSection)
                        .id(activeSection)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .transition(reduceMotion ? .identity : .opacity)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: activeSection)
                    Text(statusDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    assistant.clearConversation()
                } label: {
                    Label("New session", systemImage: "plus.message")
                }
                .buttonStyle(JarvisSecondaryButtonStyle())
                .help("Clear the current conversation")
                HStack(spacing: 8) {
                JarvisPill(title: "LOCAL", systemName: "cpu", color: .green)
                JarvisPill(title: "PRIVATE", systemName: "lock.fill", color: accentColor)
            }
        }
        .padding(.horizontal, JarvisDesign.Spacing.lg)
        .padding(.vertical, JarvisDesign.Spacing.md)
    }

    private var statusDescription: String {
        if assistant.isTalking { return "Listening to your command" }
        if assistant.isThinking { return "Working with local context" }
        if assistant.voiceEnabled { return "Voice is ready when you are" }
        return "Ready for your next command"

    }


    private var overviewView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Good to see you.")
                            .font(.system(size: 31, weight: .bold, design: .rounded))
                        Text("Your private command center is ready. Pick a starting point or ask anything below.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    ZStack {
                        Circle()
                            .fill(Color.cyan.opacity(0.12))
                            .frame(width: 74, height: 74)
                        Circle()
                            .stroke(Color.cyan.opacity(0.35), lineWidth: 1)
                            .frame(width: 64, height: 64)
                        Image(systemName: "bolt.circle.fill")
                            .font(.system(size: 25, weight: .semibold))
                            .foregroundStyle(.cyan)
                    }
                }

                HStack {
                    Label("Overview details", systemImage: "rectangle.grid.2x2")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Customize", systemImage: "slider.horizontal.3") {
                        draftOverviewWidgets = overviewWidgets + OverviewWidget.allCases.filter { !overviewWidgets.contains($0) }
                        draftEnabledOverviewWidgets = Set(overviewWidgets)
                        showOverviewCustomizer = true
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                    Button(showOverviewDetails ? "Show less" : "Show more") {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            showOverviewDetails.toggle()
                        }
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                    .accessibilityLabel(showOverviewDetails ? "Hide overview details" : "Show overview details")
                }

                if overviewWidgets.isEmpty {
                    Text("No overview cards selected. Use Customize to choose what appears here.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 12)], spacing: 12) {
                        ForEach(overviewWidgets) { widget in
                            overviewWidgetCard(widget)
                        }
                    }
                }

                Text("QUICK START")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 14)], spacing: 14) {
                    overviewActionCard(title: "See my screen", detail: "Capture and read the desktop locally.", icon: "eye.fill", color: .cyan) {
                        assistant.handle("what is on my screen")
                    }
                    overviewActionCard(title: "Clean Downloads", detail: "Review clutter before moving anything.", icon: "sparkles.rectangle.stack.fill", color: .orange) {
                        selectSection("Tools")
                        assistant.scanDownloads()
                    }
                    overviewActionCard(title: "Learn a topic", detail: "Ask Jarvis to research it from the Command tab.", icon: "globe.americas.fill", color: .green) {
                        selectSection("Command")
                        command = "learn about "
                        commandIsFocused = true
                    }
                    overviewActionCard(title: "Make a presentation", detail: "Turn an idea into a slide outline.", icon: "rectangle.3.group.fill", color: .purple) {
                        selectSection("Tools")
                    }
                }

                    HStack(alignment: .top, spacing: 14) {
                    overviewPanel(title: "System health", icon: "gauge.with.dots.needle.67percent") {
                        HStack {
                            Text(assistant.systemHealth.availableLabel)
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundStyle(healthColor)
                            Text("RAM available")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        Text("Thermal pressure: \(assistant.systemHealth.thermalLabel). Conservative local-model budget: \(assistant.systemHealth.conservativeModelBudget).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    overviewPanel(title: "Your day", icon: "checklist") {
                        if assistant.tasks.filter({ !$0.isComplete }).isEmpty {
                            Label("No open tasks", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text("Add one from Tools or say “remind me to …”.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            let openTasks = assistant.tasks.filter { !$0.isComplete }
                            HStack {
                                Text("\(openTasks.count)")
                                    .font(.system(size: 34, weight: .bold, design: .rounded))
                                    .foregroundStyle(.cyan)
                                Text(openTasks.count == 1 ? "open task" : "open tasks")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            ForEach(openTasks.prefix(3)) { task in
                                HStack(spacing: 8) {
                                    Circle().fill(.cyan).frame(width: 6, height: 6)
                                    Text(task.title).lineLimit(1)
                                    Spacer()
                                }
                                .font(.caption)
                            }
                        }
                    }
                    overviewPanel(title: "Local knowledge", icon: "graduationcap") {
                        HStack {
                            Text("\(assistant.learnedKnowledge.count)")
                                .font(.system(size: 34, weight: .bold, design: .rounded))
                                .foregroundStyle(.cyan)
                            Text(assistant.learnedKnowledge.count == 1 ? "lesson learned" : "lessons learned")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        Text("Teach preferences and rules explicitly. Nothing is learned from your microphone or screen automatically.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                HStack {
                    Label("Private by design", systemImage: "lock.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.cyan)
                    Spacer()
                    Text("Actions always require your approval")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(15)
                .background(panelFill, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.08), radius: 10, y: 4)
            }
            .padding(28)
        }
        .sheet(isPresented: $showOverviewCustomizer) {
            overviewCustomizerSheet
        }
    }

    private var overviewCustomizerSheet: some View {
        VStack(alignment: .leading, spacing: JarvisDesign.Spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Customize overview")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("Choose the cards you want to see and drag to reorder them.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Reset to defaults") {
                    draftOverviewWidgets = OverviewWidget.defaults + OverviewWidget.allCases.filter { !OverviewWidget.defaults.contains($0) }
                    draftEnabledOverviewWidgets = Set(OverviewWidget.defaults)
                }
                .buttonStyle(JarvisSecondaryButtonStyle())
            }

            List {
                ForEach(draftOverviewWidgets) { widget in
                    Toggle(isOn: Binding(
                        get: { draftEnabledOverviewWidgets.contains(widget) },
                        set: { enabled in
                            if enabled {
                                draftEnabledOverviewWidgets.insert(widget)
                            } else {
                                draftEnabledOverviewWidgets.remove(widget)
                            }
                        }
                    )) {
                        Label(widget.title, systemImage: widget.icon)
                    }
                }
                .onMove { source, destination in
                    draftOverviewWidgets.move(fromOffsets: source, toOffset: destination)
                }
            }
            .listStyle(.inset)
            .frame(minHeight: 280)

            HStack {
                Text("Changes are saved locally on this Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                JarvisPrimaryButton(title: "Save", systemName: "checkmark") {
                    overviewWidgets = draftOverviewWidgets.filter { draftEnabledOverviewWidgets.contains($0) }
                    persistOverviewWidgets()
                    showOverviewCustomizer = false
                }
            }
        }
        .padding(JarvisDesign.Spacing.xl)
        .frame(width: 520, height: 500)
        .background(.thinMaterial)
    }

    private func loadOverviewWidgets() {
        guard let data = storedOverviewWidgets.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([OverviewWidget].self, from: data),
              !decoded.isEmpty else {
            overviewWidgets = OverviewWidget.defaults
            return
        }
        overviewWidgets = decoded.filter { OverviewWidget.allCases.contains($0) }
    }

    private func persistOverviewWidgets() {
        guard let data = try? JSONEncoder().encode(overviewWidgets),
              let json = String(data: data, encoding: .utf8) else { return }
        storedOverviewWidgets = json
    }

    private var screenState: JarvisScreenState { assistant.screenState }
    private var modelState: JarvisModelState { assistant.modelState }
    private var voiceState: JarvisVoiceState { assistant.voiceState }

    private var dashboardModelStatusLabel: String { modelState.label }

    private var dashboardModelStatusColor: Color {
        switch modelState {
        case .ready: return .green
        case .loading: return .orange
        case .offline: return .secondary
        }
    }

    private var healthColor: Color {
        switch assistant.systemHealth.thermalState {
        case .nominal: return .green
        case .fair: return .orange
        case .serious, .critical: return .red
        @unknown default: return .secondary
        }
    }

    private func overviewStatusCard(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                Spacer()
                Circle().fill(color).frame(width: 7, height: 7)
            }
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panelFill, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        }
    }

    @ViewBuilder
    private func overviewWidgetCard(_ widget: OverviewWidget) -> some View {
        switch widget {
        case .dayAndTime:
            overviewStatusCard(title: widget.title, value: Date.now.formatted(date: .abbreviated, time: .shortened), icon: widget.icon, color: .cyan)
        case .localAIModel:
            overviewStatusCard(title: widget.title, value: dashboardModelStatusLabel, icon: widget.icon, color: dashboardModelStatusColor)
        case .systemHealth:
            overviewStatusCard(title: widget.title, value: "\(assistant.systemHealth.availableLabel) free • \(assistant.systemHealth.thermalLabel)", icon: widget.icon, color: healthColor)
        case .battery:
            overviewStatusCard(title: widget.title, value: assistant.computerStatus.batteryEstimate, icon: widget.icon, color: .green)
        case .voiceStatus:
            overviewStatusCard(title: widget.title, value: assistant.voiceEnabled ? "Ready" : "Standby", icon: widget.icon, color: assistant.voiceEnabled ? .green : .secondary)
        case .screenContext:
            overviewStatusCard(title: widget.title, value: screenState.label, icon: widget.icon, color: screenState == .ready ? .cyan : screenState == .permissionNeeded || screenState == .capturing ? .orange : .secondary)
        case .tasks:
            overviewStatusCard(title: widget.title, value: "\(assistant.tasks.filter { !$0.isComplete }.count) open", icon: widget.icon, color: .cyan)
        case .localMemory:
            overviewStatusCard(title: widget.title, value: "\(assistant.memoryCount) facts • \(assistant.learnedKnowledge.count) lessons", icon: widget.icon, color: .cyan)
        }
    }

    private func overviewActionCard(title: String, detail: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panelFill, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.08), radius: 10, y: 4)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func overviewPanel<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
            content()
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(panelFill, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        }
    }

    private var commandView: some View {
        VStack(spacing: 0) {
            commandModeSwitcher
            if commandMode == .ask {
                hero
                conversation
                composer
            } else {
                commandModeContent
            }
        }
    }

    private var commandModeSwitcher: some View {
        HStack(spacing: 6) {
            ForEach(CommandMode.allCases) { mode in
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                        commandMode = mode
                    }
                } label: {
                    Label(mode.rawValue, systemImage: mode.icon)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 36)
                        .foregroundStyle(commandMode == mode ? .primary : .secondary)
                        .background(commandMode == mode ? accentColor.opacity(0.18) : Color.white.opacity(0.04), in: Capsule())
                        .overlay(Capsule().stroke(commandMode == mode ? accentColor.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1))
                }
                .buttonStyle(JarvisPressStyle())
                .accessibilityLabel("Command mode \(mode.rawValue)")
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var commandModeContent: some View {
        switch commandMode {
        case .notes:
            notesModeView
        case .study:
            studentView
        case .vision:
            visionView
        case .tools:
            toolsView
        case .ask:
            EmptyView()
        }
    }

    private var hero: some View {
        HStack(spacing: 24) {
            ZStack {
                Circle()
                    .stroke(Color.cyan.opacity(0.18), lineWidth: 1)
                    .frame(width: 142, height: 142)
                Circle()
                    .stroke(Color.cyan.opacity(0.10), lineWidth: 1)
                    .frame(width: 116, height: 116)
                Circle()
                    .fill(RadialGradient(colors: [.cyan.opacity(0.55), .blue.opacity(0.18), .clear], center: .center, startRadius: 2, endRadius: 64))
                    .frame(width: 104, height: 104)
                    .scaleEffect(assistant.isTalking && !reduceMotion ? 1.12 : 1.0)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: assistant.isTalking)
                Image(systemName: assistant.isTalking ? "waveform" : "sparkles")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(.white)
            }
            .frame(width: 150)

            VStack(alignment: .leading, spacing: 10) {
                Text(assistant.isTalking ? "I’m listening" : assistant.isThinking ? "One moment" : "How can I help?")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text(assistant.isTalking ? "Finish your command when you’re done. I’ll process one clear request." : "Ask naturally. Jarvis will show you what it understood before it changes anything.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    quickPrompt("Screen", icon: "eye")
                    quickPrompt("Open app", icon: "arrow.up.right.square")
                    quickPrompt("Remember", icon: "bookmark")
                }
                if !assistant.recentCommands.isEmpty {
                    Text("RECENT")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        ForEach(assistant.recentCommands.prefix(3), id: \.self) { recent in
                            Button {
                                command = recent
                                commandIsFocused = true
                            } label: {
                                Text(recent)
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(.white.opacity(0.05), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Spacer()
        }
        .padding(.horizontal, 34)
        .padding(.vertical, 25)
        .background(panelFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(accentColor.opacity(0.18), lineWidth: 1)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.20), .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .padding(1)
            }
        }
        .shadow(color: accentColor.opacity(0.10), radius: 16, y: 6)
        .padding(22)
    }

    private func quickPrompt(_ text: String, icon: String) -> some View {
        Button {
            command = text
            commandIsFocused = true
        } label: {
            Label(text, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(.white.opacity(0.06), in: Capsule())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.78), value: activeSection)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(visibleMessages) { message in
                        ConversationRow(message: message)
                            .id(message.id)
                            .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
                    }
                    if assistant.isThinking {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Jarvis is thinking locally…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                        .transition(reduceMotion ? .identity : .opacity)
                    }
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 12)
            }
            .onChange(of: assistant.messages.count) { _ in
                if let last = assistant.messages.last {
                    if reduceMotion {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    } else {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
        }
    }

    private var visibleMessages: [Message] {
        // Sanitize at render time too, so an already-running app never shows
        // obsolete fallback text or repeated screen captures.
        let sanitized = assistant.messages.filter { message in
            guard message.role == .assistant else { return true }
            let lower = message.text.lowercased()
            return !lower.contains("currently offline and didn’t match that to a command")
                && !lower.contains("not connected to your computer")
                && !lower.contains("i'd be happy to help you with your script and video")
                && !(lower.contains("accessibility context unavailable") && lower.contains("brave tab"))
        }.reduce(into: [Message]()) { result, message in
            if message.role == .assistant,
               let previous = result.last,
               previous.role == .assistant,
               ConversationSupport.shouldSuppressDuplicateAssistant(previous: previous.text, current: message.text) {
                return
            }
            result.append(message)
        }
        if showConversationHistory {
            return sanitized
        }
        return Array(sanitized.filter { $0.role == .assistant }.suffix(2))
    }

    private var composer: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: "command")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Ask Jarvis anything…", text: $command, prompt: Text("Ask Jarvis anything…").foregroundColor(Color.primary.opacity(0.72)))
                    .textFieldStyle(.plain)
                    .focused($commandIsFocused)
                    .onSubmit { submit() }
                if !command.isEmpty {
                    Button { command = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 44)

                    }
                    .buttonStyle(.plain)
                }
                Button {
                    assistant.toggleCommandRecording()
                } label: {
                    Image(systemName: assistant.isTalking ? "stop.fill" : "mic.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(assistant.isTalking ? Color.red : accentColor, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(assistant.isTalking ? "Stop recording" : "Record command")
                .help(assistant.isTalking ? "Finish command" : "Record one command")
                Button(action: submit) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(command.isEmpty ? Color.secondary : Color.black)
                        .frame(width: 30, height: 30)
                        .background(command.isEmpty ? .white.opacity(0.08) : accentColor, in: Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.return, modifiers: [.command])
                .accessibilityLabel("Send command")
                .help("Send command (Command-Return)")
                .disabled(command.isEmpty)
            }
            .padding(.leading, 14)
            .padding(.trailing, 7)
            .padding(.vertical, 7)
            .background(panelFill, in: RoundedRectangle(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.16 : 0.07), radius: 10, y: 4)
            Text(assistant.isThinking ? "Jarvis is working locally • you can wait for the answer or use Emergency stop in Settings" : assistant.isTalking ? "Recording one command • click the red button when finished" : "Record command is the reliable mode • microphone stays off until you ask")
                .font(.caption2)
                .foregroundStyle(assistant.isThinking ? .orange : .secondary)
            Text("Try: “teach I prefer short answers” to save a preference, or “learn about video editing” to research a topic for this conversation.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Circle()
                    .fill(assistant.isThinking ? Color.orange : Color.green)
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 18)
    }

    private func submit() {
        let value = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        command = ""
        assistant.handle(value)
    }

    private var contextRail: some View {
        VStack(alignment: .leading, spacing: JarvisDesign.Spacing.md) {
            Text("LIVE CONTEXT")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(.secondary)

            contextCard(title: "Desktop", icon: "display") {
                if let image = assistant.screenImage {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 135)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(assistant.foregroundApp)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(screenState.label)
                                .font(.caption2)
                                .foregroundStyle(screenState == .permissionNeeded ? .orange : .secondary)
                        }
                        Spacer()
                        Button("Capture again", systemImage: "arrow.clockwise") {
                            assistant.captureScreen()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        .disabled(assistant.isCapturingScreen)
                    }
                } else {
                    VStack(alignment: .leading, spacing: JarvisDesign.Spacing.sm) {
                        Label(screenState.label, systemImage: screenState == .capturing ? "hourglass" : screenState == .permissionNeeded ? "lock.shield" : "eye.slash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(screenState == .capturing || screenState == .permissionNeeded ? .orange : .secondary)
                        Text(screenState == .permissionNeeded ? "Allow Screen Recording in System Settings before capturing." : screenState == .capturing ? "Reading the desktop locally." : "Capture the desktop when you want Jarvis to inspect it.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Capture screen", systemImage: assistant.isCapturingScreen ? "hourglass" : "display.and.arrow.down") {
                            assistant.captureScreen()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        .disabled(assistant.isCapturingScreen)
                    }
                }
            }

            contextCard(title: "Awareness", icon: "antenna.radiowaves.left.and.right") {
                Toggle(isOn: Binding(
                    get: { assistant.ambientModeEnabled },
                    set: { _ in assistant.toggleAmbientMode() }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ambient mode")
                            .font(.subheadline.weight(.semibold))
                        Text("Refreshes local context only")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
            }

            contextCard(title: "Local memory", icon: "archivebox") {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(assistant.memoryCount)")
                        .font(.system(size: 27, weight: .bold, design: .rounded))
                        .foregroundStyle(.cyan)
                    Text(assistant.memoryCount == 1 ? "saved fact" : "saved facts")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                HStack(spacing: 5) {
                    Text("\(assistant.notes.count)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.cyan)
                    Text(assistant.notes.count == 1 ? "saved note" : "saved notes")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 5) {
                    Text("\(assistant.learnedKnowledge.count)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.cyan)
                    Text("learned lessons")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text("Say “remember that…” for facts or “make a note that says…” for notes.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(JarvisDesign.Spacing.md)
        .frame(width: 290, alignment: .top)
    }

    private func contextCard<Content: View>(title: String, icon: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        JarvisSurface(cornerRadius: JarvisDesign.Radius.medium, padding: JarvisDesign.Spacing.md) {
            VStack(alignment: .leading, spacing: JarvisDesign.Spacing.sm) {
                Label(title, systemImage: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                content()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var visionView: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Button {
                    assistant.captureScreen()
                } label: {
                    Label(assistant.isCapturingScreen ? "Capturing…" : "Capture desktop", systemImage: assistant.isCapturingScreen ? "hourglass" : "display.and.arrow.down")
                }
                .buttonStyle(JarvisPrimaryButtonStyle())
                .disabled(assistant.isCapturingScreen)
                Button("Open Screen Recording settings", systemImage: "lock.shield") {
                    assistant.openScreenRecordingSettings()
                }
                .buttonStyle(JarvisSecondaryButtonStyle())
            }
#if DMG_BUILD || SWIFT_PACKAGE
            Button {
                assistant.askAboutScreenRegion()
            } label: {
                Label("Ask about a screen region…", systemImage: "rectangle.dashed.badge.record")
            }
            .buttonStyle(JarvisSecondaryButtonStyle())
            .disabled(assistant.visionCaptureInProgress)
            HStack {
                Picker("Vision model", selection: Binding(
                    get: { assistant.selectedVisionModel },
                    set: { assistant.selectVisionModel($0) }
                )) {
                    Text("moondream (light, default)").tag("moondream")
                    Text("llava (higher quality)").tag("llava")
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 280)
                Spacer()
            }
            Text("Run `ollama pull moondream` once in Terminal to enable this. For higher-quality answers on Macs with more RAM, run `ollama pull llava` and switch the vision model here. Everything runs on this Mac through Ollama.")
                .font(.caption)
                .foregroundStyle(.secondary)
#endif
            if let image = assistant.screenImage,
               !assistant.screenText.localizedCaseInsensitiveContains("unavailable") {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                emptyState(screenState.label, detail: screenState == .permissionNeeded ? "Allow Screen Recording in System Settings before capturing." : "Capture the desktop when you want Jarvis to inspect it.", icon: screenState == .permissionNeeded ? "lock.shield" : "eye")
            }
            HStack {
                Label("Clipboard", systemImage: "doc.on.clipboard")
                    .font(.headline)
                Spacer()
                Button("Read clipboard") {
                    assistant.inspectClipboard()
                }
                .buttonStyle(JarvisSecondaryButtonStyle())
            }
            Text(assistant.clipboardText)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
            Text(assistant.screenText)
                .font(.body.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
            Spacer()
        }
        .padding(28)
    }

    private var memoryView: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionHeader("Memory", subtitle: "Facts you explicitly ask Jarvis to keep are stored locally.")
            contextCard(title: "Stored on this Mac", icon: "lock.fill") {
                Text("\(assistant.memoryCount) saved facts")
                    .font(.title2.bold())
                Text("Use the command composer: “remember that my favorite editor is …”")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if assistant.savedMemories.isEmpty {
                emptyState("Nothing saved yet", detail: "Jarvis only remembers something after you explicitly say “remember …”.", icon: "lock.open")
            } else {
                settingsGroup("Saved memories", icon: "bookmark.fill") {
                    ForEach(Array(assistant.savedMemories.enumerated()), id: \.offset) { index, memory in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(index + 1)")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                                .frame(width: 20, alignment: .leading)
                            Text(memory)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button {
                                assistant.forgetSavedMemory(memory)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Forget this saved memory")
                            .accessibilityLabel("Forget saved memory")
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            Spacer()
        }
        .padding(28)
    }

    private var notesView: some View {
        notesModeView
    }

    private var notesModeView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Spacer()
                    Button("New note", systemImage: "plus") {
                        showNewNoteEditor.toggle()
                    }
                    .buttonStyle(JarvisPrimaryButtonStyle())
                }
                Text("Notes are separate from saved memories: notes keep longer writing; memories are short facts Jarvis can recall.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search notes", text: $noteSearchText)
                        .jarvisInputStyle()
                }
                if showNewNoteEditor {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Note title (optional)", text: $newNoteTitle)
                            .jarvisInputStyle()
                        TextEditor(text: $newNoteContent)
                            .frame(minHeight: 90)
                            .padding(8)
                            .background(Color(nsColor: .controlBackgroundColor).opacity(0.72), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(JarvisDesign.ColorToken.border, lineWidth: 1))
                        HStack {
                            Button("Cancel") {
                                showNewNoteEditor = false
                                newNoteTitle = ""
                                newNoteContent = ""
                            }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                            Spacer()
                            Button("Save note", systemImage: "checkmark") {
                                let content = newNoteContent.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !content.isEmpty else { return }
                                assistant.addNote(content, title: newNoteTitle)
                                showNewNoteEditor = false
                                newNoteTitle = ""
                                newNoteContent = ""
                            }
                            .buttonStyle(JarvisPrimaryButtonStyle())
                        }
                    }
                    .padding(14)
                    .background(panelFill, in: RoundedRectangle(cornerRadius: 14))
                }
                let filteredNotes = assistant.notes.filter { note in noteSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || note.title.localizedCaseInsensitiveContains(noteSearchText) || note.content.localizedCaseInsensitiveContains(noteSearchText) }
                if filteredNotes.isEmpty {
                    emptyState("No matching notes", detail: assistant.notes.isEmpty ? "Create a note here or use the Command composer." : "Try a different search.", icon: "note.text")
                } else {
                    ForEach(filteredNotes) { note in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "note.text")
                                .foregroundStyle(.cyan)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(note.title)
                                    .font(.headline)
                                Text(note.content)
                                    .textSelection(.enabled)
                                Text(note.displayDate)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Delete") {
                                if let index = assistant.notes.firstIndex(where: { $0.id == note.id }) {
                                    assistant.removeNote(at: index)
                                }
                            }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                        }
                        .padding(13)
                        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(28)
        }
    }

    /*
    private var personalView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                sectionHeader("Personal", subtitle: "Private mood, journal, habit, and shopping tools stored on this Mac.")
                settingsGroup("Mood tracking", icon: "face.smiling") {
                    HStack {
                        TextField("How do you feel?", text: $moodText)
                            .jarvisInputStyle()
                        Button("Record") {
                            let value = moodText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !value.isEmpty else { return }
                            moodText = ""
                            assistant.recordMood(value)
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                    }
                    ForEach(assistant.moodEntries.prefix(5)) { entry in
                        Text("\(entry.mood) • \(entry.createdAt, style: .date)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                settingsGroup("Journal mode", icon: "book.closed") {
                    HStack(alignment: .bottom) {
                        TextEditor(text: $journalEntryText)
                            .frame(minHeight: 75)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.25)))
                        Button("Save entry") {
                            let value = journalEntryText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !value.isEmpty else { return }
                            journalEntryText = ""
                            assistant.addJournalEntry(value)
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                    }
                    ForEach(assistant.journalEntries.prefix(3)) { entry in
                        Text(entry.text)
                            .font(.caption)
                            .textSelection(.enabled)
                            .lineLimit(3)
                    }
                }
                settingsGroup("Habit tracker", icon: "checkmark.circle") {
                    HStack {
                        TextField("Example: Drink water", text: $habitText)
                            .jarvisInputStyle()
                        Button("Add habit") {
                            let value = habitText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !value.isEmpty else { return }
                            habitText = ""
                            assistant.addHabit(value)
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    ForEach(assistant.habits) { habit in
                        HStack {
                            Image(systemName: habit.completedToday ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(habit.completedToday ? .green : .secondary)
                            Text(habit.name)
                            Spacer()
                            if !habit.completedToday {
                                Button("Done") { assistant.completeHabit(habit.name) }
                                    .buttonStyle(JarvisSecondaryButtonStyle())
                                    .controlSize(.small)
                            }
                        }
                    }
                }
                settingsGroup("Shopping list", icon: "cart") {
                    HStack {
                        TextField("Add an item", text: $shoppingText)
                            .jarvisInputStyle()
                        Button("Add") {
                            let value = shoppingText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !value.isEmpty else { return }
                            shoppingText = ""
                            assistant.addShoppingItem(value)
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    ForEach(assistant.shoppingItems, id: \.self) { item in
                        HStack {
                            Text(item)
                            Spacer()
                            Button { assistant.removeShoppingItem(item) } label: {
                                Image(systemName: "xmark.circle")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(28)
        }
    }

    */

    private var studentView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                settingsInfoGroup("Academic integrity", icon: "checkmark.shield", subtitle: studentIntegritySubtitle, badge: assistant.academicIntegrityMode ? "Tutor" : "Review", rowID: "student-integrity") {
                    Toggle("Tutor-only mode", isOn: Binding(
                        get: { assistant.academicIntegrityMode },
                        set: { enabled in assistant.handle(enabled ? "academic integrity mode" : "turn off academic integrity mode") }
                    ))
                    Text(assistant.academicIntegrityMode ? "Hints, outlines, practice, explanations, and feedback are allowed; completed submissions are not generated." : "You can still ask for tutoring, but keep your own work and school rules in control.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                settingsInfoGroup("Assignments and deadlines", icon: "calendar.badge.exclamationmark", subtitle: studentAssignmentsSubtitle, badge: assistant.studentAssignments.isEmpty ? "Empty" : "Saved", rowID: "student-assignments") {
                    TextField("Course: Assignment name", text: $studentAssignmentText)
                        .jarvisInputStyle()
                        .onSubmit { addStudentAssignment() }
                    Button("Add assignment", systemImage: "plus") { addStudentAssignment() }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                    if assistant.studentAssignments.isEmpty {
                        Text("No assignments saved yet. Example: “BIO 101: Lab report”.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(assistant.studentAssignments.filter { !$0.isComplete }.prefix(12)) { assignment in
                            HStack {
                                Text(assignment.course).font(.caption.weight(.semibold)).foregroundStyle(.cyan)
                                Text(assignment.title).font(.caption)
                                Spacer()
                            }
                        }
                    }
                }
                settingsInfoGroup("Study actions", icon: "graduationcap", subtitle: "Study prompts, quizzes, grade calculations, and catch-up planning", badge: "Ready", rowID: "student-actions") {
                    HStack {
                        Button("What should I study?", systemImage: "lightbulb") { assistant.handle("what should I study right now") }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Catch-up plan", systemImage: "arrow.triangle.2.circlepath") { assistant.handle("make a catch up plan") }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    Text("Commands include “quiz me on …”, “study …”, “calculate grade average …”, and “grade needed current target completedWeight remainingWeight”.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                contextCard(title: "Study snapshot", icon: "graduationcap") {
                    let openCount = assistant.studentAssignments.filter { !$0.isComplete }.count
                    Text("\(openCount) open assignments · \(assistant.studentCourses.count) courses")
                        .font(.subheadline.weight(.semibold))
                    Text("Study mode keeps academic-integrity guidance visible while you plan and practice.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(28)
        }
    }

    private func addStudentAssignment() {
        let value = studentAssignmentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        studentAssignmentText = ""
        assistant.handle("add assignment \(value)")
    }

    private var toolsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {

                toolSubgroup("Find and organize", detail: "Search files and safely clean local folders.", icon: "folder.badge.gearshape")
                if !assistant.isToolHidden("File search") {
                settingsGroup("File search", icon: "doc.text.magnifyingglass") {
                    Text("Search file and folder names inside your home folder. Jarvis does not read file contents unless you explicitly choose a document to summarize.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        TextField("Example: résumé.pdf", text: $fileSearchText)
                            .jarvisInputStyle()
                            .onSubmit { assistant.searchFiles(fileSearchText) }
                        Button("Search", systemImage: "magnifyingglass") {
                            assistant.searchFiles(fileSearchText)
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                    }
                    Text(assistant.fileSearchStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    ForEach(assistant.fileSearchResults.prefix(12)) { result in
                        Text(result.url.path)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .lineLimit(1)
                    }
                }

                }
                toolSubgroup("Plan and focus", detail: "Briefings, tasks, reminders, and focus sessions.", icon: "calendar.badge.clock")
                if !assistant.isToolHidden("Daily planner and focus") {
                settingsGroup("Daily planner and focus", icon: "calendar.badge.clock") {
                    HStack(spacing: 10) {
                        Button("Daily briefing", systemImage: "sun.max") {
                            assistant.handle("daily briefing")
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        Button(assistant.focusModeEnabled ? "Stop focus" : "Start Pomodoro", systemImage: assistant.focusModeEnabled ? "stop.fill" : "timer") {
                            if assistant.focusModeEnabled {
                                assistant.stopPomodoro()
                            } else {
                                assistant.startPomodoro()
                            }
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                    }
                    Text(assistant.focusModeEnabled ? "\(assistant.pomodoroSecondsRemaining / 60):\(String(format: "%02d", assistant.pomodoroSecondsRemaining % 60)) remaining • \(assistant.pomodoroStatus)" : assistant.pomodoroStatus)
                        .font(.caption)
                        .foregroundStyle(assistant.focusModeEnabled ? .cyan : .secondary)
                        .scaleEffect(assistant.focusModeEnabled && !reduceMotion ? 1.02 : 1.0)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: assistant.focusModeEnabled)
                    Text("Commands: “daily briefing”, “plan my day”, “start pomodoro”, “stop pomodoro”, or “emergency stop”.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                }
                if !assistant.isToolHidden("Clean up Downloads safely") {
                settingsGroup("Clean up Downloads safely", icon: "sparkles.rectangle.stack") {
                    Text("Find common installers, archives, incomplete downloads, and temporary files. Jarvis only scans the folder and waits for your approval before moving selected items to Trash.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button("Scan Downloads", systemImage: "magnifyingglass") {
                            assistant.scanDownloads()
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                        Button("Choose folder", systemImage: "folder") {
                            assistant.chooseCleanupFolder()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    Text(assistant.cleanupFolder.isEmpty ? assistant.cleanupStatus : "\(assistant.cleanupStatus)  •  \(assistant.cleanupFolder)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if !assistant.cleanupCandidates.isEmpty {
                        HStack {
                            Button("Select all") { assistant.selectAllCleanupCandidates() }
                                .buttonStyle(JarvisSecondaryButtonStyle())
                                .controlSize(.small)
                            Button("Clear selection") { assistant.clearCleanupSelection() }
                                .buttonStyle(JarvisSecondaryButtonStyle())
                                .controlSize(.small)
                            Spacer()
                            Text("\(assistant.cleanupSelectedPaths.count) selected")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(assistant.cleanupCandidates) { candidate in
                            Button {
                                assistant.toggleCleanupCandidate(candidate)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: assistant.cleanupSelectedPaths.contains(candidate.url.path) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(assistant.cleanupSelectedPaths.contains(candidate.url.path) ? .cyan : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(candidate.name)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        Text("\(candidate.reason) • \(candidate.sizeLabel)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        Button("Move selected to Trash", systemImage: "trash") {
                            assistant.proposeCleanup()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        .tint(.orange)
                        .disabled(assistant.cleanupSelectedPaths.isEmpty)
                    }
                }

                }
                toolSubgroup("Create and edit", detail: "Work with documents, code, video, and summaries.", icon: "wand.and.stars")
                if !assistant.isToolHidden("Documents and code") {
                settingsGroup("Documents and code", icon: "doc.badge.gearshape") {
                    Text("Jarvis can rewrite or refactor a local text/code file. It shows a preview summary, creates a backup, and waits for approval before saving.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        TextField("What should change?", text: $editInstruction)
                            .jarvisInputStyle()
                        Button("Choose file", systemImage: "pencil") {
                            assistant.prepareTextEdit(instruction: editInstruction)
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                        .disabled(editInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Button("Improve code", systemImage: "chevron.left.forwardslash.chevron.right") {
                        assistant.prepareTextEdit(instruction: "Improve readability and explain any important changes in the preview.")
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                    Text(assistant.editStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                }
                if !assistant.isToolHidden("Video editor") {
                settingsGroup("Video editor", icon: "film") {
                    Text("Jarvis can safely trim, join, resize, or extract audio from local videos. It always asks for approval and exports a new copy without overwriting your original.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Button("Trim video", systemImage: "scissors") {
                            assistant.handle("trim video")
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                        .foregroundStyle(.white)
                        Button("Join videos", systemImage: "rectangle.stack.badge.plus") {
                            assistant.handle("join videos")
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Extract audio", systemImage: "waveform") {
                            assistant.handle("extract audio from video")
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    HStack(spacing: 8) {
                        Button("Resize 720p", systemImage: "arrow.down.right.and.arrow.up.left") {
                            assistant.handle("resize video 720")
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Ask Jarvis for an edit plan", systemImage: "sparkles") {
                            assistant.handle("Can you help me edit a video?")
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    Text("For trimming, use a command like: “trim video 10 42”. The numbers are start and end seconds.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                }
                if !assistant.isToolHidden("Document summarizer") {
                settingsGroup("Document summarizer", icon: "doc.text.magnifyingglass") {
                    Text("Choose a text, Markdown, RTF, JSON, CSV, or PDF file. Jarvis reads it locally and summarizes it with Ollama when available.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Choose document", systemImage: "doc.badge.plus") {
                            assistant.chooseDocument()
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                        .foregroundStyle(.white)
                        Spacer()
                        Text(assistant.documentName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text(assistant.documentStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if !assistant.documentSummary.isEmpty {
                        Text(assistant.documentSummary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                    }
                }

                }
                if !assistant.isToolHidden("Local task list") {
                settingsGroup("Local task list", icon: "checklist") {
                    Text("Keep a small private task list. Tasks are saved locally and are never sent anywhere.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        TextField("Add a task…", text: $taskText)
                            .jarvisInputStyle()
                            .onSubmit { addTask() }
                        Button("Add", systemImage: "plus") { addTask() }
                            .buttonStyle(JarvisPrimaryButtonStyle())
                            .disabled(taskText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if assistant.tasks.isEmpty {
                        Text("No tasks yet. Try “remind me to submit my project”.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(assistant.tasks.enumerated()), id: \.element.id) { index, task in
                            HStack(spacing: 10) {
                                Button {
                                    assistant.completeTask(at: index)
                                } label: {
                                    Image(systemName: task.isComplete ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(task.isComplete ? .green : .secondary)
                                }
                                .buttonStyle(.plain)
                                Text(task.title)
                                    .strikethrough(task.isComplete)
                                    .foregroundStyle(task.isComplete ? .secondary : .primary)
                                Spacer()
                                Button {
                                    assistant.removeTask(at: index)
                                } label: {
                                    Image(systemName: "xmark")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Button("Clear completed", systemImage: "checkmark.circle") {
                            assistant.clearCompletedTasks()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                }
                }
                toolSubgroup("Writing and presentations", detail: "Improve writing and build editable presentation drafts.", icon: "text.badge.star")
                if !assistant.isToolHidden("Humanizer") {
                settingsGroup("Humanizer", icon: "person.crop.circle.badge.checkmark") {
                    Text("Make writing warmer and more natural without sending it anywhere. Review the result before copying it into a message or document.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $humanizeText)
                        .font(.body)
                        .frame(minHeight: 105)
                        .padding(7)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.25)))
                    HStack {
                        Button("Humanize locally", systemImage: "wand.and.stars") {
                            assistant.humanize(humanizeText)
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                        .disabled(humanizeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Spacer()
                        Button("Copy result", systemImage: "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(assistant.humanizerOutput, forType: .string)
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        .disabled(assistant.humanizerOutput.isEmpty)
                    }
                    Text(assistant.humanizerStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if !assistant.humanizerOutput.isEmpty {
                        Text(assistant.humanizerOutput)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                    }
                }

                }
                if !assistant.isToolHidden("Presentation starter") {
                settingsGroup("Presentation starter", icon: "rectangle.3.group") {
                    Text("Turn a topic into a structured, editable slide outline. This creates content only; it does not control Keynote or publish anything.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        TextField("Example: How solar energy works", text: $slideTopic)
                            .jarvisInputStyle()
                        Button("Create draft", systemImage: "wand.and.stars") {
                            assistant.createSlides(topic: slideTopic)
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                        .disabled(slideTopic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    HStack {
                        Text(assistant.slideStatus)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Export Markdown", systemImage: "square.and.arrow.down") {
                            assistant.exportSlides()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        .disabled(assistant.slideDraft.isEmpty)
                    }
                    if !assistant.slideDraft.isEmpty {
                        TextEditor(text: Binding(
                            get: { assistant.slideDraft },
                            set: { assistant.slideDraft = $0 }
                        ))
                        .font(.body.monospaced())
                        .frame(minHeight: 240)
                        .padding(7)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.25)))
                    }
                }
                }
                toolSubgroup("Tool controls", detail: "Choose what appears here and request ideas for future tools.", icon: "slider.horizontal.3")
                settingsGroup("Manage tool visibility", icon: "eye") {
                    Text("Hide tool groups from this tab without deleting their command routes. You can show them again later.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(["File search", "Daily planner and focus", "Clean up Downloads safely", "Documents and code", "Video editor", "Document summarizer", "Local task list", "Humanizer", "Presentation starter"], id: \.self) { name in
                        Toggle(name, isOn: Binding(
                            get: { !assistant.isToolHidden(name) },
                            set: { assistant.setToolHidden(!$0, name: name) }
                        )).toggleStyle(.switch)
                    }
                    Divider()
                    Text("Request a new tool")
                        .font(.subheadline.weight(.semibold))
                    Text("Jarvis can research the idea and propose a safe design. It will not install code or rewrite itself automatically.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    HStack {
                        TextField("Example: organize my music library", text: $editInstruction)
                            .jarvisInputStyle()
                        Button("Research tool", systemImage: "magnifyingglass") {
                            assistant.requestToolIdea(editInstruction)
                            editInstruction = ""
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                        .disabled(editInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Text(assistant.toolRequestStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    ForEach(assistant.customToolIdeas, id: \.self) { idea in
                        HStack {
                            Text(idea)
                                .font(.caption)
                            Spacer()
                            Button("Remove") { assistant.removeCustomToolIdea(idea) }
                                .buttonStyle(JarvisSecondaryButtonStyle())
                                .controlSize(.small)
                        }
                    }
                    Text("You can also say in Command: “add tool …”, “research tool …”, “hide tool Video editor”, or “show tool Video editor”.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(28)
        }
    }

    private func toggleMiniChatWindow() {
        if let window = NSApp.windows.first(where: { $0.title == "Jarvis Mini Chat" }) {
            if window.isMiniaturized || !window.isVisible {
                window.deminiaturize(nil)
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            } else {
                window.miniaturize(nil)
            }
        } else {
            openWindow(id: "mini-chat")
        }
    }

    private func addTask() {
        let value = taskText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        taskText = ""
        assistant.addTask(value)
    }

    private var permissionCount: Int {
        var count = 0
        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { count += 1 }
        if SFSpeechRecognizer.authorizationStatus() == .authorized { count += 1 }
        if CGPreflightScreenCaptureAccess() { count += 1 }
        if AXIsProcessTrusted() { count += 1 }
        return count
    }

    private var diagnosticsSubtitle: String {
        "Local processing on · telemetry not collected · \(permissionCount)/4 permissions"
    }

    private var diagnosticsBadge: String {
        permissionCount == 4 ? "Ready" : "Review"
    }

    private var actionLogSubtitle: String {
        let latest = assistant.actionLog.first?.displayDate ?? "never"
        return "\(assistant.recentCommands.count) commands · \(assistant.actionLog.count) actions · last action \(latest)"
    }

    private var recentCommandsSubtitle: String {
        guard let latest = assistant.recentCommands.first else {
            return "Weekly count is not tracked · last command: none"
        }
        return "Weekly count is not tracked · last command: \(latest)"
    }

    private var activeActionCount: Int {
        [assistant.pendingAction != nil, assistant.isThinking, assistant.isTalking, assistant.isCapturingScreen]
            .filter { $0 }
            .count
    }

    private var emergencyStopSubtitle: String {
        "\(activeActionCount) active action(s) · stop is ready"
    }

    private var emergencyStopBadge: String {
        activeActionCount == 0 ? "Ready" : "Active"
    }

    private func settingsSectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .tracking(1.5)
            .foregroundStyle(.secondary)
            .padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func settingsInfoGroup<Content: View>(
        _ title: String,
        icon: String,
        subtitle: String,
        badge: String,
        rowID: String,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        let isExpanded = expandedSettingsRow == rowID
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    expandedSettingsRow = isExpanded ? nil : rowID
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(title == "Emergency stop" ? .red : accentColor)
                        .frame(width: 28, height: 28)
                        .background((title == "Emergency stop" ? Color.red : accentColor).opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .frame(width: 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .minimumScaleFactor(0.78)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(badge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(title == "Emergency stop" && badge == "Active" ? .orange : badge == "Ready" || badge == "Local" || badge == "Logged" || badge == "Saved" ? .green : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.08), in: Capsule())
                        .fixedSize()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 44, alignment: .center)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isExpanded)
                }
                .frame(height: 68)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(subtitle)
            .accessibilityLabel("\(title), \(subtitle), \(badge)")
            .accessibilityHint(isExpanded ? "Collapse section" : "Expand section")

            if isExpanded {
                VStack(alignment: .leading, spacing: 14) {
                    content()
                }
                .padding(.top, 12)
                .padding(.bottom, 4)
                .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 0)
        .frame(maxWidth: 760, minHeight: 68, alignment: .leading)
        .background(panelFill, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.12 : 0.05), radius: 10, y: 4)
    }

    private var studentIntegritySubtitle: String {
        assistant.academicIntegrityMode ? "Tutor-only mode is on · hints and feedback, not completed submissions" : "Tutor-only mode is off · review your school rules"
    }

    private var studentAssignmentsSubtitle: String {
        let open = assistant.studentAssignments.filter { !$0.isComplete }
        let nextDue = open.compactMap(\.dueDate).min().map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "no due date tracked"
        return "\(open.count) open · next due \(nextDue)"
    }

    private var settingsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                settingsInfoGroup("What Jarvis can do", icon: "questionmark.circle", subtitle: "\(FeatureCatalog.available.flatMap(\.features).count) tools available", badge: "Ready", rowID: "capabilities") {
                    Text("This catalog is kept in the app so you can see what is available now and what is still planned. Commands are examples; Jarvis also understands natural wording.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(FeatureCatalog.available) { category in
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 9) {
                                ForEach(category.features) { feature in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(feature.title)
                                            .font(.subheadline.weight(.medium))
                                        Text(feature.detail)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if let command = feature.command {
                                            Text("Try: \(command)")
                                                .font(.caption2.monospaced())
                                                .foregroundStyle(accentColor)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .padding(.top, 8)
                        } label: {
                            Label(category.title, systemImage: category.icon)
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    Divider()
                    DisclosureGroup("Planned, not available yet") {
                        VStack(alignment: .leading, spacing: 9) {
                            ForEach(FeatureCatalog.planned) { feature in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(feature.title)
                                        .font(.subheadline.weight(.medium))
                                    Text(feature.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                    .font(.subheadline.weight(.semibold))
                }
                settingsInfoGroup("Appearance", icon: "paintpalette", subtitle: "\(assistant.accentName) accent · \(assistant.backgroundStyleName) background", badge: "Active", rowID: "appearance") {
                    Picker("Accent color", selection: Binding(
                        get: { assistant.accentName },
                        set: { assistant.setAccent($0) }
                    )) {
                        ForEach(JarvisThemeCatalog.accentNames, id: \.self) { name in
                            HStack {
                                Circle()
                                    .fill(JarvisThemeCatalog.color(for: name))
                                    .frame(width: 10, height: 10)
                                Text(name)
                            }
                            .tag(name)
                        }
                    }
                    Picker("Background", selection: Binding(
                        get: { assistant.backgroundStyleName },
                        set: { assistant.setBackgroundStyle($0) }
                    )) {
                        ForEach(JarvisThemeCatalog.backgroundNames, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    Toggle("Glass surfaces", isOn: Binding(
                        get: { assistant.glassSurfacesEnabled },
                        set: { assistant.setGlassSurfaces($0) }
                    ))
                    Text("Glass uses macOS translucent materials for cards and panels. Picture backgrounds stay local to this Mac and are never uploaded.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Choose background picture…", systemImage: "photo") {
                            assistant.chooseBackgroundImage()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Reset appearance", systemImage: "arrow.counterclockwise") {
                            assistant.resetTheme()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                }
                settingsGroup("Menu-bar popover preview", icon: "menubar.arrow.up.rectangle") {
                    Text("Open a resizable preview of the exact compact popover layout. The real menu-bar version remains anchored by macOS below the Jarvis icon.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open popover preview", systemImage: "rectangle.inset.filled") {
                        openWindow(id: "menubar-preview")
                    }
                    .buttonStyle(JarvisPrimaryButtonStyle())
                    .accessibilityHint("Opens a local preview window for inspecting the menu-bar popover")
                    Button("Show / minimize mini chat", systemImage: "bubble.left.and.bubble.right") {
                        toggleMiniChatWindow()
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                    .accessibilityHint("Shows the compact chat window, or minimizes it if it is already visible")
                    Text("You can also resize the mini chat by dragging its corner.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                settingsInfoGroup("System health", icon: "gauge.with.dots.needle.67percent", subtitle: "\(assistant.systemHealth.availableLabel) available · \(assistant.systemHealth.thermalLabel)", badge: "Live", rowID: "system-health") {
                    HStack {
                        Circle()
                            .fill(healthColor)
                            .frame(width: 8, height: 8)
                        Text("\(assistant.systemHealth.availableLabel) RAM available")
                            .font(.subheadline)
                        Spacer()
                        Text(assistant.systemHealth.thermalLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(healthColor)
                    }
                    Text(assistant.systemHealth.guidance)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("RAM does not directly predict temperature. Jarvis uses conservative limits and the macOS thermal-pressure signal rather than promising that a specific amount of memory cannot overheat the machine.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Button("Refresh system health", systemImage: "arrow.clockwise") {
                        assistant.refreshSystemHealth()
                        assistant.refreshComputerStatus()
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                }
                settingsInfoGroup("Computer status", icon: "desktopcomputer", subtitle: "Wi-Fi \(assistant.computerStatus.wifiSpeed) · battery \(assistant.computerStatus.batteryEstimate)", badge: "Live", rowID: "computer-status") {
                    HStack {
                        Label("Wi-Fi", systemImage: "wifi")
                        Spacer()
                        Text(assistant.computerStatus.wifiSpeed)
                            .foregroundStyle(.secondary)
                    }
                    Text(assistant.computerStatus.wifiStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Label("Bluetooth", systemImage: "wave.3.right")
                        Spacer()
                        Text(assistant.computerStatus.bluetoothStatus)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Label("Battery", systemImage: "battery.75percent")
                        Spacer()
                        Text(assistant.computerStatus.batteryEstimate)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Label("Local user", systemImage: "person")
                        Spacer()
                        Text(assistant.computerStatus.activeUser)
                            .foregroundStyle(.secondary)
                    }
                    Text("Battery detail: \(assistant.computerStatus.batteryStatus)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if !assistant.computerStatus.topProcesses.isEmpty {
                        HStack {
                            Text("Top RAM users")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text("live • ranked")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(Array((showAllRAMUsers ? assistant.computerStatus.topProcesses : Array(assistant.computerStatus.topProcesses.prefix(3))).enumerated()), id: \.element.id) { index, process in
                            HStack(spacing: 8) {
                                Text("\(index + 1)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18, alignment: .trailing)
                                Image(systemName: "memorychip")
                                    .font(.caption)
                                    .foregroundStyle(index == 0 ? .orange : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(process.name)
                                        .lineLimit(1)
                                        .font(.subheadline.weight(index == 0 ? .semibold : .regular))
                                    Text("RAM \(process.memory) • CPU \(process.cpu)")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 3)
                        }
                        if assistant.computerStatus.topProcesses.count > 3 {
                            Button(showAllRAMUsers ? "Show less" : "Show more (\(assistant.computerStatus.topProcesses.count - 3))", systemImage: showAllRAMUsers ? "chevron.up" : "chevron.down") {
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                    showAllRAMUsers.toggle()
                                }
                            }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                            .controlSize(.small)
                        }
                    } else {
                        Text("No process RAM data is available yet. Refresh to try again.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("Say “computer status”, “what is using RAM”, or “what is using battery” for a summary. CPU activity is only a rough battery-drain indicator; macOS does not provide exact per-app battery use here. Process names show apps, not who is physically using the Mac.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Button("Refresh computer status", systemImage: "arrow.clockwise") {
                        assistant.refreshComputerStatus()
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                }
                settingsInfoGroup("Local model", icon: "cpu", subtitle: "\(assistant.selectedModel) · \(assistant.modelState.label)", badge: assistant.modelState.label, rowID: "local-model") {
                    Picker("Model", selection: Binding(
                        get: { assistant.selectedModel },
                        set: { assistant.selectModel($0) }
                    )) {
                        ForEach(assistant.availableModels, id: \.self) { model in
                            Text(model).tag(model)
                        }
                    }
                    Text("Choose any model installed in Ollama, or use a preset name. llama3.2 is the fast starting model; phi3.5 is a compact 3.8B-class option; qwen3:8b is stronger; qwen3:14b is the higher-quality option but uses substantially more memory.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Jarvis recommendation: \(assistant.recommendedOllamaModel.model)", systemImage: "wand.and.stars")
                            .font(.subheadline.weight(.semibold))
                        Text(assistant.recommendedOllamaModel.reason)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("The estimate uses Jarvis’s recent RAM samples, not a promise of temperature or speed. It updates while Jarvis is open.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        HStack {
                            Button(assistant.isInstallingOllamaModel ? "Downloading…" : "Download recommendation", systemImage: assistant.isInstallingOllamaModel ? "arrow.down.circle" : "arrow.down.circle.fill") {
                                assistant.installRecommendedOllamaModel()
                            }
                            .buttonStyle(JarvisPrimaryButtonStyle())
                            .disabled(assistant.isInstallingOllamaModel)
                            Text("Requires Ollama and your confirmation through this button.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        if assistant.isInstallingOllamaModel || assistant.ollamaInstallStatus != "No model download is running." {
                            Text(assistant.ollamaInstallStatus)
                                .font(.caption2.monospaced())
                                .foregroundStyle(assistant.isInstallingOllamaModel ? .orange : .secondary)
                                .lineLimit(3)
                        }
                    }
                    .padding(10)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    HStack {
                        Circle()
                            .fill(assistant.modelStatus.contains("ready") ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(modelState.label)

                            .font(.subheadline)
                        Spacer()
                        Button("Check again", systemImage: "arrow.clockwise") {
                            Task { await assistant.refreshModelStatus() }
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    Text("Ollama is optional. If it is unavailable, Jarvis keeps using its built-in local command fallback.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Divider()
                    HStack {
                        Text("Installed models")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button("Refresh", systemImage: "arrow.clockwise") {
                            Task { await assistant.refreshOllamaModels() }
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        .controlSize(.small)
                    }
                    if assistant.installedOllamaModels.isEmpty {
                        Text("No model list available. Start Ollama, then refresh.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(assistant.installedOllamaModels) { model in
                            HStack {
                                Image(systemName: assistant.runningOllamaModels.contains(model.name) ? "play.circle.fill" : "internaldrive")
                                    .foregroundStyle(assistant.runningOllamaModels.contains(model.name) ? .green : .secondary)
                                Text(model.name)
                                    .font(.caption.weight(.medium))
                                Spacer()
                                Text(assistant.runningOllamaModels.contains(model.name) ? "Running" : model.size)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Text("Model sizes come from Ollama’s local API. Running means the model is currently loaded; it does not mean Jarvis is actively generating.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                settingsInfoGroup("Ollama and AI tools", icon: "terminal", subtitle: assistant.runningOllamaModels.isEmpty ? "Ollama is not running" : "\(assistant.runningOllamaModels.count) model(s) running", badge: assistant.runningOllamaModels.isEmpty ? "Off" : "On", rowID: "ollama-tools") {
                    Text("Jarvis can use Ollama locally for chat. Optional coding agents remain separate tools and are never installed or launched silently.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Open Ollama", systemImage: "bubble.left.and.bubble.right") {
                            OllamaTools.openOllamaApp()
                        }
                        .buttonStyle(JarvisPrimaryButtonStyle())
                        Button("Download Ollama", systemImage: "arrow.down.circle") {
                            OllamaTools.openOllamaDownloadPage()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    Divider()
                    Text("Optional coding agents")
                        .font(.subheadline.weight(.semibold))
                    ForEach(Array((showAllCodingAgents ? OllamaTools.agents : Array(OllamaTools.agents.prefix(2))).enumerated()), id: \.element.id) { _, tool in
                        HStack(spacing: 8) {
                            Image(systemName: "terminal")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tool.name)
                                    .font(.caption.weight(.medium))
                                Text(tool.detail)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Copy command") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(tool.command, forType: .string)
                            }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                            .controlSize(.small)
                        }
                    }
                    if OllamaTools.agents.count > 2 {
                        Button(showAllCodingAgents ? "Show less" : "Show more examples (\(OllamaTools.agents.count - 2))", systemImage: showAllCodingAgents ? "chevron.up" : "chevron.down") {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                showAllCodingAgents.toggle()
                            }
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        .controlSize(.small)
                    }
                    Text("Copied commands are only placed on your clipboard. Review a tool’s permissions and install it from its official source before running it.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                settingsGroup("Lower memory pressure safely", icon: "memorychip") {
                    Text("Deleting files usually does not free RAM. These suggestions are based on the current process list, thermal pressure, and selected model.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(Array((showAllRAMAdvice ? assistant.ramRecommendations : Array(assistant.ramRecommendations.prefix(2)))) ) { recommendation in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(recommendation.title)
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Text(recommendation.priority)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(recommendation.priority == "High" ? .orange : .secondary)
                            }
                            Text(recommendation.detail)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if assistant.ramRecommendations.count > 2 {
                        Button(showAllRAMAdvice ? "Show less" : "Show more advice (\(assistant.ramRecommendations.count - 2))", systemImage: showAllRAMAdvice ? "chevron.up" : "chevron.down") {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                showAllRAMAdvice.toggle()
                            }
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        .controlSize(.small)
                    }
                    Button("Refresh RAM advice", systemImage: "arrow.clockwise") {
                        assistant.refreshSystemHealth()
                        assistant.refreshComputerStatus()
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                }
                settingsInfoGroup("Response & voice", icon: "text.bubble.and.waveform", subtitle: "\(assistant.voiceState.label) · \(assistant.voiceProfile)", badge: assistant.voiceState.label, rowID: "response-voice") {
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("Response mode", selection: Binding(
                            get: { assistant.responseMode },
                            set: { assistant.handle("mode \($0.lowercased())") }
                        )) {
                            ForEach(["Balanced", "Concise", "Detailed", "Formal", "Casual", "Coach", "Teacher", "Coding", "Motivational"], id: \.self) { mode in
                                Text(mode).tag(mode)
                            }
                        }
                        Text("You can also say “mode formal”, “mode coding”, or “mode concise”.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Divider()
                        #if DMG_BUILD || SWIFT_PACKAGE
                        Toggle("Speak responses", isOn: Binding(
                            get: { assistant.spokenRepliesEnabled },
                            set: { _ in assistant.toggleSpokenReplies() }
                        ))
                        #else
                        Toggle("Spoken replies", isOn: Binding(
                            get: { assistant.spokenRepliesEnabled },
                            set: { _ in assistant.toggleSpokenReplies() }
                        ))
                        #endif
                        #if DMG_BUILD || SWIFT_PACKAGE
                        GroupBox("Optional local Kokoro voice") {
                            VStack(alignment: .leading, spacing: 9) {
                                Toggle("Use local Kokoro ONNX", isOn: Binding(
                                    get: { assistant.useKokoroForSpeech },
                                    set: { assistant.setKokoroEnabled($0) }
                                ))
                                .disabled(!assistant.kokoroModelsInstalled || assistant.isCheckingKokoroModels || assistant.isDownloadingKokoro)
                                Text("Off by default. Install about \(KokoroTTSConfiguration.formattedDownloadSize) of optional model files only when you choose below. Speech synthesis then runs on this Mac; voice tests and clipboard speech continue to use the built-in macOS voice.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Picker("Kokoro voice", selection: Binding(
                                    get: { assistant.kokoroVoice },
                                    set: { assistant.setKokoroVoice($0) }
                                )) {
                                    ForEach(KokoroTTSConfiguration.voices) { voice in
                                        Text(voice.name).tag(voice.id)
                                    }
                                }
                                .disabled(!assistant.kokoroModelsInstalled || assistant.isCheckingKokoroModels || assistant.isDownloadingKokoro)
                                if assistant.isDownloadingKokoro {
                                    ProgressView(value: assistant.kokoroDownloadProgress)
                                    HStack {
                                        Text("\(Int(assistant.kokoroDownloadProgress * 100))%")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Button("Cancel download", systemImage: "xmark.circle") {
                                            assistant.cancelKokoroModelDownload()
                                        }
                                        .buttonStyle(JarvisSecondaryButtonStyle())
                                        .controlSize(.small)
                                    }
                                } else if assistant.isCheckingKokoroModels {
                                    ProgressView("Verifying installed models…")
                                } else {
                                    Button(
                                        assistant.kokoroModelsInstalled ? "Reverify installed models" : "Install optional models (\(KokoroTTSConfiguration.formattedDownloadSize))",
                                        systemImage: assistant.kokoroModelsInstalled ? "checkmark.shield" : "arrow.down.circle"
                                    ) {
                                        assistant.installKokoroModels()
                                    }
                                    .buttonStyle(JarvisSecondaryButtonStyle())
                                }
                                Text(assistant.kokoroConnectionStatus)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        #endif
                        Picker("Voice style", selection: Binding(
                            get: { assistant.voiceProfile },
                            set: { assistant.selectVoiceProfile($0) }
                        )) {
                            ForEach(assistant.voiceProfiles, id: \.self) { profile in
                                Text(profile).tag(profile)
                            }
                        }
                        if assistant.voiceProfile == "Custom System Voice", !assistant.availableVoices.isEmpty {
                            Picker("Installed voice", selection: Binding(
                                get: { assistant.selectedVoice },
                                set: { assistant.selectVoice($0) }
                            )) {
                                ForEach(assistant.availableVoices, id: \.self) { voice in
                                    Text(assistant.voiceLabel(voice)).tag(voice)
                                }
                            }
                        }
                        Text("Five profiles use installed macOS voices. The custom option uses a voice installed on this Mac.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        HStack {
                            Button("Test selected voice", systemImage: "play.circle") {
                                assistant.testVoiceOutput()
                            }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                            Button("Stop speaking", systemImage: "stop.circle") {
                                assistant.stopSpeaking()
                            }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                        }
                    }
                }
                #if DMG_BUILD
                settingsGroup("General", icon: "gearshape") {
                    LaunchAtLogin.Toggle("Launch at Login")
                }
                #endif
                settingsGroup("Permissions", icon: "lock.shield") {
                    Text("Jarvis only uses these permissions when you ask it to listen, inspect the screen, or control an app.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Request microphone and speech access", systemImage: "mic") {
                        assistant.enablePermissions()
                    }
                    .buttonStyle(JarvisPrimaryButtonStyle())
                    HStack {
                        Button("Screen Recording", action: assistant.openScreenRecordingSettings)
                            .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Accessibility", action: assistant.openAccessibilitySettings)
                            .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                }
                #if DMG_BUILD || SWIFT_PACKAGE
                settingsGroup("Dictation mode", icon: "keyboard.macbook") {
                    Text("Hold the global hotkey while speaking, then release to review the cleaned text before it types into the app you’re using. Speech recognition is on-device only; audio is never uploaded or saved. Accessibility is needed only to type into other apps. Off by default.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle("Enable dictation", isOn: Binding(
                        get: { assistant.dictationEnabled },
                        set: { assistant.setDictationEnabled($0) }
                    ))
                    .toggleStyle(.switch)
                    .disabled(!assistant.isSkillEnabled(.voice))
                    KeyboardShortcuts.Recorder("Dictation hotkey", name: .dictation) { shortcut in
                        assistant.dictationHotKeyDidChange(shortcut)
                    }
                    .disabled(!assistant.isSkillEnabled(.voice))
                    HStack {
                        Button("Microphone", action: assistant.openMicrophoneSettings)
                            .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Speech Recognition", action: assistant.openSpeechRecognitionSettings)
                            .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Accessibility", action: assistant.openAccessibilitySettings)
                            .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    Text(assistant.dictationStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Emergency Stop", systemImage: "stop.circle") {
                        assistant.emergencyStop()
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                }
                #endif
                settingsGroup("Conversation display", icon: "bubble.left.and.bubble.right") {
                    Toggle("Show full conversation history", isOn: $showConversationHistory)
                    Text(showConversationHistory ? "User commands and previous replies are visible." : "Compact mode hides your command transcript and keeps only the latest Jarvis replies visible. Jarvis still retains the current conversation internally for context.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                settingsGroup("Optional integrations", icon: "link") {
                    Toggle("Enable integrations globally", isOn: Binding(
                        get: { assistant.integrationsEnabled },
                        set: { assistant.setIntegrationsEnabled($0) }
                    ))
                    Text(assistant.integrationsEnabled ? "Integrations are enabled, but each provider still needs its own setup and authorization." : "Integrations are off. Jarvis will not contact Gmail, Calendar, Slack, Notion, Linear, or MCP servers.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(JarvisIntegration.all) { integration in
                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: integration.icon)
                                .foregroundStyle(assistant.integrationsEnabled ? accentColor : .secondary)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(integration.name)
                                    .font(.subheadline.weight(.medium))
                                Text(integration.detail)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text("Status: Not connected")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                            }
                            Spacer()
                            if integration.setupURL != nil {
                                Button("Setup") {
                                    assistant.openIntegrationSetup(integration)
                                }
                                .buttonStyle(JarvisSecondaryButtonStyle())
                                .controlSize(.small)
                                .disabled(!assistant.integrationsEnabled)
                            } else {
                                Text("Coming next")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Text("This is an optional connector hub. A provider is never treated as connected until its OAuth/API setup is completed. Sending, booking, editing, and deleting will require a separate approval preview.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                settingsGroup("Local tools", icon: "wrench.and.screwdriver") {
                    Text("These tools stay on this Mac. Enable a tool explicitly before Jarvis can prepare a preview for it; enabling never grants macOS permissions.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(assistant.toolRegistry.tools.filter { !$0.isExternal }) { tool in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: tool.id == "local.file-search" ? "magnifyingglass" : tool.id == "local.cleanup-preview" ? "trash" : tool.id == "local.tasks" ? "checklist" : "note.text")
                                .foregroundStyle(accentColor)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(tool.name)
                                    .font(.subheadline.weight(.medium))
                                Text(tool.detail)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(assistant.isLocalToolEnabled(tool.id) ? "Enabled • preview available" : "Disabled • no action available")
                                    .font(.caption2)
                                    .foregroundStyle(assistant.isLocalToolEnabled(tool.id) ? .green : .secondary)
                            }
                            Spacer(minLength: 8)
                            Toggle("", isOn: Binding(
                                get: { assistant.isLocalToolEnabled(tool.id) },
                                set: { assistant.setLocalToolEnabled($0, id: tool.id) }
                            ))
                            .labelsHidden()
                        }
                        if assistant.isLocalToolEnabled(tool.id) {
                            Button("Preview safe action") {
                                assistant.previewLocalTool(tool.id)
                            }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                        }
                    }
                    Text(assistant.toolRequestStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                CustomSkillsView()
                settingsGroup("Skills & integrations", icon: "puzzlepiece.extension") {
                    Text("Enable only the capabilities you want Jarvis to use. Disabling a skill blocks its route before any action or network request starts.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(JarvisSkill.allCases) { skill in
                        Toggle(isOn: Binding(
                            get: { assistant.isSkillEnabled(skill) },
                            set: { assistant.setSkillEnabled($0, for: skill) }
                        )) {
                            HStack(spacing: 8) {
                                Image(systemName: skill.icon)
                                    .foregroundStyle(accentColor)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(skill.rawValue)
                                        .font(.subheadline.weight(.medium))
                                    Text(skill.detail)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .toggleStyle(.switch)
                    }
                    Divider()
                    Label("Agent activity", systemImage: "list.bullet.rectangle")
                        .font(.subheadline.weight(.semibold))
                    if assistant.agentActivities.isEmpty {
                        Text("Long-running research and local work will appear here.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(assistant.agentActivities.prefix(8)) { activity in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: activity.state == .running ? "circle.dotted" : activity.state == .completed ? "checkmark.circle.fill" : "exclamationmark.circle")
                                    .foregroundStyle(activity.state == .completed ? .green : activity.state == .running ? .orange : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(activity.title)
                                        .font(.caption.weight(.medium))
                                    Text("\(activity.state.label) • \(activity.detail)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                    }
                    Text("Skills are local preferences. Integrations are not granted permission to send, book, edit, or delete anything without Jarvis’s existing approval step.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                settingsSectionLabel("PRIVACY")
                settingsInfoGroup("Diagnostics and privacy", icon: "stethoscope", subtitle: diagnosticsSubtitle, badge: diagnosticsBadge, rowID: "diagnostics") {
                    Text("Export a local health report containing system and permission status only. It does not include conversation, note, or clipboard contents.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Export diagnostic report", systemImage: "doc.text.magnifyingglass") {
                        assistant.exportDiagnostics()
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                    Button("What data did you use?", systemImage: "questionmark.circle") {
                        assistant.handle("what data did you use")
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                    Button("Explain your last action", systemImage: "info.circle") {
                        assistant.handle("explain your last action")
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                    Divider()
                    Text("Capability self-test")
                        .font(.subheadline.weight(.semibold))
                    Text(assistant.capabilityTestStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Run safe diagnostics", systemImage: "checkmark.shield") {
                            assistant.runCapabilitySelfTest()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Test Calculator route", systemImage: "calculator") {
                            assistant.testHarmlessAppOpening()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    ForEach(assistant.capabilityTestDetails, id: \.self) { detail in
                        Text(detail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Text("The Calculator test still requires your normal approval. Jarvis will not type, click, delete, or change files during diagnostics.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                settingsSectionLabel("ACTIVITY")
                settingsInfoGroup("Activity", icon: "clock.arrow.circlepath", subtitle: actionLogSubtitle, badge: assistant.actionLog.isEmpty && assistant.recentCommands.isEmpty ? "Empty" : "Logged", rowID: "activity") {
                    Picker("Activity filter", selection: $activityFilter) {
                        Text("Commands").tag("Commands")
                        Text("Actions").tag("Actions")
                    }
                    .pickerStyle(.segmented)
                    if activityFilter == "Commands" {
                        if assistant.recentCommands.isEmpty {
                            Text("Commands you send will appear here for quick reuse.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(assistant.recentCommands, id: \.self) { recent in
                                HStack {
                                    Image(systemName: "arrow.uturn.left")
                                        .foregroundStyle(.cyan)
                                    Text(recent)
                                        .lineLimit(1)
                                    Spacer()
                                }
                            }
                            Button("Clear recent commands", systemImage: "trash") {
                                assistant.clearRecentCommands()
                            }
                            .buttonStyle(JarvisSecondaryButtonStyle())
                        }
                    } else if assistant.actionLog.isEmpty {
                        Text("No actions logged yet.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(assistant.actionLog.prefix(12)) { entry in
                            HStack {
                                Text(entry.displayDate)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                Text(entry.summary)
                                    .font(.caption)
                                Spacer()
                            }
                        }
                    }
                }

                settingsSectionLabel("DATA")
                settingsInfoGroup("Backup and restore", icon: "externaldrive", subtitle: "Local JSON backup · import always previews first", badge: "Local", rowID: "backup") {
#if DMG_BUILD || SWIFT_PACKAGE
                    Text("Backups are written to a file you choose on this Mac. Import previews the contents and waits for your confirmation before replacing saved data.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle("Include clipboard history", isOn: $includeClipboardInBackup)
                        .toggleStyle(.switch)
                        .help("Clipboard history is excluded unless you explicitly enable this option.")
                    Text("Clipboard history is never included unless selected. Backup files can contain private conversations and notes; store them securely.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Export backup", systemImage: "square.and.arrow.up") {
                            assistant.exportData(includeClipboardHistory: includeClipboardInBackup)
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Import backup", systemImage: "square.and.arrow.down") {
                            assistant.importData()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
                    Text(assistant.backupStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
#else
                    Text("Export or restore your local Jarvis data as a JSON backup. Automatic backup history is not tracked by the current app state.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Export data", systemImage: "square.and.arrow.up") {
                            assistant.exportData()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                        Button("Import data", systemImage: "square.and.arrow.down") {
                            assistant.importData()
                        }
                        .buttonStyle(JarvisSecondaryButtonStyle())
                    }
#endif
                }
                settingsInfoGroup("Your data", icon: "externaldrive.badge.person.crop", subtitle: "Local app storage · \(assistant.memoryCount) memories · \(assistant.notes.count) notes", badge: "Local", rowID: "your-data") {
                    Text("Memories, lessons, tasks, notes, recent commands, and the local action log are stored in this Mac’s app data. The exact storage path is not exposed by the current app state.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Delete all saved Jarvis data", systemImage: "trash") {
                        showDeleteDataConfirmation = true
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                    .tint(.red)
                    .confirmationDialog("Delete all saved Jarvis data?", isPresented: $showDeleteDataConfirmation) {
                        Button("Delete all data", role: .destructive) {
                            assistant.clearAllData()
                        }
                    } message: {
                        Text("This removes local memories, lessons, tasks, notes, recent commands, and the action log. It does not remove files from your Mac.")
                    }
                }

                settingsSectionLabel("SAFETY")
                settingsInfoGroup("Emergency stop", icon: "stop.circle.fill", subtitle: emergencyStopSubtitle, badge: emergencyStopBadge, rowID: "emergency-stop") {
                    Text("Immediately stop voice input, spoken replies, pending computer actions, and focus timers.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Emergency stop", systemImage: "stop.circle.fill") {
                        assistant.emergencyStop()
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                    .tint(.red)
                }
                settingsInfoGroup("Safety", icon: "hand.raised", subtitle: "Approval is required before computer-control actions · release checks are not run", badge: "Review", rowID: "safety") {
                    Text("Jarvis refuses requests that could enable violence, weapons, hacking, theft, privacy invasion, evasion, or other illegal harm. It is not a lawyer, doctor, or financial adviser; verify important information with a qualified professional.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Computer-control actions always pause for your approval. Jarvis does not run arbitrary shell commands or silently send messages, delete files, or make purchases. Research shows public source notes, but sources can be incomplete or wrong.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Release checks: not run — the public-release workflow is not implemented in this build.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Button("Show welcome guide", systemImage: "sparkles") {
                        assistant.showWelcomeAgain()
                    }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 0)
            .padding(.bottom, 36)
        }
    }


    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        JarvisSurface(cornerRadius: JarvisDesign.Radius.large, padding: JarvisDesign.Spacing.md) {
            JarvisSectionHeader(title: title, subtitle: subtitle, systemName: sectionIcon(for: title))
        }
    }

    private func sectionIcon(for title: String) -> String {
        switch title {
        case "Vision": return "eye"
        case "Notes": return "note.text"
        case "Student": return "book.closed"
        case "Tools": return "wrench.and.screwdriver"
        case "Settings": return "slider.horizontal.3"
        default: return "sparkles"
        }
    }

    private func toolSubgroup(_ title: String, detail: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accentColor)
                .frame(width: 24, height: 24)
                .background(accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    private func settingsGroup<Content: View>(_ title: String, icon: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 14) {
                content()
            }
            .padding(.top, 12)
        } label: {
            Label(title, systemImage: icon)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .frame(maxWidth: 760, alignment: .leading)
        .background(panelFill, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .padding(1)
            }
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.16 : 0.07), radius: 12, y: 5)
        .accessibilityHint("Opens or hides this settings group")
    }

    private func emptyState(_ title: String, detail: String, icon: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30))
                .foregroundStyle(.cyan)
            Text(title).font(.headline)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 110)
        .background(panelFill, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct ConversationRow: View {
    let message: Message

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: message.role == .assistant ? "sparkles" : "person.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(message.role == .assistant ? .cyan : .secondary)
                .frame(width: 25, height: 25)
                .background(message.role == .assistant ? Color.cyan.opacity(0.12) : Color.white.opacity(0.08), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(message.role == .assistant ? "JARVIS" : "YOU")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Text(message.text)
                    .font(.body)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 20)
        }
        .padding(.vertical, 3)
        .animation(.easeOut(duration: 0.2), value: message.text)
    }
}

struct MessageBubbleList: View {
    let messages: [Message]

    var body: some View {
        if messages.isEmpty {
            Text("No memory activity in this conversation yet.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(messages) { message in
                    ConversationRow(message: message)
                }
            }
        }
    }
}
