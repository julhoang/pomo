# Pomo

A small macOS menu bar timer for focused work, breaks and everyday reminders. Set a duration, start the countdown and get back to what you were doing.

## Features

- **Always close by.** Check the countdown in your menu bar or keep a floating timer on screen.
- **Quick to set.** Type a duration or start a customizable preset.
- **Easy to control.** Pause, resume, restart or cancel with a click.
- **Remembers your timer.** Running timers stay on schedule across sleep and relaunch. Paused timers stay paused.
- **An alarm you control.** Adjust the volume and optionally mute it automatically after five seconds.
- **Fits your Mac.** Light and dark appearance, compact or expanded menu bar display, increased contrast and launch at login.
- **Private by default.** No accounts, analytics or network requests. Your timer and settings stay on your Mac.

## Installation

Requires **macOS 13 or later**.

Run `Scripts/build-app.sh` from the project root to build, sign and install the release in `/Applications/Pomo.app`. The script verifies the staged copy before replacing an existing Pomo bundle. It leaves running apps alone. Quit any running copy and open **Pomo** from **Applications** in Finder to use the update.

Use `Scripts/build-app.sh --no-install` for a release in `dist/Pomo.app` only. Debug builds (`Scripts/build-app.sh debug`) also stay in `dist`.

### Development checks

Run `Scripts/test.sh` for timer logic. After building, run `dist/Pomo.app/Contents/MacOS/Pomo --smoke` for native window checks. Smoke tests use an offscreen button and never register a menu bar item. Screenshot mode (`--render DIRECTORY`) also skips registration.

For normal use, launch from Finder. Running the executable directly or using `swift run Pomo` from a host like Orca can cause Control Center to group Pomo under that host. Builds and checks leave existing Control Center preferences untouched.

## Getting started

1. Click Pomo in the menu bar to open the timer.
2. Type a time, such as `25s`, `10m`, `1h30` or `until 3pm`.
3. Press **Return** or click **Start**. A preset or the recent-duration pill starts immediately.

You can type minutes such as `25`, `90` or `1.5`, or a time such as `04:32` (4 minutes, 32 seconds) or `1:30:00` (1 hour, 30 minutes). Typed durations support one second through seven days. Press **Return** to start or **Escape** to close the panel. The hint previews the duration and end time.

Use **Pause** to stop the countdown temporarily and **Resume** to continue. **Restart** runs the original duration again; **Cancel** returns to time entry. A progress bar tracks elapsed time.

When time is up, the alarm optionally sounds and the floating display shows **Stop**. The menu bar panel stays closed unless it is already open. Click **Stop** to dismiss the alarm, **Restart** to run the timer again, or **+5 min** to start another five minutes. If your Mac was asleep when the timer ended, it alerts you on wake.

## Floating display

Open the **…** menu and choose **Show Floating Display** to keep the countdown visible while you work.

Click the countdown to start, pause or resume. Paused digits dim, and the pill expands to show **Stop** when time is up. Drag it to move it, double-click it to open the main timer, or right-click it for timer controls.

## Settings

Open **… → Settings** to customize:

- Up to four timer presets (5, 10, 25 and 45 minutes by default). Clear a field or right-click it and choose **Clear preset** to hide that slot. The first three enabled presets appear as pills; all enabled presets and the recent duration appear in the **…** menu.
- Alarm sound on/off and volume, with a short preview when you release the volume slider.
- Optional **Silence after** sound limit (1–300 seconds, 5 seconds by default).
- Optional **Dismiss after** delay for the finished timer (1–300 seconds, 10 seconds by default). This also silences the alarm.
- Compact clock icon or countdown text (such as `10:00`) in the menu bar.
- Floating display font size (20–72 pt, 20 pt by default). The pill and controls resize automatically.
- Floating display opacity (25–100%, 100% by default).
- Increased contrast.
- Launch at login.

Move the app to Applications before enabling launch at login. macOS may ask you to approve it in **System Settings → General → Login Items**.

## Keyboard shortcuts

Open **Settings → Shortcuts** to see every shortcut. Click the global shortcut and press Control or Option with a letter or number to change it. You can include Shift or Command. Click × to disable it or Reset to restore the default.


| Shortcut | Action |
| --- | --- |
| **⌃⌥T** | Open Pomo from any app while Pomo is running. |
| **⌘1–⌘4** | Start the corresponding preset slot from Settings while the timer panel has focus. Empty slots are skipped without renumbering. |
| **⌘R** | Start the recent duration while the timer panel has focus. |
| **⇧⌘R** | Restart the timer at its original duration. |
| **⌘⌫** | Cancel the timer. |
| **⌘F** | Show or hide the floating display. |
| **⌘+** or **⌘=** | Add five minutes, or start five minutes after the alarm sounds. |
| **⌘−** | Subtract five minutes. The timer finishes if five minutes or less remain. |
| **Space** | Start, pause, resume or dismiss the alarm while the timer panel has focus and you are not typing. |
| **⌘ ,** | Open Settings. |
| **⌘ Q** | Quit Pomo. |
| **Return** | Start a typed duration. |
| **Escape** | Close the timer panel and discard any draft. A running timer continues. |

Time adjustments keep paused timers paused. Only the open-panel shortcut is global.

## Can’t find the timer?

Open Pomo again from Applications to reveal the running timer. If the menu bar item is hidden, the panel can still open near the top-right corner of your screen.

On a Mac with multiple displays, check the other display’s menu bar. If the menu bar is crowded, choose **compact** in Settings or free up space by hiding other menu bar items.
