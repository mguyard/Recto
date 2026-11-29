<p align="center">
  <img src="Packaging/Icon/AppIcon.svg" width="160" alt="Recto icon" />
</p>

<h1 align="center">Recto</h1>

<p align="center">
  <strong>Select an email signature, a business card or a list of attendees:<br />
  Recto turns it into a contact card, ready to check.</strong>
</p>

<p align="center">
  🇬🇧 <strong>English</strong> · 🇫🇷 <a href="README.fr.md">Français</a>
</p>

<p align="center">
  <a href="https://github.com/mguyard/Recto/releases/latest"><img src="https://img.shields.io/github/v/release/mguyard/Recto?label=version&color=6D55F0" alt="Latest version" /></a>
  <a href="https://github.com/mguyard/Recto/releases/latest"><img src="https://img.shields.io/github/release-date/mguyard/Recto?label=released&color=6D55F0" alt="Latest release date" /></a>
  <a href="https://github.com/mguyard/Recto/releases"><img src="https://img.shields.io/github/downloads/mguyard/Recto/total?label=downloads&color=6D55F0" alt="Downloads" /></a>
</p>
<p align="center">
  <img src="https://img.shields.io/badge/macOS-26%20Tahoe%2B-5A86FF?logo=apple&logoColor=white" alt="macOS 26 Tahoe or later" />
  <img src="https://img.shields.io/badge/chip-Apple%20Silicon-5A86FF" alt="Mac with Apple silicon" />
  <img src="https://img.shields.io/github/languages/top/mguyard/Recto?color=F05138&logo=swift&logoColor=white" alt="Main language" />
  <img src="https://img.shields.io/badge/AI-100%25%20on%20your%20Mac-A447D6" alt="Fully on-device analysis" />
  <a href="LICENSE"><img src="https://img.shields.io/github/license/mguyard/Recto?color=A447D6" alt="GPL-3.0 license" /></a>
</p>
<p align="center">
  <a href="https://github.com/mguyard/Recto/issues?q=is%3Aissue+is%3Aopen+label%3Abug"><img src="https://img.shields.io/github/issues-search/mguyard/Recto?query=is%3Aissue%20is%3Aopen%20label%3Abug&label=open%20bugs&color=d73a4a" alt="Open bugs" /></a>
  <a href="https://github.com/mguyard/Recto/issues"><img src="https://img.shields.io/github/issues/mguyard/Recto?label=issues" alt="Open issues" /></a>
  <a href="https://github.com/mguyard/Recto/pulls"><img src="https://img.shields.io/github/issues-pr/mguyard/Recto?label=PRs" alt="Open pull requests" /></a>
  <a href="https://github.com/mguyard/Recto/commits/main"><img src="https://img.shields.io/github/last-commit/mguyard/Recto?label=last%20commit" alt="Last commit" /></a>
</p>

<p align="center">
  <a href="https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg">
    <img src="https://img.shields.io/badge/Download-Recto.dmg-6D55F0?style=for-the-badge&logo=apple&logoColor=white" alt="Download Recto.dmg" />
  </a>
  <br />
  <sub>Latest version · <a href="https://github.com/mguyard/Recto/releases">All versions and what's new</a></sub>
</p>

---

Recto lives in the menu bar. Select text in any app (an email, a web page, a PDF) and press **⌃⌘C**: a contact card opens, already filled in. You check it, you save it, it's in Contacts.

The analysis runs **entirely on your Mac**, with Apple Intelligence and macOS text recognition. Nothing is sent over the internet.

The interface is available in English and French.

<p align="center">
  <img src="docs/images/card-en.png" width="380" alt="A contact card filled in by Recto from an email signature: name, job title, department and company, ready to save to Contacts" />
  <img src="docs/images/people-en.png" width="380" alt="An email header with four people: Recto found four people and offers to save four contacts" />
</p>

## Contents

- [Installation](#installation)
- [Getting started](#getting-started)
- [Features](#features)
- [Shortcuts](#shortcuts)
- [Settings](#settings)
- [Privacy](#privacy)
- [Troubleshooting](#troubleshooting)
- [Updating or uninstalling](#updating-or-uninstalling)
- [Contributing](#contributing)

## Installation

**Requirements:** a Mac with Apple silicon (M1 or later) running macOS 26 Tahoe or later. Apple Intelligence is recommended (System Settings › Apple Intelligence & Siri); without it, Recto works with its local analysis only.

1. [Download `Recto.dmg`](https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg), open it and drag **Recto** onto the **Applications** folder.
2. Open Recto. macOS blocks it the first time, because the app is not notarized by Apple:
   open **System Settings › Privacy & Security**, scroll down to the message about Recto and click **Open Anyway**. You only need to do this once.
3. The Recto icon appears in the menu bar, at the top of the screen. The app has no Dock icon.

**With [Homebrew](https://brew.sh):**

```bash
brew tap mguyard/tap
brew trust --cask mguyard/tap/recto   # Homebrew asks you to trust casks from outside its official repository
brew install --cask recto
```

Step 2 still applies the first time you open it.

> [!NOTE]
> Recto is signed, but not notarized by Apple (notarization requires a paid membership). That is what triggers the warning the first time you open it.

## Getting started

When it first opens, Recto shows its settings, on the **Permissions** tab. Three permissions are useful:

| Permission | What it is for | When |
|---|---|---|
| **Accessibility** | Read the text selected in other apps when you press the shortcut. | Required |
| **Contacts** | Save cards, list your accounts and groups, find duplicates. | Required |
| **Screen Recording** | Read an area of the screen (OCR). After allowing it, quit and reopen Recto. | Only for screen area capture |

Then:

1. Select an email signature, for example.
2. Press **⌃⌘C** (or right-click › **Services › Create Contact with Recto**).
3. The card opens and fills in live. Fix anything if needed, pick the account and group, then save.

From then on, Recto opens automatically when your Mac starts. To prevent this, uncheck **Open at login** in **Settings › General**.

## Features

### Capture

- **Selected text** in any app, with the shortcut or from the Services menu (right-click).
- **An area of the screen**, read by text recognition: ideal for an image, a video or an app that doesn't let you select text.
- **A business card photographed with your iPhone** (Continuity Camera), from the Recto menu.
- **The clipboard**, and **drag and drop** of text, an image, a PDF or a vCard onto the menu bar icon.

### Analysis

- An instant local analysis first finds emails, phone numbers, links and addresses.
- Apple Intelligence then refines names, job titles, departments, companies and addresses: the fields fill in live.
- **Safeguard:** a value suggested by the AI is kept only if it really appears in the text. Recto doesn't make anything up.
- **Several people** in one selection (an email thread, a list of attendees): one card per person, to check or uncheck before saving.

### Card and saving

- **Phone numbers** recognized (mobile or landline), with the country deduced from the calling code, the address, the domain (.fr, .de…) or your default country. International format (+33 6 12 34 56 78) as an option.
- **Fields** shown according to a template you choose; "Add Field" adds any other Contacts field.
- **Default account and group**, which you can change on each card. Only accounts already set up in Contacts are offered.
- **Duplicates** found by email, phone or name. The merge view shows every change (old → new), to approve one by one.
- **Extras:** cleanup of names in capitals and of honorifics, an "Added from…" date with the source app, the company logo as contact photo (off by default), a "Search on LinkedIn" button.

### Quick search

**⌃⌘K**, or a click on the icon, opens a search in your contacts, with call, message, email and copy actions.

## Shortcuts

| Action | Default shortcut |
|---|---|
| Analyze selection | **⌃⌘C** |
| Capture screen area | **⌃⌘X** |
| Search contacts | **⌃⌘K** |

You can change all three in **Settings › General**.

On the menu bar icon: a **click** opens the search, a **right-click** opens the menu (scan with iPhone, analyze clipboard, new empty card, settings…), and you can **drop** text, an image, a PDF or a vCard onto it.

## Settings

| Tab | What you set there |
|---|---|
| **General** | Shortcuts, Apple Intelligence and its maximum analysis time, open at login, interface language (English or French). |
| **Contacts** | Default account and group, phone number format and default country, name cleanup, "Added from" date, company logo. |
| **Fields** | The fields always shown on a new card. |
| **Permissions** | The status of each macOS permission, with a button to grant it. |

## Privacy

- **Everything stays on your Mac.** The analysis uses the on-device Apple Intelligence model and macOS text recognition. No text and no contact is sent anywhere.
- **No network access, except one option.** Only the "company logo" option, off by default, downloads a logo, and only from the company's own website (the domain of its email address). Personal domains such as gmail.com are ignored.
- **No analytics, no telemetry**, no background update check.
- **Lightweight:** when idle, Recto runs no timer and watches nothing. What an analysis needs is created on demand and released when the card closes.
- **Contacts:** Recto reads only the fields it needs. The Note field is not accessible (Apple reserves it for apps with a special entitlement).

## Troubleshooting

<details>
<summary><strong>"Create Contact with Recto" is missing from the Services menu</strong></summary>

Enable it in **System Settings › Keyboard › Keyboard Shortcuts › Services › Text**. If it isn't listed there either, quit and reopen Recto, then log out and back in.
</details>

<details>
<summary><strong>The service appears twice</strong></summary>

macOS adds an entry for each copy of `Recto.app` on your disk. Delete the extra copies (in Downloads, for example, or an old version still in a mounted disk image), then log out and back in.
</details>

<details>
<summary><strong>The shortcut does nothing</strong></summary>

Check that Recto is allowed in **System Settings › Privacy & Security › Accessibility**. After an update, macOS may ask for this permission again: remove Recto from the list with "−", then add it back. Also check that no other app uses the same shortcut; you can change it in **Settings › General**.
</details>

<details>
<summary><strong>Names and job titles are less accurate</strong></summary>

Apple Intelligence is probably unavailable: check that it is turned on in **System Settings › Apple Intelligence & Siri** and that its model has finished downloading. The **General** tab of Recto's settings shows whether it is available. Without it, emails, phone numbers and addresses stay reliable.
</details>

<details>
<summary><strong>Screen area capture shows a blank screen</strong></summary>

Allow Recto in **System Settings › Privacy & Security › Screen Recording**, then quit and reopen Recto.
</details>

Something else? [Open an issue](https://github.com/mguyard/Recto/issues/new/choose).

## Updating or uninstalling

**Updating:** with Homebrew, run `brew upgrade`. Otherwise, download the [latest version](https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg), quit Recto (menu › Quit Recto) and replace the app in Applications. Recto doesn't check for updates itself: watch the [releases](https://github.com/mguyard/Recto/releases) (*Watch › Custom › Releases* on GitHub) to be notified.

**Uninstalling:** with Homebrew, `brew uninstall --zap --cask recto` removes the app and its settings; then do step 3 below. Otherwise:

1. In Recto's settings, uncheck **Open at login**, then quit Recto.
2. Move `Recto.app` to the Trash.
3. Remove Recto from **System Settings › Privacy & Security**: Accessibility, Contacts and Screen Recording.
4. To also erase its settings, run in Terminal: `defaults delete com.mguyard.recto`

The contacts you saved stay in Contacts.

## Contributing

Bug reports and ideas are welcome, in English or French: [open an issue](https://github.com/mguyard/Recto/issues/new/choose). To build the app or propose a change, read the [contributing guide](CONTRIBUTING.md). Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md).

## License

Recto is released under the [GNU GPL v3](LICENSE).
