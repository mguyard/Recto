## Description

<!-- What this pull request changes, and why. -->

Related issue: <!-- "Closes #123" closes the issue on merge -->

## Type of change

- [ ] 🐞 Bug fix (`fix`)
- [ ] ✨ New feature (`feat`)
- [ ] ♻️ Refactoring, no visible change (`refactor`)
- [ ] ⚡ Performance (`perf`)
- [ ] 📝 Documentation (`docs`)
- [ ] 🔧 Tooling, scripts, CI (`chore` / `ci`)

<!-- The PR title follows Conventional Commits: "fix: Belgian numbers not recognized". -->

## How to test

<!-- The steps to check the change in the app. For the analysis: a sample text, with fictitious data. -->

1.
2.

## Screenshots

<!-- For any interface change: before / after, in French and in English if strings change. -->

## Checks

- [ ] The app builds without new warnings.
- [ ] I tested the change in the app (Debug build or `./Scripts/build-app.sh --install`).
- [ ] New strings go through `L10n`, are translated, and `python3 Scripts/check-l10n.py --fix-en` reports 0 problems.
- [ ] Nothing runs while idle, no data leaves the Mac, and values suggested by the AI are still checked against the source text.
- [ ] The documentation is up to date (README for users, CONTRIBUTING.md for development).
- [ ] No real personal data in the code, tests, screenshots or examples.
