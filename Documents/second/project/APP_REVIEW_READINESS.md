# Apple distribution and App Review readiness

Reviewed against Apple’s App Review Guidelines, especially Before You Submit, 1.5 Developer Information, 1.6 Data Security, 2.1 App Completeness, 2.3 Accurate Metadata, 2.4.5 Mac App Store requirements, 2.5 Public APIs, 4.0 Design, and 5.1 Privacy.

## Current distribution route

The current release is a **direct-download notarized DMG**, not a Mac App Store submission. This is important because the Mac App Store has additional requirements that the current build does not meet, including App Sandbox and App Store update/payment rules.

Current direct-download artifacts:

```text
JarvisLocal-0.6.0.dmg
Bundle ID: local.jarvis.assistant
```

The app uses a pinned Apple Development signing identity and hardened runtime. Notarization still requires an Apple Developer notarytool Keychain profile; do not distribute the DMG publicly until notarization succeeds and the ticket is stapled.

## What is in good shape

- Stable bundle identifier and signing identity.
- Hardened runtime enabled.
- DMG contains the app and an Applications shortcut.
- Release build and package verification commands exist.
- Microphone, speech recognition, and Reminders usage descriptions are present.
- Screen Recording, Accessibility, clipboard, and computer-control actions require explicit user actions or existing approval flows.
- Destructive/file-changing actions use previews and confirmation instead of silent execution.
- Local memory, notes, tasks, and action history are stored locally.
- No arbitrary shell-command execution is exposed through the command router.
- The app has a privacy/permissions path and an emergency stop.

## Required before public direct distribution

1. Create a notarytool Keychain profile and notarize the final DMG.
2. Staple and validate the notarization ticket.
3. Run the manual QA checklist in `DMG_RELEASE.md` from a clean user account.
4. Provide a real Support URL and contact email in the download page and release metadata.
5. Publish a privacy policy accurately describing:
   - local storage,
   - optional Ollama access on localhost,
   - optional public web research,
   - microphone and speech recognition,
   - Screen Recording and Accessibility,
   - Reminders access,
   - clipboard access only after user action,
   - any external connectors and their authorization scope.
6. Ensure screenshots, feature descriptions, and “What’s New” text describe only functionality that is actually enabled and reviewable.
7. Remove or label experimental/unimplemented catalog entries before marketing the app.
8. Do not claim that all AI processing is local when public research or external integrations are enabled.

## If submitting to the Mac App Store instead

This build is **not App Store-ready** without a separate sandboxed target and entitlement review. The current implementation reads user-selected folders, invokes system tools for local diagnostics, uses Accessibility/Screen Recording, opens other apps, and optionally uses local Ollama binaries. A Mac App Store target would need:

- App Sandbox enabled.
- Appropriate user-selected-file and automation entitlements.
- A sandbox-compatible design for all file, process, Ollama, screen, and app-control features.
- App Store receipt/payment handling rather than an external one-time license flow.
- App Store Connect privacy answers and required metadata.
- A separate App Store update path.

Do not submit the current direct-download bundle as though it were a sandboxed Mac App Store build.

## App Review notes to prepare

Give App Review a concise test plan explaining:

- How to open the command center and menu-bar popover.
- How to enable Ollama, if the reviewer has it installed.
- Which features work without Ollama.
- How to grant Microphone, Screen Recording, Accessibility, and Reminders permissions.
- That every file/app/device action shows a preview and requires approval.
- How to test memory, notes, tasks, custom skills, cleanup previews, and emergency stop.
- That public research is optional and uses network access only when requested.

This audit does not guarantee approval; Apple’s review is case-specific and the app must be tested against the current published guidelines immediately before submission.
