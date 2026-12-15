<h1 align="center">Pomo</h1>

<p align="center">

  Start a timer from your Mac’s menu bar and keep the countdown in sight.

</p>

<p align="center">

  <img src=".github/images/main-menu.png" width="320" align="middle" alt="Pomo timer with 4 minutes and 32 seconds left and controls to pause, restart, or cancel">

  &amp;nbsp; &amp;nbsp;

  <img src=".github/images/floating-panel.png" width="98" align="middle" alt="Floating countdown showing 04:32">

</p>

<p align="center">

  <a href="https://github.com/julhoang/pomo/releases/latest/download/Pomo.dmg"><strong>Download for Mac</strong></a> ·
  <a href="#install">Install</a> ·
  <a href="#start-a-timer">Start a timer</a> ·
  <a href="USER_GUIDE.md#keyboard-shortcuts">Keyboard shortcuts</a> ·
  <a href="USER_GUIDE.md">User guide</a>

</p>

## Install

Pomo runs on **macOS 13 or later** on Apple Silicon and Intel Macs.

1. Click [**Download for Mac**](https://github.com/julhoang/pomo/releases/latest/download/Pomo.dmg). In Finder, open **Downloads** and double-click **Pomo.dmg**.
2. In the window that opens, drag **Pomo** onto the **Applications** folder.
3. In Finder, click **Applications** in the sidebar and double-click **Pomo**.

Look for Pomo’s timer icon in the menu bar at the top of your screen. If you see it, you’re ready to start a timer.

### If your Mac won’t open Pomo

If your Mac says it can’t verify the developer or check Pomo for malicious software, this warning is expected because Pomo isn’t signed by Apple. Allow it to open by following these steps.

1. Close the warning by clicking **Done**. Keep Pomo in Applications.
2. Open **Settings**, then choose **System Settings**.
3. Click **Privacy & Security** in the sidebar. Scroll down to **Security** on the right.
4. Find the message about **Pomo** and click **Open Anyway**. If you see **Open** first, click it, then choose **Open Anyway**.
5. Enter the password you use to sign in to your Mac if asked. Confirm that you want to open Pomo.

**Can’t find the button?** It appears for about an hour after you try to open Pomo. Double-click Pomo in Applications again, close the warning and return to **Privacy & Security**.

<details class="orca-details">
<summary>Optional: verify your download</summary>

Save [the SHA-256 checksum](https://github.com/julhoang/pomo/releases/latest/download/Pomo.dmg.sha256) next to `Pomo.dmg`. In Terminal, run the following command from that folder. If the check fails, discard the download.

```sh
shasum -a 256 -c Pomo.dmg.sha256
```

</details>

## Start a timer

1. Click the clock icon in the menu bar or press **Control + Option + T**.
2. Type `25` for 25 minutes and press **Return**, or click a preset to start it immediately.
3. Press **Escape** to close the panel. The countdown continues in the menu bar.

Pomo shows when the timer will end before you start it.

<details class="orca-details">
<summary>Supported timer formats</summary>

| Format                      | What to type                               | What it means                                        |
| --------------------------- | ------------------------------------------ | ---------------------------------------------------- |
| Plain minutes               | `25`, `1.5`                                | 25 minutes or 1 minute 30 seconds                    |
| One unit                    | `25s`, `5m`, `2h`, `1.5 hours`             | 25 seconds, 5 minutes, 2 hours, or 1 hour 30 minutes |
| Hours and minutes           | `1h30`, `1h30m`, `1 hour 30 minutes`       | 1 hour 30 minutes                                    |
| Minutes and seconds         | `1m30s`, `1 min 30 sec`                    | 1 minute 30 seconds                                  |
| Hours and seconds           | `1h5s`                                     | 1 hour 5 seconds                                     |
| Hours, minutes, and seconds | `1h30m15s`, `1 hour 30 minutes 15 seconds` | 1 hour 30 minutes 15 seconds                         |
| Colon duration              | `04:32`, `1:30:00`                         | 4 minutes 32 seconds or 1 hour 30 minutes            |
| 12-hour deadline            | `until 3pm`, `until 3:30 pm`               | The next 3:00 p.m. or 3:30 p.m.                      |
| 24-hour deadline            | `until 15:30`, `until 00:00`               | The next 3:30 p.m. or midnight                       |


Use `h`, `hr`, `hrs`, `hour`, or `hours` for hours. Minutes accept `m`, `min`, `mins`, `minute`, or `minutes`. Seconds accept `s`, `sec`, `secs`, `second`, or `seconds`.

Durations range from 1 second to 7 days. Use `until` for a time of day. For example, `15:30` alone means 15 minutes 30 seconds.

</details>

- **Keep the countdown in view.** Press **⌘F** in the timer panel to show or hide the floating display. Drag it wherever you want it.
- **Reuse a timer.** Press **⌘R** in the panel to start the recent duration. Open **… → Settings** to save up to four presets or change the alarm.
- **Step away.** If the timer ends while your Mac sleeps, Pomo alerts you when it wakes. Quitting Pomo stops a running timer.

[Explore the floating display](USER_GUIDE.md#floating-display) · [Customize Pomo](USER_GUIDE.md#settings) · [Troubleshoot the menu bar](USER_GUIDE.md#cant-find-the-timer)

Pomo works offline and uses no accounts or analytics. You can turn off daily update checks in Settings.

## Project

[Contributing](CONTRIBUTING.md) · [Performance reports](CONTRIBUTING.md#performance-reports) · [Changelog](CHANGELOG.md) · [Report a vulnerability](SECURITY.md) · ![CI](https://github.com/julhoang/pomo/actions/workflows/ci.yml/badge.svg)

### Build from source

Install the Apple Command Line Tools with Swift 5.9 or later and Python 3. Clone or unzip the repository, quit Pomo if it’s open, and run this command from the project folder.

```sh
Scripts/build-app.sh
```

The script installs Pomo in **Applications**, replacing any previous copy. Add `--no-install` to build `dist/Pomo.app` without installing it.

Pomo is released under the [MIT License](LICENSE). The bundled Inter font is distributed under the [SIL Open Font License](Sources/Pomo/Fonts/LICENSES.txt).
