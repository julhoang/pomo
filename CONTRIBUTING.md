# Contributing to Pomo

Pomo is a small native timer. Please open an issue before starting a large feature so we can discuss how it fits the menu bar workflow.

## Build and test

Fork the repository and clone your fork. On macOS 13 or later, use Apple Command Line Tools with Swift 5.9 or later and Python 3. Run these commands from the project root.

```sh
Scripts/test.sh
Scripts/build-app.sh --no-install
dist/Pomo.app/Contents/MacOS/Pomo --smoke
```

The build stays in `dist`. Smoke checks need a logged-in Mac desktop. To try the app manually, quit any running copy and open `dist/Pomo.app` from Finder.

## Send a change

- Create a branch from `main` and keep the change focused.
- Add regression cases for timer behavior in `Tests/TimerCoreChecks/main.swift`.
- For interface changes, check light and dark appearances and attach screenshots without personal information.
- Update the [user guide](USER_GUIDE.md) when controls or behavior change.
- Open a pull request with a short explanation and the checks you ran.

For bugs, include the shortest steps that reproduce the problem. Report security issues [privately](SECURITY.md).

## Build a disk image

Run `Scripts/build-dmg.sh --preview v1.0.0` on a Mac to test packaging. The script builds the local Git tag in a temporary directory and checks both Apple Silicon and Intel slices. Local edits are excluded. The ad hoc preview in `dist` is for local testing. For an unnotarized release, verify the tag against GitHub, test the mounted app, then copy the verified image to `Pomo-<version>-unnotarized.dmg`. Generate a fresh SHA-256 file using the new filename. Upload both files with the first-launch warning in the [user guide](USER_GUIDE.md#installation).

### Notarized release

1. Verify the tag matches the tested commit on GitHub and the app version in `Resources/Info.plist`.
2. Install a [Developer ID Application certificate](https://developer.apple.com/support/developer-id/) with its private key in Keychain. Find its exact name with `security find-identity -v -p codesigning`.
3. Run `xcrun notarytool store-credentials Pomo` once and follow the secure prompts. Keep credentials out of the repository.
4. Set `POMO_SIGN_IDENTITY` to the full certificate name and `POMO_NOTARY_PROFILE` to the Keychain profile name. Run the following from the repository root, substituting the appropriate identity and tag.

```sh
export POMO_SIGN_IDENTITY='Developer ID Application: Example Name (TEAMID)'
export POMO_NOTARY_PROFILE='Pomo'
Scripts/build-dmg.sh v1.0.0
(cd dist && shasum -a 256 -c Pomo-1.0.0.dmg.sha256)
```

The release build sends the signed app and disk image to Apple for notarization. It staples both tickets and checks Gatekeeper before writing the final disk image. After a successful run, test the drag-to-Applications installation on a clean Mac. Attach only the verified release DMG and its matching checksum to the corresponding GitHub release.
