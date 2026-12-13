<h1 align="center">Pomo</h1>

<p align="center">
  A macOS menu bar timer for focus sessions, coffee breaks, and everyday reminders.
</p>

<p align="center">
  <img src=".github/images/main-menu.png" width="320" align="middle" alt="Pomo timer with 4 minutes and 32 seconds left and controls to pause, restart, or cancel">
  &nbsp; &nbsp;
  <img src=".github/images/floating-panel.png" width="98" align="middle" alt="Floating countdown showing 04:32">
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#start-a-timer">Start a timer</a> ·
  <a href="USER_GUIDE.md#keyboard-shortcuts">Keyboard shortcuts</a> ·
  <a href="USER_GUIDE.md">User guide</a>
</p>

## Highlights

- **Type a duration or a deadline.** Enter `25m`, `1h30`, or `until 3pm` and preview when the timer will end.
- **Repeat your routine.** Save up to four presets or start your last timer again with ⌘R.
- **Keep time in sight.** Glance at the menu bar or drag a floating countdown anywhere on screen.
- **Pick up where you left off.** Timers stay on schedule through sleep. Quitting Pomo stops a running timer. If time runs out while your Mac sleeps, Pomo alerts you on wake.

Timers work offline. Pomo checks GitHub daily for updates unless you turn this off in Settings. No accounts or analytics.

## Install

[**Download Pomo for Mac**](https://github.com/julhoang/pomo/releases/latest/download/Pomo.dmg) · [SHA-256 checksum](https://github.com/julhoang/pomo/releases/latest/download/Pomo.dmg.sha256)

Requires **macOS 13 or later** on Apple Silicon or Intel. Open the DMG, drag **Pomo** into **Applications**, then open it from Finder.

**First launch:** This build is ad hoc signed and has not been notarized by Apple. If macOS can’t verify the developer, follow [Apple’s guidance](https://support.apple.com/en-us/102445). Only if you trust the download and have verified it, choose **System Settings → Privacy & Security → Open Anyway**. Stop if macOS reports malware or damage.

### Build from source

You’ll need Apple Command Line Tools with Swift 5.9 or later and Python 3.

Download and unzip this repository or clone it. Open Terminal in the project folder and run the build script.

```sh
Scripts/build-app.sh
```

The script builds Pomo and installs it in **Applications**, replacing any previous copy. Quit Pomo if it’s running, then open **Applications → Pomo** in Finder.

## Start a timer

1. Click Pomo in the menu bar or press **Control + Option + T**.
2. Type `25` for 25 minutes and press **Return**. For a one-click start, choose a preset instead.
3. Press **Escape** to close the panel. The countdown continues in the menu bar.

When time’s up, choose **Stop**, **Restart**, or **+5 min**. Open **… → Settings** to change your presets, alarm volume, or global shortcut.

[Explore the floating display](USER_GUIDE.md#floating-display) · [Customize Pomo](USER_GUIDE.md#settings) · [Troubleshoot the menu bar](USER_GUIDE.md#cant-find-the-timer)

## Project

[Contributing](CONTRIBUTING.md) · [Performance reports](CONTRIBUTING.md#performance-reports) · [Changelog](CHANGELOG.md) · [Report a vulnerability](SECURITY.md) · [![CI](https://github.com/julhoang/pomo/actions/workflows/ci.yml/badge.svg)](https://github.com/julhoang/pomo/actions/workflows/ci.yml)

Pomo is released under the [MIT License](LICENSE). The bundled Inter font is distributed under the [SIL Open Font License](Sources/Pomo/Fonts/LICENSES.txt).
