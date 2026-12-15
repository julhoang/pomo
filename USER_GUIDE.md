# Pomo user guide

[Back to Pomo](README.md)

## Getting started

1. Click Pomo in the menu bar to open the timer.
2. Type a duration such as `25s`, `10m`, `1h30`, or `1 hour 30 minutes`. For a deadline, type `until 3pm` or `until 15:30`.
3. Press **Return** or click **Start**. A preset or the recent-duration pill starts immediately.

Type `4m30` for 4 minutes and 30 seconds or `1h4m30` for 1 hour, 4 minutes and 30 seconds. You can type minutes such as `25`, `90` or `1.5`, or a time such as `04:32` (4 minutes, 32 seconds) or `1:30:00` (1 hour, 30 minutes). Typed durations support one second through seven days. Press **Return** to start or **Escape** to close the panel. The hint previews the duration and end time. For example, both `90m` and `1h30` show `1 hr 30 min`. If the duration is too short or too long, the hint shows the applicable limit.

Use **Pause** to stop the countdown temporarily and **Resume** to continue. **Restart** runs the original duration again; **Cancel** returns to time entry. A progress bar tracks elapsed time.

When time is up, the alarm optionally sounds and the floating display shows **Stop**. The menu bar panel stays closed unless it is already open. Click **Stop** to dismiss the alarm, **Restart** to run the timer again, or **+5 min** to start another five minutes. If your Mac was asleep when the timer ended, it alerts you on wake.

## Floating display

The floating display is visible by default on a fresh install. If you hide it with **⌘F** or the **…** menu, it reappears when you start or restart a timer. Resuming a paused timer leaves it hidden.

For manual control, turn off **Show when a timer starts** under **Floating display** in Settings. This leaves the current display visible or hidden until you toggle it yourself.

Click the countdown to start, pause or resume. Paused digits dim, and the pill expands to show **Stop** when time is up. Drag it to move it, double-click it to open the main timer, or right-click it for timer controls.

Right-click the floating display and choose **Start Timer** to see your enabled presets and recent custom duration. Selecting one starts it immediately and replaces any running or paused timer.

## Settings

Open **… → Settings** to customize Pomo.

- Up to four timer presets (5, 10, 25 and 45 minutes by default). Clear a field or right-click it and choose **Clear preset** to hide that slot. The first three enabled presets appear as pills; all enabled presets and the recent duration appear in the **…** menu.
- Under **When time is up**, turn on **Play sound** and choose Classic (default), Bloom, Drop, Wood, Crystal, Zen, Pulse, or Ripple. Pomo remembers your selection.
- Click the play button beside **Alarm sound** or release the volume slider to preview the sound at the current volume.
- **Silence after** is on by default and mutes the alarm after 10 seconds (adjustable from 1–300 seconds).
- **Dismiss after** is on by default and closes the finished timer after 30 seconds (adjustable from 1–300 seconds). It also silences any remaining alarm.
- Compact clock icon or countdown text (such as `10:00`) in the menu bar.
- Floating display font size (20–72 pt, 20 pt by default). The pill and controls resize automatically.
- Floating display opacity (25–100%, 100% by default).
- **Increase contrast** is on by default.
- Launch at login.

Move the app to Applications before enabling launch at login. macOS may ask you to approve it in **System Settings → General → Login Items**.

## Updates

Pomo checks GitHub for new releases at launch and then once a day while open, skipping checks made within the last 24 hours. These requests include no timer data. In **Settings → General → Updates**, you can turn off automatic checks or choose **Check Now** anytime.

When a newer version is available, open the idle timer and choose **Download**. Dismissing the notice hides it for that version only. In Settings, **Update Now** downloads the same disk image. Once your timer is done, quit Pomo, open the downloaded DMG, drag Pomo into Applications, choose Replace, and reopen Pomo.

If an update check fails, Pomo keeps the last available update in Settings. Choose **Try again** to check for a newer version or **Update Now** to download the one shown.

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
| **⌘ Q** | Quit Pomo and stop the running timer. |
| **Return** | Start a typed duration. |
| **Escape** | Close the timer panel and discard any draft. A running timer continues. |

Time adjustments keep paused timers paused. Only the open-panel shortcut is global.

## Can’t find the timer?

Open Pomo again from Applications to reveal the running timer. If the menu bar item is hidden, the panel can still open near the top-right corner of your screen.

On a Mac with multiple displays, check the other display’s menu bar. If the menu bar is crowded, choose **compact** in Settings or free up space by hiding other menu bar items.

## Installation

If you used a development build with the identifier `app.pomo.mac`, finish your timer and quit that copy before upgrading. The public build uses `io.github.julhoang.pomo` and starts with fresh preferences. Reconfigure your presets, shortcuts, and launch at login after the upgrade.

[**Download Pomo for Mac**](https://github.com/julhoang/pomo/releases/latest/download/Pomo.dmg) · [SHA-256 checksum](https://github.com/julhoang/pomo/releases/latest/download/Pomo.dmg.sha256)

Requires **macOS 13 or later** on Apple Silicon or Intel. Open the DMG, drag **Pomo** into **Applications**, then open it from Finder.

**First launch:** This build is ad hoc signed and has not been notarized by Apple. If macOS can’t verify the developer, follow [Apple’s guidance](https://support.apple.com/en-us/102445). Only if you trust the download and have verified it, choose **System Settings → Privacy & Security → Open Anyway**. Stop if macOS reports malware or damage.

To verify the download, save both files to Downloads and run the following in Terminal.

```sh
cd ~/Downloads && shasum -a 256 -c Pomo.dmg.sha256
```

Look for `OK`. If verification fails, discard the download.

### Build from source

Run `Scripts/build-app.sh` from the project root to build, sign and install the release in `/Applications/Pomo.app`. The script verifies the staged copy before replacing an existing Pomo bundle. It leaves running apps alone. Quit any running copy and open **Pomo** from **Applications** in Finder to use the update.

Use `Scripts/build-app.sh --force` to quit the installed copy after the new build passes verification. If Pomo hasn’t quit after three seconds, the installer forces it to close before replacing it. Reopen Pomo from Applications in Finder.

Use `Scripts/build-app.sh --no-install` for a release in `dist/Pomo.app` only. Debug builds (`Scripts/build-app.sh debug`) also stay in `dist`. Neither option works with `--force`.

### Development checks

Run `Scripts/test.sh` for timer logic. After building, run `dist/Pomo.app/Contents/MacOS/Pomo --smoke` for native window checks. Smoke tests use an offscreen button and never register a menu bar item. Screenshot mode (`--render DIRECTORY`) also skips registration.

For normal use, launch from Finder. Running the executable directly or using `swift run Pomo` from a development host can cause Control Center to group Pomo under that host. Builds and checks leave existing Control Center preferences untouched.
