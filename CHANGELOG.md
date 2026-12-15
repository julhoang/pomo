# Changelog

## Unreleased

### ✨ New features

### 🔧 Improvements

### 🐛 Bug fixes

## [1.1.5](https://github.com/julhoang/pomo/releases/tag/v1.1.5)

### 🔧 Improvements

- Website downloads now use `Pomo-app.dmg` and include a matching SHA-256 checksum.
- Open the User Guide from the website to learn timer controls, settings, and keyboard shortcuts.
- Find first-launch instructions in the website’s User Guide and the README.

## [1.1.4](https://github.com/julhoang/pomo/releases/tag/v1.1.4)

### 🔧 Improvements

- You can omit the final `s` in durations such as `4m30` and `1h4m30`.

## [1.1.3](https://github.com/julhoang/pomo/releases/tag/v1.1.3)

### 🔧 Improvements

- If an update check fails, you can still download the last version Pomo found or retry the check in Settings.

### 🐛 Bug fixes

- If your Mac’s clock moves backward, pausing or adjusting a timer now preserves its progress, even after you reopen Pomo.
- Timers set with `until` now start with an empty progress bar, even when the time remaining includes a fraction of a second.

## [1.1.2](https://github.com/julhoang/pomo/releases/tag/v1.1.2)

### ✨ New features

- **Start a timer from the floating display.** Right-click and choose **Start Timer** to pick a preset or your most recent custom duration. Your selection immediately replaces any running or paused timer.
- **Check update status in Settings.** Choose **Check Now** to look for a release or **Update Now** to download it.

### 🔧 Improvements

- When time is up, the red glow pulses gently five times, then stays steady. The bar under **Stop** now drains smoothly. Both animations use less CPU.
- Duration previews use consistent units. Both `1h30` and `90m` show `1 hr 30 min`.
- If a duration is too short or too long, the hint shows the 1-second minimum or 7-day maximum.
- By default, Pomo silences alarms after 10 seconds, dismisses finished timers after 30 seconds, and enables increased contrast. Saved preferences still apply.

### 🐛 Bug fixes

- Timers set with `until` now end at the exact minute you entered.
- The progress bar stays in sync when you add or subtract time.
- Pomo handles damaged saved settings and overdue alarms more reliably when you reopen the app.

## [1.1.1](https://github.com/julhoang/pomo/releases/tag/v1.1.1)

### ✨ New features

- Enter full unit names or combine units, as in `1 hour 30 minutes`, `1m30s`, or `167h59m59s`.
- Set deadlines in 24-hour time, such as `until 15:30`. AM/PM times still work.

### 🐛 Bug fixes

- The recent timer label keeps the same text size for seconds, minutes, and hours, even when long presets crowd the row.

## [1.1.0](https://github.com/julhoang/pomo/releases/tag/v1.1.0)

### ✨ New features

- Choose from eight alarm sounds and preview them in Settings.
- Choose whether the floating display reappears when you start or restart a timer.
- Pomo checks GitHub daily for new releases. You can turn off automatic checks or check manually in Settings. You still download and install updates yourself.

### 🔧 Improvements

- **Quitting Pomo now stops a running timer.** Paused timers stay paused when you reopen the app.
- The floating display appears by default on fresh installs.

### 🐛 Bug fixes

- Pomo restores the floating display’s position and keeps the dropdown aligned with the menu bar icon at launch.

## [1.0.1](https://github.com/julhoang/pomo/releases/tag/v1.0.1)

### 🔧 Improvements

- The Mac app icon now matches the website.
- Download links on the website and in the installation guide now point to the latest release.

## [1.0.0](https://github.com/julhoang/pomo/releases/tag/v1.0.0)

First public source release for macOS 13 and later.

### ✨ New features

- Start a countdown from a duration, a local end time, a preset, or your last timer.
- Open Pomo from any app with a customizable global shortcut.
- Follow the countdown in the menu bar or a movable floating display.
- Keep timers on schedule across sleep and relaunch.
- Adjust alarm volume, automatic silencing, and dismissal in Settings.
