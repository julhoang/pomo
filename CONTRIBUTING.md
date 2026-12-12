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
