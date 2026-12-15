# Contributing to Pomo

Pomo is a small native timer. Please open an issue before starting a large feature so we can discuss how it fits the menu bar workflow.

## Where to make changes

- `Sources/TimerCore` owns countdown arithmetic, parsing and release metadata. Keep it independent of AppKit and SwiftUI. Cover changes in `Tests/TimerCoreChecks`.
- `Sources/Pomo` owns the observable timer store, macOS services and presentation. SwiftUI draws the controls. AppKit manages windows, menus and keyboard events.
- Use `TimerLayout` for shared dimensions and `PomoMotion` for animation timings. Keep validation preferences isolated from the user's settings.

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

Before publishing a release as Latest, attach both `Pomo.dmg` and `Pomo.dmg.sha256`. The website and installation guides rely on these exact filenames.

Run `Scripts/build-dmg.sh --preview v1.0.1` on a Mac to test packaging. The script builds the local Git tag in a temporary directory and checks both Apple Silicon and Intel slices. Local edits are excluded. The ad hoc preview in `dist` is for local testing. For an unnotarized release, verify the tag against GitHub, test the mounted app, then copy the verified image to `Pomo.dmg`. Generate a fresh SHA-256 file using the new filename. Upload both files with the first-launch warning in the [user guide](USER_GUIDE.md#installation).

### Notarized release

1. Verify the tag matches the tested commit on GitHub and the app version in `Resources/Info.plist`.
2. Install a [Developer ID Application certificate](https://developer.apple.com/support/developer-id/) with its private key in Keychain. Find its exact name with `security find-identity -v -p codesigning`.
3. Run `xcrun notarytool store-credentials Pomo` once and follow the secure prompts. Keep credentials out of the repository.
4. Set `POMO_SIGN_IDENTITY` to the full certificate name and `POMO_NOTARY_PROFILE` to the Keychain profile name. Run the following from the repository root, substituting the appropriate identity and tag.

```sh
export POMO_SIGN_IDENTITY='Developer ID Application: Example Name (TEAMID)'
export POMO_NOTARY_PROFILE='Pomo'
Scripts/build-dmg.sh v1.0.1
(cd dist && shasum -a 256 -c Pomo.dmg.sha256)
```

The release build sends the signed app and disk image to Apple for notarization. It staples both tickets and checks Gatekeeper before writing the final disk image. After a successful run, test the drag-to-Applications installation on a clean Mac. Attach only the verified release DMG and its matching checksum to the corresponding GitHub release.

## Performance reports

Open a [CI run](https://github.com/julhoang/pomo/actions/workflows/ci.yml) to see the performance table. Download the **pomo-performance** artifact for the Markdown report, current measurements, rolling history, and published DMG sizes. The workflow runs on pull requests, pushes to main, published releases, and manual runs.

To measure locally, close heavy workloads and run these commands on a logged-in Mac.

```sh
Scripts/build-app.sh --no-install
python3 Scripts/performance.py benchmark
```

Use `--samples 1` for a quick check. The default takes the median of three fresh processes. Results stay in `dist/performance/`. Every app build and DMG package also records size and elapsed build time automatically. Local debug builds, release builds, previews, and notarized images have separate histories. Local measurements never leave your Mac.

### Reading the results

- **App size** sums file lengths in the single-architecture bundle. **DMG size** measures the compressed universal image. Release reports use actual GitHub assets. Attach the image to the draft before publishing so the release check can see it. Later uploads appear on the next workflow run.
- **Startup** spans process launch through initialization with a stand-in status button. It excludes opening the panel. Each benchmark uses isolated preferences, a muted timer, and no global shortcut.
- **CPU and interrupt wakeups** cover five seconds each while idle, running, and paused, after one second of settling per state. The panel stays hidden. CPU uses 100% for one core. Wakeups are a proxy for activity, not a battery measurement.
- **Peak RSS** covers the process lifetime. **Expiry error** measures the absolute difference between the deadline of a two-second timer and the actual completion callback. Headless runners omit runtime measurements.

CI compares with the most recent retained successful main build on the same architecture, macOS major version, and sample count. Each artifact carries up to 1,000 records and expires after 90 days. The first run without history establishes a baseline. A release compares its DMG with the previous release containing a DMG when both have one image each.

CI warns at 10% size growth and fails at 25%. Runtime warnings start at 15% for peak memory (at least 1 MiB), 20% for startup (at least 10 ms), and 25% for CPU (at least 0.1 percentage points). Recheck runtime warnings on the same Mac before drawing conclusions. A release check runs after publication and cannot prevent a release from going live.
