# Contributing to Recto

Thanks for your interest in Recto! This guide explains how to report a problem, build the app and propose a change. By taking part, you agree to the [code of conduct](CODE_OF_CONDUCT.md).

You may write issues and pull requests in English or French.

## Report a bug or suggest an idea

Use [GitHub issues](https://github.com/mguyard/Recto/issues/new/choose): a form guides you for bugs and feature requests. First search the [existing issues](https://github.com/mguyard/Recto/issues?q=is%3Aissue) to avoid duplicates.

> [!IMPORTANT]
> When you attach a sample of analyzed text (signature, business card…), **replace the real data**: names, e-mails, numbers, addresses. An issue is public.

## Set up your Mac

- Mac with Apple silicon, macOS 26 Tahoe or later.
- **Xcode 26** or later, from the App Store, then:
  ```bash
  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
  ```
- **[XcodeGen](https://github.com/yonaskolb/XcodeGen)**, which generates the Xcode project:
  ```bash
  brew install xcodegen
  ```

Then:

```bash
git clone https://github.com/mguyard/Recto.git
cd Recto
xcodegen                   # creates Recto.xcodeproj from project.yml
git config core.hooksPath .githooks   # runs Scripts/check.sh before each push
open Recto.xcodeproj
```

`Recto.xcodeproj` is not tracked by git: you can regenerate it at any time with `xcodegen`. **Never edit it by hand**: change `project.yml`, then run `xcodegen` again. Swift files added to `Sources/Recto` are picked up automatically.

## Signing: keep permissions across builds

By default, the app is signed locally (ad hoc). It runs without a developer account, but macOS asks for Accessibility access again after every build. To avoid this, sign with a stable certificate.

**Option 1: Apple Development certificate** (free, with an Apple account). Xcode › Settings › Accounts, add your account, then "Manage Certificates" › "+" › Apple Development.

**Option 2: "Recto Code Signing" self-signed certificate** (no Apple account needed). You create it once, in the login keychain, valid for 10 years:

```bash
./Scripts/create-signing-cert.sh    # macOS asks for your password to trust it
```

Then declare the certificate in `Packaging/Local.xcconfig` (ignored by git), and run `xcodegen` again:

```
CODE_SIGN_STYLE = Manual
CODE_SIGN_IDENTITY = Recto Code Signing
DEVELOPMENT_TEAM =
```

With an Apple Development certificate, set `Apple Development` as the identity and add your Team ID. `Scripts/build-app.sh` detects the available certificate on its own, in this order: Developer ID, Apple Development, Recto Code Signing.

> [!CAUTION]
> The certificate's private key **never** goes into git: any app signed with it would inherit the permissions granted to Recto.

## Run the app from Xcode

**⌘R** builds the app and runs it under the debugger. Breakpoints, the console and Instruments work as for any other app.

- **"Recto" scheme**: the interface follows the system language.
- **"Recto EN" scheme**: the interface is forced to English, to check the translations.
- **Previews**: open `Sources/Recto/UI/Previews.swift`, then the canvas (⌥⌘↩). Each screen is shown with sample data, without launching the app or touching your contacts.

Good to know:

- **Recto Dev, alongside the installed version.** The Debug build is called **Recto Dev** (`com.mguyard.recto.debug`) and can run at the same time as Recto installed from the .dmg:
  - its own settings and permissions (it appears as "Recto Dev" in System Settings);
  - its own service, "Create Contact with Recto Dev";
  - its own default shortcuts, with an extra ⌥: **⌃⌥⌘C**, **⌃⌥⌘X**, **⌃⌥⌘K**;
  - a small hammer on its menu bar icon;
  - no registration as a login item.

  The name comes from the `RECTO_DISPLAY_NAME` build setting (`project.yml`), used by `Info.plist`. The file itself is `Recto Dev.app` (`PRODUCT_NAME`): with two `Recto.app`, System Settings mixed up the two apps, and adding Recto Dev to Accessibility removed Recto's permission. Production builds (Release, `build-app.sh`) stay "Recto" and `Recto.app`.

  To grant a permission to Recto Dev, drag `Recto Dev.app` into the list in System Settings. Xcode builds it in a hidden folder: in Xcode, Product › Show Build Folder in Finder, then `Products/Debug`.
- **No Dock icon.** It is a menu bar app: its icon is at the top of the screen. Xcode's Stop button quits it.
- **Shortcuts actions.** The Shortcuts app only lists the actions of an app installed in `/Applications` or `~/Applications`. To test them, copy `Recto Dev.app` to `~/Applications` (its name differs from Recto's, so it replaces nothing), open it once, then search for "Recto" in the Shortcuts action library. Delete the copy afterwards: each copy adds its own entry to the Services menu.
- **Opening `Package.swift`** in Xcode allows a simple build check, but the resulting binary is not a real app (no Info.plist, no translations, no icon): Contacts and the Services menu do not work.

From the command line:

```bash
xcodebuild -project Recto.xcodeproj -scheme Recto -configuration Debug build
```

## Tests

The tests cover the analysis: local rules, the AI safeguard and the merge with the local rules, contact QR codes, phone numbers, countries, and a set of sample signatures. They also cover the queue of cards waiting for review: file format, conversion to and from a card, and the rules of **Approve All Without Duplicates**. They use [Swift Testing](https://developer.apple.com/documentation/testing) and run with SwiftPM, without launching the app or touching your contacts:

```bash
swift test
```

They are in `Tests/RectoTests/`. A bug fix in the analysis comes with a test that reproduces the bug.

**Sample signatures.** `Tests/RectoTests/Signatures/` holds one fictitious signature per `.txt` file (France, Belgium, Switzerland, Germany, UK, US, Spain, Italy, attendee list). `SignatureCorpusTests.swift` runs each through the local analysis and checks the expected result: to add one, drop the file, then describe what you expect in `expectations`. A signature that Recto reads badly is the best bug report: add it to this folder.

**MCP server.** The logic of the tools (`MCPQueueClient`) and the queue files are covered by `swift test`. To try the whole chain, run Recto Dev, turn on **Settings › MCP**, then point an MCP client at `Recto Dev.app/Contents/MacOS/recto-mcp` (the configuration to copy is in the same pane, under the name `recto-dev`), or the [MCP Inspector](https://modelcontextprotocol.io/docs/tools/inspector). Recto Dev has its own queue folder (`~/Library/Application Support/com.mguyard.recto.debug/Queue`), separate from the installed Recto.

**Examples are always fictitious**: made-up names, e-mails, numbers and addresses.

## Check before pushing

```bash
./Scripts/check.sh              # tests, translations, READMEs, Release build (about a minute)
./Scripts/check.sh --no-build   # without the Xcode build
```

The script runs `swift test`, `check-l10n.py`, checks that `README.md` and `README.fr.md` have the same sections, then builds in Release (in a temporary folder, deleted afterwards) and fails on any warning in Recto's code. With `git config core.hooksPath .githooks`, it runs automatically before each `git push`; `git push --no-verify` skips it when really needed. There is no CI build: this script is the check.

## Build and install the full app

```bash
./Scripts/build-app.sh --install
```

The script builds in Release, assembles `Recto.app` (Info.plist, translations, icons), signs it, **moves** it to `~/Applications`, then launches it. It leaves no copy in `dist/`: macOS adds an entry to the Services menu for every copy of the app it finds.

| Command | Result |
|---|---|
| `./Scripts/build-app.sh` | `dist/Recto.app` |
| `./Scripts/build-app.sh --install` | installs to `~/Applications` and launches the app |
| `./Scripts/build-app.sh --dmg` | `dist/Recto-<version>.dmg` |

Publishing releases is described in [docs/RELEASING.md](docs/RELEASING.md).

## Code layout

```
Sources/Recto/
  App/        launch, central controller, settings, translations, Shortcuts actions, update check
  Analysis/   local rules, Apple Intelligence, phone numbers, countries
  Capture/    global shortcuts, reading the selection, OCR
  Contacts/   accounts, groups, duplicates, merge, undo, logo
  Model/      contact card draft, field catalog
  UI/         contact card, search, settings, welcome tour (Onboarding/), effects, Xcode previews
Sources/RectoExchange/  files of the queue, shared by Recto and recto-mcp (Foundation only, no UI)
Sources/RectoMCP/       recto-mcp, the MCP server (stdio, official Swift SDK), copied into Recto.app/Contents/MacOS
Tests/RectoTests/  analysis and queue tests (swift test), sample signatures in Signatures/
Packaging/    Info.plist, entitlements, signing (.xcconfig), icons, translations
Scripts/      check.sh, build-app.sh, release.sh (+ homebrew-cask.sh), create-signing-cert.sh, check-l10n.py, make_icon_layers.py
.githooks/    pre-push (runs Scripts/check.sh)
docs/         release publishing, icon
project.yml   Xcode project description (XcodeGen)
Package.swift Swift package, used by build-app.sh
```

The app version is set in a single place: `MARKETING_VERSION` in `project.yml`.

## Project rules

A change must respect these principles, which define Recto:

- **Frugality.** The app runs all the time: nothing must run while idle (no timer, no monitoring, no network). Whatever an analysis needs is created on demand and released when the contact card closes.
- **The AI makes nothing up.** Every value suggested by the model is checked against the source text (`TextTools.isGrounded`).
- **Everything stays on the Mac.** No data is sent anywhere. The only network access, optional, is the company logo, fetched from the company's own website (the email domain, or the site it redirects to).
- **Contacts.** Read only the requested keys (`ContactsService.keys`).
- **Code comments in French.**

### Translations

All interface strings go through `L10n.t("English text")` or `L10n.f(...)`: the key is the English text. After any addition, translate it in `Packaging/Localization/fr.lproj/Localizable.strings`, then check:

```bash
python3 Scripts/check-l10n.py --fix-en    # must report 0 problems
```

To add a language, copy `fr.lproj` (for example to `de.lproj`), translate the values, then add the language code to `CFBundleLocalizations` in `Packaging/Info.plist`.

### Icon

See [docs/ICON.md](docs/ICON.md).

## Propose a change

1. Fork the repository and create a branch from `main` (`feat/fuzzy-search`, `fix/belgian-numbers`…).
2. Before opening the pull request, check that:
   - `./Scripts/check.sh` passes (build without warnings, tests, translations, READMEs);
   - you have tested the changed case in the app (Debug build or `build-app.sh --install`).
3. Open a pull request against `main` and fill in the template.

**Commit messages and PR titles** are in English, in [Conventional Commits](https://www.conventionalcommits.org/en/) format:

```
<type>: <description>
```

Types: `feat` (feature), `fix` (bug fix), `docs`, `refactor`, `perf`, `test`, `chore`, `ci`.

The PR title is checked automatically, and its type sets the label that sorts the change in the notes of the next release. On a pull request from a fork, the check can't add the label: the maintainer adds it.
