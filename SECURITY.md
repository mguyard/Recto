# Security policy

Recto has access to sensitive things on your Mac: it reads the text selected in other apps (Accessibility permission), it reads and writes your contacts, and it can read an area of the screen. Security reports are taken seriously.

## Supported versions

Only the [latest release](https://github.com/mguyard/Recto/releases/latest) receives security fixes. Please check that the problem still exists in it before reporting.

## Reporting a vulnerability

**Please do not open a public issue.** Report it privately through GitHub instead:

1. Go to the [Security tab](https://github.com/mguyard/Recto/security) of the repository.
2. Click **Report a vulnerability**.
3. Describe the problem, how to reproduce it, and its possible impact. You can write in English or French.

Only you and the maintainer can see the report. You will get a first answer within a week. Once a fix is released, the advisory is published, with credit to you if you wish.

## What is in scope

For example:

- a way for another app or a crafted text to make Recto run code, write to Contacts without the user's confirmation, or reach the network;
- data leaving the Mac, beyond the optional company-logo download described in the [README](README.md#privacy);
- a weakness in how releases are built or signed (`Scripts/build-app.sh`, `Scripts/release.sh`).

A bug without security impact (a wrong field, a crash on a strange text) is better reported as a [regular issue](https://github.com/mguyard/Recto/issues/new/choose).
