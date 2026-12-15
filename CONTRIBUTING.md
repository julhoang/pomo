# Contributing to Pomo

Pomo is a small native timer. Please open an issue before starting a large feature so we can discuss how it fits the menu bar workflow.

## Where to make changes

- `Sources/TimerCore` owns countdown arithmetic, parsing and release metadata. Keep it independent of AppKit and SwiftUI. Cover changes in `Tests/TimerCoreChecks`.
- `Sources/Pomo` owns the observable timer store, macOS services and presentation. SwiftUI draws the controls. AppKit manages windows, menus and keyboard events.
- Use `TimerLayout` for shared dimensions and `PomoMotion` for animation timings. Keep validation preferences isolated from the user's settings.

## Build and test

Fork the repository and clone your fork. On macOS 13 or later, use Apple Command Line Tools with Swift 5.9 or later and Python 3. Run the standard checks from the project root.

```sh
Scripts/validate.sh
```

The command runs the release script tests, performance report tests, timer checks, upgrade checks, strict Swift concurrency build, release app build and native smoke checks in order. It stops on the first failure. It builds in `dist/` without installing the app or publishing anything. Without an active Mac desktop for your user, it reports the native checks as skipped.

To repeat one stage, pass its name, for example `Scripts/validate.sh strict`. The stages are `release`, `reports`, `timer`, `upgrade`, `strict`, `build` and `smoke`. The smoke stage uses the existing app, so run the build stage first after code changes. CI uses the same stages and runs [performance measurements](#performance-reports) separately.

To try the app manually, quit any running copy and open `dist/Pomo.app` from Finder.

### Upgrade and persistence checks

Run `Scripts/validate.sh upgrade` to test the production timer store across fresh processes with an isolated preferences suite. It uses a saved-data example from the v1.1.1 format, checks paused timers, settings and cached updates, then exercises clean quit, interrupted timers and recovery from damaged data. It runs without a desktop or an installed copy of Pomo.

Keep old examples independent of the current encoder. When changing saved data, add a case in `Tests/UpgradeChecks.swift` for the previous format and check that edits still load on the following launch. A release still needs an installation check on a Mac.

## Engineering standards

Keep one logical change per commit. Use a short imperative subject with a prefix such as `feat:`, `fix:`, `refactor:`, `perf:`, `test:`, `docs:`, `ci:` or `chore:`. For example, `fix: preserve paused timers across clock changes` explains the behavior a reviewer can verify.

For a new interaction, describe what the user should see and how to test it. For a bug, capture the failure before fixing it. Keep unrelated cleanup separate from behavior changes. The [repository instructions](AGENTS.md#verify-the-change) map each kind of change to local checks.

### Definition of done

- [ ] The change meets the agreed behavior and the diff contains only intended edits.
- [ ] Relevant checks pass without new warnings. Include regression coverage for fixes or explain how to reproduce a manual check.
- [ ] For UI changes, check both appearances, keyboard controls and relevant accessibility settings.
- [ ] For changes to timer state or preferences, verify existing saved data still loads.
- [ ] For performance-sensitive changes, compare equivalent builds and explain any regressions.
- [ ] Update the [user guide](USER_GUIDE.md) when controls or behavior change. Add a bullet for each user-facing change under [Unreleased](CHANGELOG.md#unreleased) in the same commit.

## Send a change

- Create a branch from `main` and keep the change focused.
- For interface changes, attach light and dark screenshots without personal information.
- Open a pull request with a short explanation and the checks you ran.

For bugs, include the shortest steps that reproduce the problem. Report security issues [privately](SECURITY.md).

## Changelog

Write each bullet from the user’s perspective. Use **✨ New features** for new capabilities, **🔧 Improvements** for refinements and **🐛 Bug fixes** for corrected behavior. Keep all three headings under Unreleased, even when empty. Skip internal tooling and refactors that leave behavior unchanged.

The local `changelog` command moves those bullets into the version from `Resources/Info.plist`, omits empty categories from the versioned entry and resets Unreleased. It stops if there are no changes or that version already exists. It does not create a commit or tag.

## Release Pomo

Use the release script from a clean checkout with GitHub CLI authenticated. It checks the latest push run of `ci.yml` for the exact commit at the tip of GitHub's `main`. Missing, pending, canceled or failed checks stop the release. If GitHub is unavailable, retry when it is back.

1. Update the version and build number in `Resources/Info.plist`. Run `python3 Scripts/release.py changelog` locally, review the entry and run `Scripts/validate.sh`. Commit the version and changelog together and push to main without a tag.
2. Wait for [CI](https://github.com/julhoang/pomo/actions/workflows/ci.yml) to pass. Run `python3 Scripts/release.py check` to check readiness without changing anything.
3. Run `python3 Scripts/release.py prepare` for an ad hoc build or use the notarized option below. This checks CI, creates a local annotated tag from the app version, builds both architectures and smoke-tests the mounted image.
4. Review `dist/vX.Y.Z/release-notes.md` alongside the packaged files. Preparation generates notes from the matching changelog entry and adds installation instructions. Repeated preparation preserves manual edits, so check the [first-launch warning](USER_GUIDE.md#installation) matches the signing method. Test installation on a clean Mac.
5. When ready to publish, run `python3 Scripts/release.py publish`. It rechecks CI, the tag and the prepared files, pushes the tag and publishes the release as Latest with identical `Pomo.dmg` and `Pomo-app.dmg` images, each with its own `.sha256` file. During the website transition it also publishes `Pomo-Website.dmg` so current links keep working. The Pages workflow uses the legacy filenames until both new assets are available, then deploys the new links on publication. Remove the transition alias from future release packaging once the site is live with the new links.
6. Wait for the [post-release checks](#verify-a-published-release) that start automatically after publication. A failed check leaves the release live. Retry verification separately.

Use this script for all releases. Publishing directly from GitHub or with raw CLI commands bypasses these checks. The workflow triggered by publication checks the published package size after the fact. Leave existing release tags and downloads intact.

For local packaging tests only, `Scripts/build-dmg.sh --preview v1.0.1` builds an existing local tag without contacting GitHub. This does not prepare a publishable set of files.

### Notarized release

1. Complete steps 1 and 2 above.
2. Install a [Developer ID Application certificate](https://developer.apple.com/support/developer-id/) with its private key in Keychain. Find its exact name with `security find-identity -v -p codesigning`.
3. Run `xcrun notarytool store-credentials Pomo` once and follow the secure prompts. Keep credentials out of the repository.
4. Set `POMO_SIGN_IDENTITY` to the full certificate name and `POMO_NOTARY_PROFILE` to the Keychain profile name. Run the following from the repository root, substituting the appropriate identity.

```sh
export POMO_SIGN_IDENTITY='Developer ID Application: Example Name (TEAMID)'
export POMO_NOTARY_PROFILE='Pomo'
python3 Scripts/release.py prepare --notarize
```

The release build sends the signed app and disk image to Apple for notarization. It staples both tickets and checks Gatekeeper before writing the final disk image. Continue with steps 4 and 5 above.

### Verify a published release

Run these checks on a Mac with the development tools and GitHub CLI authenticated. Use the first command for Latest, the second to require a specific Latest tag, or the third for an older release. Substitute the relevant version.

```sh
python3 Scripts/release.py verify
python3 Scripts/release.py verify v1.1.3
python3 Scripts/release.py verify v1.1.1 --archived
```

The verifier checks the public website button and feeds GitHub's public release metadata to Pomo's local Swift update parser. It tests whether the previous stable version receives the expected download link and whether the current version avoids a redundant update. Archived checks skip those two steps and use versioned downloads.

Verification downloads the release assets into a temporary directory. These requests can increase GitHub's download counts. It compares the images with each other and checks the checksum files and available GitHub digests. During publication it also compares the prepared image hash and commit. It mounts the verified image read-only, checks the app identifier, version, signature and both architectures, then ejects it without launching the downloaded app.

The final check waits up to 15 minutes for the release workflow matching the tag and commit. A successful push run does not satisfy it. A failure or timeout exits with a nonzero status. Inspect the reported failure and rerun `verify` with the expected tag. Verification never replaces files, deletes releases or rolls back a tag.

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
