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
- [Shortcuts app](#shortcuts-app)
- [MCP server](#mcp-server)
- [Settings](#settings)
- [Permissions](#permissions)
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
brew update                           # refreshes Homebrew's list of apps
brew tap mguyard/tap
brew trust --cask mguyard/tap/recto   # Homebrew asks you to trust casks from outside its official repository
brew install --cask recto
```

Step 2 still applies the first time you open it.

> [!NOTE]
> Recto is signed, but not notarized by Apple (notarization requires a paid membership). That is what triggers the warning the first time you open it.

### Beta version

To try the next features before they are released, install a beta instead of the stable version. It may contain bugs; see [Beta versions](#beta-versions) for updates, feedback and going back.

- **.dmg:** on the [Releases page](https://github.com/mguyard/Recto/releases), open the latest release marked "Pre-release", download its `Recto.dmg` and install it as above. It replaces the stable version, with the same settings and permissions.
- **Homebrew:**

  ```bash
  brew uninstall --cask recto                # only if the stable version is installed with Homebrew
  brew update
  brew tap mguyard/tap
  brew trust --cask mguyard/tap/recto@beta
  brew install --cask recto@beta
  ```

- **Recto already installed:** turn on **Receive beta versions** in **Settings › About**; Recto then announces betas.

## Getting started

When it first opens, Recto shows a short welcome tour: what it can do, the permissions to grant and the main settings, each with a live demo. Settings changed there apply right away. You can skip it, and show it again from **Settings › General › Welcome tour**. If Recto quits during the tour (for example when macOS asks to reopen it after you allow Screen Recording), the tour resumes at the same page next time. Four permissions are useful (details in [Permissions](#permissions)):

| Permission | What it is for | When |
|---|---|---|
| **Accessibility** | Read the text selected in other apps when you press the shortcut. | Required |
| **Contacts** | Save cards, list your accounts and groups, find duplicates. | Required |
| **Screen Recording** | Read an area of the screen (OCR). After allowing it, quit and reopen Recto. | Only for screen area capture |
| **Automation › Contacts** | Update, through the Contacts app, a card that has a note (every Exchange card does). macOS asks the first time. | Only when updating such a card |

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
- **QR codes**: when a card, an image or a PDF carries a contact QR code (vCard or MeCard), Recto uses its exact values, without analysis. A QR code with a link (LinkedIn profile, website) is added to the text.
- **The clipboard**, and **drag and drop** of text, an image, a PDF or a vCard onto the menu bar icon.

### Analysis

- An instant local analysis first finds emails, phone numbers, links and addresses.
- Apple Intelligence then refines names, job titles, departments, companies and addresses: the fields fill in live.
- **Safeguard:** a value suggested by the AI is kept only if it really appears in the text. Recto doesn't make anything up.
- **Several people** in one selection (an email thread, a list of attendees): one card per person, to check or uncheck before saving.
- **Later:** the yellow button of a card (or ⌘M) keeps it for later, even if you quit Recto or restart the Mac; an analysis in progress continues. The menu bar panel shows the five most recent cards waiting for review, and a notification tells you when one is ready. Beyond five, **Show All** opens the **Pending Cards** window: filters, **Reject Selected…**, and **Approve All Without Duplicates**, which saves in one go (and undoes in one go) every ready card whose person is not already in Contacts, or whose duplicate you already settled in the card. Select several cards (⌘-click, ⇧-click) to reject them together, or to approve only them with **Approve Selected**: the same rules apply. Double-click a card to review it. The red button of a card rejects it.

### Card and saving

- **Phone numbers** recognized (mobile or landline), with the country deduced from the calling code, the address, the domain (.fr, .de…) or your default country. International format (+33 6 12 34 56 78) as an option.
- **Fields** shown according to a template you choose; "Add Field" adds any other Contacts field.
- **Default account and group**, which you can change on each card. Only accounts already set up in Contacts are offered.
- **Duplicates** found by email, phone or name. The merge view shows every change (old → new), to approve one by one. When the person has linked cards in several accounts (iCloud and Exchange, for example), the card shows **Linked cards in …** and the **Account** menu at the bottom chooses the card to update, marked **(existing card)**: by default the one that holds the matching email or number, or else the one in your account. Choosing an account without a card creates a new card there. Main lines and fax numbers, shared by a whole company, are ignored; when only a phone number matches and the name differs, Recto suggests a new card rather than updating the existing one. The company logo fills in a missing photo; an existing photo is replaced only if you click **Replace photo with logo**, and **Restore original photo** brings it back until you save.
- **Cleaning up duplicates** (off by default, **Settings › Contacts › Cards of the same person in other accounts**). When you save a person who also has cards in other accounts (linked cards, or another contact with the same email or phone number; never on the name alone), Recto can delete those other cards and keep only the one you save: **Ask** lists them first, with **Open in Contacts**; **Delete** does it right away; **Keep** (the default) never deletes anything. The card then shows a **Combined card** with every value of every card and of the analyzed text, each with where it comes from: uncheck what you don't keep, values of the kept card included, and pick the value to keep from a menu when a field differs. Choosing in the **Account** menu an account where the person has no card moves them there. Nothing is deleted until the card is saved. Notes can't be carried over (Apple keeps them from apps). **Undo** restores the kept card and creates the deleted ones again, without their notes and no longer linked. Never for the assistant's cards, **Approve All** or Shortcuts.
- **Undo:** after saving, the confirmation offers **Undo** for a few seconds, and the Recto menu keeps the last save until the next one. Created contacts are deleted, updated cards get their previous values back; a card changed in Contacts in the meantime is left as is.
- **Extras:** cleanup of names in capitals and of honorifics, an "Added from…" date with the source app, the company logo as contact photo (off by default), a "Search on LinkedIn" button.

### Quick search

**⌃⌘K**, or a click on the icon, opens a search in your contacts, with call, message, email and copy actions.

## Shortcuts

| Action | Default shortcut |
|---|---|
| Analyze selection | **⌃⌘C** |
| Capture screen area | **⌃⌘X** |
| Search contacts | **⌃⌘K** |

You can change all three in **Settings › Shortcuts**.

On the menu bar icon: a **click** opens the search, a **right-click** opens the menu (scan with iPhone, analyze clipboard, new empty card, settings…), and you can **drop** text, an image, a PDF or a vCard onto it.

## Shortcuts app

Recto adds four actions to the Shortcuts app (search for "Recto" in the action list):

| Action | What it does |
|---|---|
| **Create Contact from Text** | Opens a Recto card filled from the text, to review before saving. |
| **Create Contact from Image or File** | Reads a business card photo, a screenshot, a PDF or a vCard (text and QR codes, read on the Mac), then opens a card. |
| **Extract Contact Details** | Returns the names, job titles, companies, emails, phone numbers and addresses found in the text, one result per person, without saving anything. |
| **Save Contacts from Text** | Creates the contacts directly in your default account, without a card to review. Optional group; people already in Contacts are skipped by default. It never updates an existing card. |

Some ideas:

- **From the Share menu.** A shortcut that receives text and runs *Create Contact from Text*, shown in the Share menu: select a signature in Mail, Notes or Safari, then **Share › your shortcut**.
- **Business cards from Photos.** *Select Photos* → *Repeat with Each* → *Create Contact from Image or File*: one card per photo, to review.
- **After a trade show.** For an album of business card photos: *Find Photos* (that album) → *Repeat with Each* → *Extract Text from Image* → *Save Contacts from Text* with the group "Trade show". Everyone lands in the group without opening a window, and the Recto menu can still undo the last batch.
- **Meeting attendees.** Paste the attendee list of an invitation into *Save Contacts from Text* with a group: one contact per person, skipping those already in Contacts.
- **Follow-up without a contact.** *Extract Contact Details* → *Add New Reminder* "Follow up with *Full Name*", or a new row in a Numbers spreadsheet: the details are used without creating a contact.
- **With Siri.** A shortcut named "New contact from clipboard" (*Get Clipboard* → *Create Contact from Text*) runs when you say its name to Siri.

The analysis is the same as for a card: local rules, then Apple Intelligence if it is on. Nothing leaves the Mac.

## MCP server

Recto can receive signatures from an AI assistant running on this Mac (Claude Desktop, Claude Code, Codex, Cursor…), through the [Model Context Protocol](https://modelcontextprotocol.io). The assistant reads your emails, sends the signatures to Recto, shows you the cards Recto made, and saves those you accept. Recto analyzes each text on the Mac, as for any card, and the assistant can never change a field.

**Setting up:**

1. Turn on **Settings › MCP › Turn on the MCP server**.
2. In the same pane, under **Set up your assistant**, pick your assistant (JSON for Claude Desktop, Cursor and most others; Claude Code; Codex), copy the configuration with the button, add it to the assistant, then restart it.

**What the assistant can do:**

| Tool | What it does |
|---|---|
| `submit_signatures` | Sends up to 200 raw texts. Recto analyzes them one at a time, without a window, and keeps the cards waiting for review. |
| `list_cards` | Lists the cards waiting for review (sent by the assistant or kept for later by you), the texts being analyzed, and the cards saved or rejected in the last 7 days. |
| `get_card` | Reads a card as Recto made it, with the existing contact if the person is already in Contacts. |
| `approve_cards` | Saves cards exactly as Recto made them, in one save you can undo from Recto's menu. A card whose person is already in Contacts is refused until you settle it in Recto. |
| `reject_cards` | Deletes cards. |

You can also review the assistant's cards yourself: they appear in **Waiting for review** with the assistant's mark, and a notification tells you when a batch is analyzed.

**Options:** **Approve automatically** saves the assistant's cards as soon as they are analyzed, except people already in Contacts, who always wait for your review. **Account** and **Group** choose where these contacts go (Exchange accounts have no groups on macOS).

**Privacy:** the assistant talks to `recto-mcp`, a small program inside Recto.app, through its standard input and output: no port is opened and Recto sends nothing over the network. The texts are kept in Recto's folder until you decide (see [Privacy](#privacy)). The assistant itself may send your emails to its provider: check its own settings.

## Settings

The settings window has a sidebar, one section per topic:

| Section | What you set there |
|---|---|
| **General** | Open at login, interface language (English or French), welcome tour. |
| **Shortcuts** | The three keyboard shortcuts, and the Services menu. |
| **Analysis** | Apple Intelligence and its maximum analysis time. |
| **Contacts** | Default account, cleanup of duplicates in other accounts, and default group for each account. |
| **Phone numbers** | International format and default country. |
| **Cleanup and extras** | Names in capitals, "Added from" date, company logo. |
| **Fields** | The fields always shown on a new card. |
| **MCP** | The MCP server, automatic approval, account and group of the assistant's contacts, the configuration to copy into your assistant. |
| **Permissions** | The status of each macOS permission, with a button to grant it. |
| **About** | The installed version, new versions, the automatic update check and **Receive beta versions**. |

## Permissions

Recto asks macOS for four permissions. Each one is used only for what is described here, at the moment you use the matching feature. You can check and change them in **Settings › Permissions** in Recto, or in **System Settings › Privacy & Security**.

| Permission | What Recto does with it | What Recto doesn't do | Without it |
|---|---|---|---|
| **Accessibility** | Reads the text selected in the app in front, only when you press the shortcut. | Read anything else, record keystrokes, watch your screen. | The shortcut can't read the selection. The Services menu, drag and drop and the clipboard still work. |
| **Contacts** | Saves the cards you confirm, lists your accounts and groups, looks for duplicates, shows recent contacts in the search. | Read the Note field (Apple reserves it), send contacts anywhere, change a card without your click. | Recto can't save anything. |
| **Screen Recording** | Reads the area you draw when you capture part of the screen. | Take screenshots by itself or keep any image. | Screen area capture shows a blank image. Everything else works. |
| **Automation › Contacts** | Updates, through the Contacts app, a card that has a note (every Exchange card does). | Read or change the note, touch other cards, control any other app. | Cards with a note can't be updated. New cards are saved normally. |

macOS asks for Accessibility, Contacts and Screen Recording the first time Recto needs them, from **Settings › Permissions**. It asks for Automation the first time you update a card that has a note.

### Why Recto goes through the Contacts app

Since macOS 26, macOS refuses to let an app update a contact that has a note, **even an empty note, and even if the app never reads it**, unless the app has a special entitlement that Apple grants only on request. The save fails with "Cocoa error 134092". Exchange adds a note to every contact it syncs, so without a workaround no Exchange card could ever be completed.

The Contacts app has this entitlement. When macOS refuses an update, Recto asks the Contacts app to apply the same changes (through AppleScript, hence the Automation permission). The note stays as it is. The Contacts app opens in the background for the update, and Recto quits it again if it wasn't open before.

This path has two limits. The Contacts app only accepts its own list of messaging services, so a Teams, Slack or WhatsApp account can't be added that way. The phonetic company name can't be written either. When this happens, the confirmation lists what was left out.

The bug was found and documented by [takaaki024](https://blog.takaaki024.com/posts/2026-10-20-contacts-with-a-note-cant-be-saved/). It is reported to Apple (FB23452026, [developer forums thread](https://developer.apple.com/forums/thread/847426)). Recto tracks it in [issue #4](https://github.com/mguyard/Recto/issues/4), so the workaround can be removed once Apple fixes it.

## Privacy

- **Everything stays on your Mac.** The analysis uses the on-device Apple Intelligence model and macOS text recognition. No text and no contact is sent anywhere.
- **Network: two uses, nothing else.**
  - The "company logo" option, off by default, downloads a logo, and only from the company's own website (the domain of its email address, or the site that domain redirects to). Personal domains such as gmail.com are ignored.
  - The update check reads the public list of Recto releases on GitHub, at launch and then at most once a day, when you open the menu or the settings. Nothing is sent except the request itself. Turn it off in **Settings › About**. With **Receive beta versions**, the same request reads the latest releases, betas included.
- **MCP server:** off by default. An assistant on the Mac talks to `recto-mcp` through its standard input and output; no port is opened. For each card it handled, Recto keeps a trace without contact details (identifier, outcome, name) for 7 days, so that the assistant can see what became of it.
- **No analytics, no telemetry.**
- **Lightweight:** when idle, Recto runs no timer and watches nothing. What an analysis needs is created on demand and released when the card closes.
- **Cards waiting for review** are kept on the Mac, in Recto's folder (`~/Library/Application Support/com.mguyard.recto/Queue`), readable only by your user account. Each one is deleted as soon as it is saved or rejected.
- **Contacts:** Recto reads only the fields it needs. The Note field is not accessible (Apple reserves it for apps with a special entitlement). Since macOS 26, macOS also refuses to let such apps change a card that has a note, and Exchange adds one to every card: Recto then asks the Contacts app to apply the changes. The note is neither read nor changed.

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

Check that Recto is allowed in **System Settings › Privacy & Security › Accessibility**. After an update, macOS may ask for this permission again: remove Recto from the list with "−", then add it back. Also check that no other app uses the same shortcut; you can change it in **Settings › Shortcuts**.
</details>

<details>
<summary><strong>Names and job titles are less accurate</strong></summary>

Apple Intelligence is probably unavailable: check that it is turned on in **System Settings › Apple Intelligence & Siri** and that its model has finished downloading. The **General** tab of Recto's settings shows whether it is available. Without it, emails, phone numbers and addresses stay reliable.
</details>

<details>
<summary><strong>Screen area capture shows a blank screen</strong></summary>

Allow Recto in **System Settings › Privacy & Security › Screen Recording**, then quit and reopen Recto.
</details>

<details>
<summary><strong>Updating an existing card fails</strong></summary>

Cards that have a note (every Exchange card) are updated through the Contacts app. Allow Recto to control Contacts in **System Settings › Privacy & Security › Automation**. The Contacts app only accepts its own list of messaging services: a Teams or Slack account, for example, is not added, and the confirmation says so.
</details>

Something else? [Open an issue](https://github.com/mguyard/Recto/issues/new/choose).

## Updating or uninstalling

**Updating:** with Homebrew, run `brew update && brew upgrade` (without `brew update`, Homebrew may not see the new version yet). Otherwise, download the [latest version](https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg), quit Recto (menu › Quit Recto) and replace the app in Applications. When a new version is out, the Recto menu says so, and **Settings › About** offers the download (or the `brew update && brew upgrade recto` command, with a button to copy it, if you installed with Homebrew). The installed version is shown at the bottom of the menu and in **Settings › About**.

**Uninstalling:** with Homebrew, `brew uninstall --zap --cask recto` removes the app and its settings; then do step 3 below. Otherwise:

1. In Recto's settings, uncheck **Open at login**, then quit Recto.
2. Move `Recto.app` to the Trash.
3. Remove Recto from **System Settings › Privacy & Security**: Accessibility, Contacts, Screen Recording and Automation.
4. To also erase its settings, run in Terminal: `defaults delete com.mguyard.recto`

The contacts you saved stay in Contacts.

### Beta versions

Betas let you try the next features before everyone else. They may contain bugs: tell us what you find in a [beta feedback](https://github.com/mguyard/Recto/issues/new?template=beta_feedback.yml). A beta replaces the stable version and keeps your settings and permissions.

- **Getting betas:** turn on **Receive beta versions** in **Settings › About**: Recto then also announces betas. To install a beta (.dmg or Homebrew), see [Beta version](#beta-version) under Installation; with Homebrew, `brew update && brew upgrade` then updates it as usual.
- **While you use a beta,** Recto offers the next betas and the stable version that follows them, even with the setting off. With Homebrew, `recto@beta` moves on to the stable version too.
- **Going back to the stable version:** turn the setting off, then install the [latest stable version](https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg) over the beta. With Homebrew: `brew uninstall --cask recto@beta && brew install --cask recto`. Data that a beta saved in a newer format is ignored by an older version, never deleted.

## Contributing

Bug reports and ideas are welcome, in English or French: [open an issue](https://github.com/mguyard/Recto/issues/new/choose). To build the app or propose a change, read the [contributing guide](CONTRIBUTING.md). Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md).

## License

Recto is released under the [GNU GPL v3](LICENSE).
