# Jarvis Local

Jarvis Local is an offline-first macOS assistant foundation built with SwiftUI.

## Public release plan

The planned commercial release is a **$29.99 one-time purchase**: a standard Mac App Store edition plus a direct-download Pro edition for advanced local computer-control features. The payment target is Lemon Squeezy with signed license entitlements, Keychain storage, offline grace handling, and optional launch discounts. See [RELEASE_READINESS.md](RELEASE_READINESS.md) for the complete payment, privacy, signing, notarization, App Store, and manual-test checklist. Production payment credentials and store identifiers are intentionally not included in this repository.
 It combines local screen context, macOS speech recognition, optional local Ollama intelligence, persistent local memory, spoken replies, and approval-gated computer actions.

## The redesigned workspace

The app now uses a native command-console layout rather than a dense status dashboard:

- **Overview home** — a polished launch dashboard with local-model, screen, voice, and system-headroom health cards; quick-start actions; task progress; and privacy status.
- **Vision** — capture the desktop, review the local screenshot, OCR text, foreground app, and Accessibility context.
- **Memory** — review facts that you explicitly asked Jarvis to store and clear them later.
- **Conversation continuity** — the most recent local conversation is saved on this Mac and restored after restarting; New session clears it.
- **Notes** — create, list, and delete private local notes by voice or text.
- **Personal** — mood tracking, journal entries, habits, and shopping lists, all stored locally.
- **Learning** — teach reusable facts, preferences, and rules explicitly; review or forget them later.
- **Settings** — configure spoken replies, installed macOS voices, permissions, recent commands, RAM headroom, and thermal pressure.
- **First launch guide** — a clear welcome panel explains voice, vision, privacy, and approval before you start.
- **Live context rail** — keeps the current desktop snapshot, foreground app, ambient mode, and memory count visible without taking over the conversation.
- **Menu-bar quick actions** — use the sparkles icon for a compact command field, screen check, clipboard reading, or reopening the full command center.
- **Clipboard context** — explicitly ask Jarvis to read copied text; it is displayed locally and included in the next broader answer.
- **Tools workspace** — safe Downloads/folder cleanup review, local file-name search, daily briefing/planning, Pomodoro focus sessions, a local humanizer, and a presentation-outline generator.
- **Safe cleanup review** — scans only the folder you choose for common installers, archives, incomplete downloads, and temporary files. Nothing is deleted automatically; selected items move to the macOS Trash only after approval.
- **Humanizer** — rewrites pasted text locally through Ollama when available, with a transparent fallback and a copy button.
- **Document summarizer** — open a text, Markdown, RTF, JSON, CSV, or PDF file and get a local summary with key points and action items.
- **Private task list** — add, complete, remove, and review tasks locally with commands such as “remind me to submit my project”. Reminder requests currently create local tasks; native timed notifications are not yet enabled.
- **Data controls and action log** — review recent prepared/approved/cancelled tool actions, export/import JSON backups, and delete saved Jarvis data from Settings.
- **Emergency stop** — immediately stop voice input, speech, pending computer actions, and focus timers.

The interaction model follows macOS design guidance: the sidebar navigates top-level areas, the main workspace emphasizes the primary task, frequent controls stay near the task, and approval is a focused interruption rather than a hidden action.

## Voice behavior

For dependable commands, use the primary **Record command** button:

1. Click the microphone button in the composer.
2. Speak one complete request.
3. Click the red stop button labeled **Finish command**.
4. Jarvis transcribes and processes that single request.

This deliberate turn-taking model is more reliable than an always-open microphone and makes it obvious when Jarvis is listening. The older continuous Voice mode remains available in the backend for experimentation, but it is not the primary control in the redesigned workspace.

Spoken replies are **off by default**. In **Settings**, choose an installed macOS system voice, test it, and enable spoken replies only if you like the result. The exact voice from a film cannot be copied; the app uses voices installed by macOS.

## Capabilities

- Local screen capture with Vision OCR.
- Foreground application and Accessibility metadata, including browser window/tab labels when macOS exposes them.
- Optional ambient mode that refreshes context every 12 seconds but never takes action automatically.
- Local memory for up to 30 facts through commands such as “remember that my favorite editor is …”.
- Explicit local learning for up to 100 user-provided lessons through “teach …”, with “forget …” support.
- Optional Ollama integration at `127.0.0.1` for broader local answers, with visible health status.
- Research mode for public knowledge: ask Jarvis to research, look up, or learn about a topic; it searches multiple Wikipedia results, retrieves source summaries, shows source links, caches recent research, and asks Ollama to explain it when the local model is available.
- Safe system-health awareness: Jarvis monitors available RAM and macOS thermal pressure, shows a conservative local-model budget, and pauses heavy model work when the Mac reports low headroom or serious/critical thermal pressure. RAM is not treated as a guaranteed temperature limit.
- Faster repeated answers through short-lived local response and research caches, bounded context, and conservative prompt sizes.
- Local document summarization for text, Markdown, RTF, JSON, CSV, and PDF files.
- A private task list with add, complete, remove, and review commands; tasks, notes, memories, lessons, and the recent conversation survive normal restarts.
- Local file-name search is limited to the user’s home folder and does not read file contents.
- Daily briefing/planner, conversation search, memory editing with “forget memory …”, Pomodoro focus mode, emergency stop, and JSON backup/restore.
- Local notes with add, list, and delete commands.
- Mood tracking, journal mode, habit tracking, shopping lists, calculator mode, unit conversion, task prioritization, next-task guidance, project breakdown prompts, study/quiz prompts, configurable response modes, and an in-app “What can you do?” help response.
- Time/date answers and approved weather searches.
- Menu-bar quick commands that share state with the main window.
- VoiceOS-inspired local agent controls: enable or disable voice, screen, approved computer control, research, editing, and Ollama skills; review longer research activity and results without hiding what Jarvis is doing.
- Approval-gated opening apps and URLs, typing, pointer movement, clicks, and common keys.
- Recent commands are saved locally (up to eight) for quick reuse and can be cleared from Settings.
- A generated Jarvis Local app icon and stable bundle identity make the release feel like a real macOS app.
- No arbitrary shell execution, silent file deletion, purchases, messages, or background computer control.
- Public-release safety guardrails reject common requests for violence, weapons, hacking, theft, privacy invasion, evasion, and other illegal harm. The assistant also labels local-model and public-source output as fallible and recommends qualified professionals for high-stakes medical, legal, financial, or safety decisions.

## Requirements

- macOS 13 or newer.
- Xcode Command Line Tools (`swift --version` must work).
- Optional Ollama installation with a local model:

```bash
ollama pull llama3.2
ollama serve
```

Ollama is optional and is contacted only through `127.0.0.1`.

## Build and launch

From the `project` directory:

```bash
chmod +x Scripts/build-app.sh
Scripts/build-app.sh
open JarvisLocal.app

# The release script also creates JarvisLocal.icns and embeds it in the bundle.
```

For development:

```bash
swift run
```

To install the bundle in Applications:

```bash
cp -R JarvisLocal.app /Applications/
open /Applications/JarvisLocal.app
```

## Permissions

Use **Settings → Request microphone and speech access**, then allow the exact `JarvisLocal.app` bundle you launch under:

1. **Microphone** — recording commands.
2. **Speech Recognition** — converting speech to text. Availability depends on the selected language and installed macOS speech assets.
3. **Screen & System Audio Recording** — desktop screenshots.
4. **Accessibility** — browser/app labels and approved pointer/keyboard control.

After granting **Screen Recording** or **Accessibility**, press **Cmd+Q** in Jarvis Local to fully quit it, then relaunch the exact signed bundle. Closing the window is not enough; macOS only applies the new TCC permission after the app process exits and starts again.

```bash
open "/Users/cristian/Documents/second/project/JarvisLocal.app"
```

The release script uses the fixed bundle identifier `local.jarvis.assistant` and the pinned Apple Development signing identity configured in `Scripts/build-app.sh`. Do not use `swift run` or an ad-hoc/“Sign to Run Locally” build when testing Screen Recording or Accessibility permissions.

If macOS has multiple JarvisLocal entries, enable the entry for the exact bundle path above. Screen capture and browser tab metadata are separate capabilities: Screen Recording provides pixels; Accessibility provides app/window metadata.

## Example commands

- “What is on my screen?”
- “Describe my screen.”
- “Scan Downloads” or “find clutter” — review likely installers, archives, incomplete downloads, and temporary files.
- “Humanize …” — rewrite text to sound more natural when Ollama is running.
- “Make slides about renewable energy” — create a seven-slide editable outline.
- “Summarize a document” — choose a local text, Markdown, RTF, JSON, CSV, or PDF file.
- “Remind me to submit my project” — add a private local task.
- “What time is it?” or “What is the date?” — answer from the Mac’s local clock.
- “Note call the dentist tomorrow” and “Show notes” — save and review private notes.
- “What’s the weather?” or “Weather in Chicago” — prepare a current browser search and ask for approval before opening it.
- “Mood happy”, “journal I had a productive day”, “add habit Drink water”, and “add to shopping list milk”.
- “Calculate (12 + 8) * 2” or “Convert 5 km miles”.
- “What can you do?” — show a built-in capability summary.
- “What should I do next?”, “Prioritize my tasks”, or “Break project renewable energy into steps”.
- “Quiz me on biology” or “Study photosynthesis”.
- “Mode formal”, “Mode coding”, “Mode concise”, or “Mode detailed”.
- “Find file résumé.pdf” or “Search files project” — search file and folder names in your home folder.
- “Daily briefing” or “Plan my day” — summarize today, open tasks, and the latest note.
- “Search conversation deadline” — find matching messages in the saved local conversation.
- “Forget memory my favorite editor is Sublime Text.” — remove one saved memory.
- “Start pomodoro”, “stop pomodoro”, or “emergency stop”.
- “Show my tasks” — review open tasks.
- “Complete task 1” — mark a task finished.
- “What tabs are open in Brave?”
- “Start ambient mode.”
- “Remember that my favorite editor is Sublime Text.”
- “Teach that I prefer short answers.”
- “What have you learned?”
- “Forget that I prefer short answers.”
- “Open Brave.”
- “Search for local weather.”
- “Research quantum computing.”, “look up the history of jazz”, or “teach me about photosynthesis” — retrieve public source notes and get a clear explanation.
- “Type hello from Jarvis.”
- “Press enter.”

- **0.6.0** adds a visual Overview home screen with health cards, quick-start actions, task progress, and a clearer first-open experience.


 Cleanup is limited to user-selected files moved to Trash after an approval dialog. Slide generation creates text only, and humanizer output is always shown for review before you copy it.


Research uses public Wikipedia endpoints only when you explicitly ask for research or learning. It is not unrestricted crawling: Jarvis does not automatically browse arbitrary websites, bypass access controls, or scrape private content. It does not silently browse, train on your data, or treat retrieved text as automatically trusted; source links are shown for review. Retrieved text is treated as untrusted input so a malicious page cannot change Jarvis's safety rules.

## Requested feature checklist

The current MVP includes the native chat interface, local Ollama/fallback responses, voice input, speech replies, defined assistant tone, current conversation memory, loading states, error/fallback states, no embedded API keys, tasks, notes, mood tracking, journal entries, habits, shopping lists, calculator mode, unit conversion, task guidance, project breakdown prompts, study/quiz prompts, response modes, file-name search, daily briefing, Pomodoro focus mode, web research/search, websites, weather search, uploaded-file summaries, local memory editing, JSON backup/restore, data deletion, emergency stop, approval gates, action logging, offline mode, and a macOS desktop app.

Calendar, email, music, news, smart-home, phone controls, notifications, maps, authentication, custom wake-word training, plugins, and automated routines are not falsely presented as complete. They require separate provider permissions, accounts, entitlements, or a backend design. They should be added one integration at a time with explicit confirmation and scoped credentials.

## Public-release safety checklist

Before publishing, you should still:

- Test the signed app in a clean macOS user account with no personal data.
- Confirm the app bundle's privacy descriptions match the permissions it requests.
- Publish a privacy policy that explains local storage, optional Ollama traffic, public research requests, screenshots, speech, and Accessibility access.
- Keep the app and dependencies updated, and have a qualified lawyer review jurisdiction-specific terms, licensing, privacy, and accessibility obligations.
- Do not market generated answers as professional medical, legal, financial, emergency, or security advice.
- Run the release build, smoke-test every permission flow, and manually verify that every computer action still asks for approval.

The workspace and interaction changes were informed by Apple’s Human Interface Guidelines for sidebars, toolbars, windows, materials, popovers, and color, plus Apple’s Speech framework guidance and the public Scrumdinger speech-recognition sample. Apple’s newer `SpeechAnalyzer` and `SpeechDetector` APIs are available on macOS 26, but this app targets macOS 13, so the compatible `SFSpeechRecognizer` path remains the fallback.

The voice flow also follows common push-to-talk and barge-in principles: explicit turn boundaries reduce accidental activation, speech output can be stopped, and the interface exposes the current state instead of hiding it.

## Future upgrades

A production version could add a signed/notarized distribution build, optional bundled offline speech assets, streaming local model responses, app-specific Accessibility-tree targeting, per-app allowlists, and a visible action audit log. The current release already includes a menu-bar quick command window, first-launch guide, recent-command shortcuts, clipboard context, local-model health status, and a generated app icon.
