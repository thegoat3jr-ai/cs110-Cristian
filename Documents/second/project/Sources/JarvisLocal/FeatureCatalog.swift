import Foundation

struct JarvisFeature: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let command: String?
}

struct JarvisFeatureCategory: Identifiable {
    let id = UUID()
    let title: String
    let icon: String
    let features: [JarvisFeature]
}

enum FeatureCatalog {
    /// DMG-only agent capabilities. The App Store build keeps its stricter,
    /// sandboxed feature list.
    private static var agentConversationFeatures: [JarvisFeature] {
        #if DMG_BUILD || SWIFT_PACKAGE
        return [
            JarvisFeature(title: "Agent memory workflows", detail: "Save multi-step local workflows and replay them across sessions; every step re-enters Jarvis’s normal approval checks.", command: "show workflows"),
            JarvisFeature(title: "Agent browser planner", detail: "Describe a browser task and get reviewable steps — opening or typing still requires explicit approval; nothing is automated silently.", command: "browse github.com, read the page")
        ]
        #else
        return []
        #endif
    }

    /// Clipboard history exists only in the DMG build; the App Store catalog
    /// must not advertise a feature it cannot provide.
    private static var clipboardFeatures: [JarvisFeature] {
        #if DMG_BUILD || SWIFT_PACKAGE
        return [
            JarvisFeature(title: "Clipboard history", detail: "Keep up to 100 recent text or image copies in a searchable local list, pin favorites to the top, and clear unpinned items anytime. Opt-in capture stays on this Mac and is never sent to the AI automatically.", command: nil)
        ]
        #else
        return []
        #endif
    }

    /// Dictation exists only in the DMG build; the App Store catalog must not
    /// advertise a feature it cannot provide.
    private static var dictationFeatures: [JarvisFeature] {
        #if DMG_BUILD || SWIFT_PACKAGE
        return [
            JarvisFeature(title: "Dictation mode", detail: "Hold a global hotkey while speaking, then release to preview and type the cleaned text into the active app. On-device recognition only — audio never leaves this Mac.", command: "start dictation")
        ]
        #else
        return []
        #endif
    }

    /// Screen region vision exists only in the DMG build; the App Store
    /// catalog must not advertise a feature it cannot provide.
    private static var screenVisionFeatures: [JarvisFeature] {
        #if DMG_BUILD || SWIFT_PACKAGE
        return [
            JarvisFeature(title: "Screen region vision", detail: "Drag to select a screen region and ask about it — by voice or in the Command box: “ask about this region what does this error say”. The image goes only to a local Ollama vision model (moondream by default, llava optional), stays in memory for the current session, and Jarvis remains read-only.", command: "ask about this region what is shown here?")
        ]
        #else
        return []
        #endif
    }

    static let available: [JarvisFeatureCategory] = [
        JarvisFeatureCategory(title: "Conversation and AI", icon: "sparkles", features: [
            JarvisFeature(title: "Local chat", detail: "Ask questions and keep the current conversation locally.", command: nil),
            JarvisFeature(title: "Offline fallback", detail: "Built-in commands continue working when Ollama is unavailable.", command: nil),
            JarvisFeature(title: "Command-based public research", detail: "Search approved public sources when you ask Jarvis in the Command box.", command: "research quantum computing"),
            JarvisFeature(title: "Response modes", detail: "Balanced, concise, detailed, formal, casual, coach, teacher, coding, and motivational styles.", command: "mode concise"),
            JarvisFeature(title: "Greetings and typo tolerance", detail: "Understands common casual phrases and spelling mistakes.", command: "hello"),
            JarvisFeature(title: "Ollama and AI tools panel", detail: "Open Ollama, review local-model choices, and copy commands for optional coding agents without installing or launching them silently.", command: nil),
            JarvisFeature(title: "Skills and integrations", detail: "Enable or disable voice, screen context, approved computer control, research, editing, and Ollama routes locally.", command: nil),
            JarvisFeature(title: "Agent activity history", detail: "Review the status and result of longer local research tasks without hiding what Jarvis is doing.", command: nil),
            JarvisFeature(title: "Optional integrations hub", detail: "Enable the global integrations switch and open setup for Gmail, Calendar, Slack, Notion, Linear, or MCP. Providers remain disconnected until separately authorized.", command: nil)
            ] + agentConversationFeatures),
        JarvisFeatureCategory(title: "Productivity", icon: "checklist", features: [
            JarvisFeature(title: "Tasks and reminders", detail: "Create and manage a private local task list.", command: "remind me to study"),
            JarvisFeature(title: "Task planning", detail: "Prioritize tasks, estimate work, break projects into steps, and create roadmaps.", command: "break project into steps"),
            JarvisFeature(title: "Focus timer", detail: "Run a local Pomodoro focus session.", command: "start pomodoro"),
            JarvisFeature(title: "Daily and weekly summaries", detail: "Catch up on conversations and review progress.", command: "weekly progress report"),
            JarvisFeature(title: "Brain dump", detail: "Organize unstructured ideas into themes and next actions.", command: "brain dump")
            ] + clipboardFeatures),
        JarvisFeatureCategory(title: "Notes and memory", icon: "note.text", features: [
            JarvisFeature(title: "Local notes", detail: "Create, list, search, and delete notes saved on this Mac.", command: "note buy groceries"),
            JarvisFeature(title: "Explicit learning", detail: "Teach Jarvis facts or preferences only when you explicitly ask it to remember or learn.", command: "remember my favorite color is blue"),
            JarvisFeature(title: "Conversation transforms", detail: "Turn conversations or notes into tasks, quizzes, flashcards, and presentations.", command: "turn notes into flashcards"),
            JarvisFeature(title: "Backup and restore", detail: "Export or import local Jarvis data as JSON.", command: nil)
        ]),
        JarvisFeatureCategory(title: "Student tools", icon: "book.closed", features: [
            JarvisFeature(title: "Academic-integrity mode", detail: "Tutoring, hints, outlines, practice, and feedback instead of impersonating a student submission.", command: "academic integrity mode"),
            JarvisFeature(title: "Assignments", detail: "Track assignments by course and view student deadlines.", command: "add assignment BIO 101: lab report"),
            JarvisFeature(title: "Grade calculations", detail: "Calculate averages and estimate the score needed for a target grade.", command: "calculate grade average 84 91 78"),
            JarvisFeature(title: "Study support", detail: "Create study sessions, quizzes, explanations, and catch-up plans.", command: "what should I study right now?")
        ]),
        JarvisFeatureCategory(title: "Screen and Mac control", icon: "cursorarrow.click", features: [
            JarvisFeature(title: "Screen understanding", detail: "Capture the screen locally, read visible text, and identify the foreground app when permissions allow.", command: "what is on my screen?"),
            JarvisFeature(title: "Mouse and keyboard", detail: "Move, click/touch, drag, type, and press supported keys after an approval prompt.", command: "drag 400 300 to 900 600"),
            JarvisFeature(title: "App and website opening", detail: "Prepare an app launch or safe web URL action for approval.", command: "open Safari"),
            JarvisFeature(title: "Computer status", detail: "Show RAM, thermal pressure, battery estimate, Wi-Fi, Bluetooth, current user, and top resource processes.", command: "computer status"),
            JarvisFeature(title: "Ambient awareness", detail: "Refresh local screen context periodically without taking actions automatically.", command: "ambient awareness")
            ] + screenVisionFeatures),
        JarvisFeatureCategory(title: "Files and editing", icon: "pencil.and.outline", features: [
            JarvisFeature(title: "Text and code editing", detail: "Prepare a rewrite or refactor, show a preview summary, create a backup, and wait for approval.", command: "improve this code"),
            JarvisFeature(title: "Video editing", detail: "Trim, join, resize, or extract audio from local videos and export a new copy.", command: "trim video 10 42"),
            JarvisFeature(title: "File search", detail: "Search your home folder by file name without changing files.", command: "find file project"),
            JarvisFeature(title: "Safe cleanup review", detail: "Scan a selected folder for reviewable clutter; nothing is deleted automatically.", command: nil),
            JarvisFeature(title: "Document summaries", detail: "Read supported text, Markdown, RTF, JSON, CSV, and PDF files locally.", command: nil)
        ]),
        JarvisFeatureCategory(title: "Voice and accessibility", icon: "waveform", features: [
            JarvisFeature(title: "Voice input", detail: "Use macOS speech recognition with microphone permission.", command: nil),
            JarvisFeature(title: "Natural system voices", detail: "Choose installed macOS voices and remember your selection.", command: nil),
            JarvisFeature(title: "Spoken replies", detail: "Read Jarvis responses or clipboard text aloud.", command: "read clipboard aloud"),
            JarvisFeature(title: "Reduced motion and accessibility", detail: "Respect macOS appearance, keyboard, accessibility, and reduced-motion settings.", command: nil)
            ] + dictationFeatures),
        JarvisFeatureCategory(title: "Privacy and safety", icon: "lock.shield", features: [
            JarvisFeature(title: "Local-first storage", detail: "Notes, tasks, memories, student data, and conversations are stored locally.", command: nil),
            JarvisFeature(title: "Approval prompts", detail: "Risky computer, file, and media actions require explicit approval.", command: nil),
            JarvisFeature(title: "Emergency stop", detail: "Stop voice, speech, pending actions, and focus mode.", command: "emergency stop"),
            JarvisFeature(title: "Diagnostics", detail: "Export a local health report without conversation or clipboard contents.", command: nil),
            JarvisFeature(title: "Data controls", detail: "Export, import, or delete local Jarvis data.", command: nil)
        ]),
        JarvisFeatureCategory(title: "Appearance", icon: "paintpalette", features: [
            JarvisFeature(title: "Custom accent colors", detail: "Choose Cyan, Blue, Purple, Green, Orange, or Pink.", command: nil),
            JarvisFeature(title: "Background styles", detail: "Aurora, Midnight, Sunset, Plain, or a local picture.", command: nil),
            JarvisFeature(title: "Glass surfaces", detail: "Turn translucent macOS-style surfaces on or off.", command: nil),
            JarvisFeature(title: "Menu-bar popover", detail: "Use the compact Jarvis menu-bar assistant and full command center.", command: nil)
        ])
    ]

    static let planned: [JarvisFeature] = [
        JarvisFeature(title: "Semantic screen controls", detail: "Say “click the Export button” or “move this file to that folder” without coordinates.", command: nil),
        JarvisFeature(title: "Photo editing", detail: "Crop, resize, compress, and convert images with previews.", command: nil),
        JarvisFeature(title: "Advanced audio and video", detail: "Captions, music placement, timeline previews, and automatic edit suggestions.", command: nil),
        JarvisFeature(title: "Calendar, email, and notifications", detail: "Requires separate account integrations and permission design.", command: nil),
        JarvisFeature(title: "Encrypted vault and multi-user access", detail: "Requires a dedicated security and authentication layer.", command: nil),
        JarvisFeature(title: "Plugins and custom skills", detail: "Requires sandboxing, signing, permission previews, and an update system.", command: nil),
        JarvisFeature(title: "Mobile and multi-device versions", detail: "Not part of the current macOS app.", command: nil)
    ]
}
