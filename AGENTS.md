# Working on Pomo

Pomo is a native macOS menu bar timer. Keep the countdown legible at a glance, preserve keyboard control and avoid interrupting the user's work.

## Start a change

- Read [CONTRIBUTING.md](CONTRIBUTING.md) for the shared engineering standards and check `git status --short`. Keep unrelated edits intact.
- For a feature, identify the expected behavior and how to verify it. Clarify unresolved UX decisions before implementing them. Follow the existing interaction when the request is clear.
- For a bug, reproduce it first. Add a regression check at the lowest layer that exhibits the failure. If it requires a live desktop, record the reproduction steps and expected result.
- For a refactor, preserve observable behavior and existing saved data. Keep behavior changes separate so they can be reviewed independently.

## Put changes in the right place

| Concern | Owner |
| --- | --- |
| Time arithmetic, input parsing, duration formatting | `Sources/TimerCore` and `Tests/TimerCoreChecks`. Keep this layer independent of AppKit and SwiftUI. |
| Timer state and user actions | `TimerStore` coordinates `TimerScheduler`, `TimerPersistence` and `AlarmPlayer`. Keep UI state on the main actor. |
| Windows, menus and status item | `PanelCoordinator`, `FloatingTimerPanel` and `StatusItemController`. Keep `AppDelegate` focused on lifecycle and wiring. |
| SwiftUI appearance | Reuse `TimerLayout`, `PopoverTypography`, `PomoPalette` and `PomoMotion`. Use tabular digits for changing time values. |

For timer changes, consider pauses, deadline boundaries, clock changes and restoration after relaunch. Preserve preference keys and snapshot compatibility or test a migration. Avoid extra polling and work on every tick.

## Verify the change

Run `Scripts/validate.sh` from the repository root for the standard suite. The [CI workflow](.github/workflows/ci.yml) uses the same [validation stages](CONTRIBUTING.md#build-and-test). For focused work, use the relevant checks below.

| Change | Verification |
| --- | --- |
| Documentation only | Check links, examples and the diff. |
| Swift | Run `Scripts/validate.sh timer` and `Scripts/validate.sh strict`. |
| Saved timers, preferences or update cache | Run `Scripts/validate.sh upgrade`. Preserve the legacy examples when adding support for a new format. |
| App integration, windows or controls | Build with `Scripts/validate.sh build`, then run `Scripts/validate.sh smoke` on a logged-in Mac. |
| Visual changes | After building, run `dist/Pomo.app/Contents/MacOS/Pomo --render "$PWD/dist/validation"`. Inspect affected states in light and dark appearances, reduced effects and relevant size extremes. Check focus, hover and animation in the running app when applicable. |
| Scheduling, rendering or performance | Compare [before and after measurements](CONTRIBUTING.md#performance-reports) on the same Mac. The hidden-panel benchmark does not measure visible animations. |
| Release or performance tooling | Run `Scripts/validate.sh release` or `Scripts/validate.sh reports` as applicable. |

Use isolated validation preferences. Keep builds, renders and reports under `dist/`. Keep local plans in the ignored `docs/` directory. For normal validation, leave the installed app and system settings alone.

## Finish and release

- Review the diff and run `git diff --check`. Follow the [definition of done](CONTRIBUTING.md#definition-of-done). Report checks run, skipped checks and remaining risks.
- Include user-facing changes in [Unreleased](CHANGELOG.md#unreleased) in the same commit. Follow the [changelog workflow](CONTRIBUTING.md#changelog) before the version commit.
- Treat committing, pushing, preparing a release and publishing as separate actions. Follow the user's requested scope.
- Follow [Release Pomo](CONTRIBUTING.md#release-pomo) for every release. Push the version commit to `main` without a tag. Wait for CI on that exact commit before using `Scripts/release.py` to prepare or publish. Never move published tags or replace published assets.
- Report publication and [post-release verification](CONTRIBUTING.md#verify-a-published-release) separately. If a published release fails verification, retry with `python3 Scripts/release.py verify vX.Y.Z` using the actual tag. Do not republish.
