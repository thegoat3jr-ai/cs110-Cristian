# Jarvis Local DMG release

The packaged app uses version `0.6.0`, bundle identifier `local.jarvis.assistant`, the pinned Apple Development signing identity in `Scripts/build-app.sh`, and the hardened runtime.

## Build and package

From the `project` directory:

```bash
swift build -c release
bash Scripts/build-app.sh
bash Scripts/package-dmg.sh
```

The output is:

```text
JarvisLocal-0.6.0.dmg
```

The DMG contains `JarvisLocal.app` and an `Applications` shortcut for drag-and-drop installation.

## Verify signing

```bash
codesign --verify --deep --strict JarvisLocal.app
codesign --display --verbose=4 JarvisLocal.app
spctl --assess --type execute --verbose=4 JarvisLocal.app
hdiutil verify JarvisLocal-0.6.0.dmg
```

`spctl` may report that the app is not notarized until the notarization steps are completed.

## Notarize when credentials are available

Create a notarytool Keychain profile once, then submit the DMG:

```bash
xcrun notarytool store-credentials YOUR_PROFILE \
  --apple-id YOUR_APPLE_ID \
  --team-id YOUR_TEAM_ID \
  --password YOUR_APP_SPECIFIC_PASSWORD

xcrun notarytool submit JarvisLocal-0.6.0.dmg \
  --keychain-profile YOUR_PROFILE \
  --wait

xcrun stapler staple JarvisLocal.app
xcrun stapler validate JarvisLocal.app
spctl --assess --type execute --verbose=4 JarvisLocal.app
```

For distribution, notarize the final DMG after rebuilding and verify the stapled app before uploading it.

## Manual installation verification

1. Open `JarvisLocal-0.6.0.dmg`.
2. Drag `JarvisLocal.app` onto `Applications`.
3. Launch `/Applications/JarvisLocal.app`.
4. Confirm the Jarvis menu-bar icon appears.
5. Test the command input, quick actions, and keyboard shortcut.
6. Grant Screen Recording, Microphone, Accessibility, and Reminders permissions only when requested.
7. Fully quit with `Cmd+Q`, relaunch, and confirm granted permissions persist.
8. Test local memory, notes, tasks, cleanup previews, and the emergency stop.
