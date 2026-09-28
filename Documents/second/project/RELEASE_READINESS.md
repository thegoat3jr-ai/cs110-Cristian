# Jarvis Local public-release plan

## Product decision

- Product: Jarvis Local
- Direct-download edition: **Jarvis Local Pro**
- One-time price: **$29.99 USD**
- Optional launch discounts: Lemon Squeezy discount codes, with a documented expiration date and maximum redemption count.
- No subscription is planned.
- Ollama model downloads are separate local files and are not included in the purchase price.

## Editions

### Mac App Store edition

Use a StoreKit 2 non-consumable product such as `com.jarvislocal.pro.unlock`.

The App Store build must be sandbox-safe and must not advertise unsupported capabilities. Screen Recording, Accessibility control, arbitrary home-folder access, and external developer tools may be restricted by App Store review and sandbox rules. Keep this edition focused on chat, local notes/tasks, voice, Ollama status, research, and features that pass review.

### Direct-download Pro edition

Distribute a signed and notarized `.dmg` or `.pkg` from the public website. The Pro build may request explicit macOS permissions for Screen Recording, Accessibility, microphone, and Speech Recognition. Every sensitive action remains approval-gated.

## Lemon Squeezy license flow

The app must never contain a Lemon Squeezy API secret.

1. Website checkout creates the one-time order.
2. Lemon Squeezy issues a license key.
3. The user pastes the key into Jarvis Pro.
4. A small HTTPS license service activates the key and returns a short-lived signed entitlement.
5. Jarvis stores only the signed entitlement and a device instance identifier in the macOS Keychain.
6. Jarvis validates periodically, with a limited offline grace period so a local-first app does not stop working during a temporary outage.
7. Users can deactivate an old device from the website or support flow.
8. Refund, chargeback, expiration, and activation-limit events revoke the entitlement server-side.

Use the official Lemon Squeezy License API for activation, validation, and deactivation. Do not implement license validity only in the client; a local boolean can be edited.

## Security requirements

- Never ship checkout secrets, webhook secrets, or license-service private keys in the app.
- Use HTTPS with certificate validation for license requests.
- Store the license key/entitlement in Keychain, not UserDefaults.
- Redact license keys from logs and diagnostics.
- Do not collect conversation text, screen captures, clipboard contents, or voice recordings for licensing.
- Add a clear offline grace-period message instead of silently locking the app.
- Keep the direct-download and App Store entitlements separate unless an account-linking service is intentionally added later.

## Required public materials

- Privacy policy describing local storage, optional Ollama traffic, public research requests, permissions, speech, screen captures, Accessibility metadata, and diagnostics.
- Terms of sale covering one-time licensing, updates, refunds, support, and third-party model/software responsibilities.
- Accessibility statement.
- Support contact and license recovery/deactivation instructions.
- Clear list of available versus planned features.
- Changelog and minimum macOS version.

## Release gates

Before publishing:

- Build with a clean checkout and no development paths or test model names.
- Use a stable bundle identifier and production signing certificate.
- Notarize and staple the direct-download app.
- Test first launch in a clean macOS user account.
- Test light/dark appearance, reduced motion, keyboard navigation, and VoiceOver labels.
- Test denied, granted, and revoked permission states.
- Test Ollama absent, running, model missing, model available, and model unavailable during generation.
- Test license activation, invalid key, already-used activation, offline grace period, refund/revocation, and deactivation.
- Test every button once manually: navigation, capture, clipboard, voice, send, stop, retry, quick actions, file picker, video export, approval, cancel, backup/restore, delete-data, emergency stop, and model refresh.
- Verify destructive actions never run without approval and that originals are preserved.
- Confirm crash logs and diagnostics contain no private content or secrets.
- Publish only after the privacy/legal review is complete.

## Current implementation status

Implemented locally now:

- Approval-gated computer and file actions
- Local-first storage and data deletion controls
- Stale conversation cleanup and duplicate screen-response suppression
- Voice profile selection using installed macOS voices
- Ollama local model status and installed/running model visibility
- Capability self-test and harmless Calculator route test
- Release build, app packaging, and code-sign verification

Still required before a real paid public launch:

- Production Lemon Squeezy store and license service
- StoreKit 2 App Store product and sandbox-safe App Store build
- Production website, checkout, privacy policy, terms, support, and refund process
- Notarization/stapling verification on a clean machine
- Manual hardware/permission testing on supported macOS versions
- Final legal, accessibility, and security review
