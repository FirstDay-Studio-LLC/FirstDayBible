# FirstDay Bible

FirstDay Bible is a free, offline Bible study and daily reading app for Android and iPhone, built in Flutter by FirstDay Studio LLC. It is open source.

**Status:** released. The reader, daily reading plans, study tools, tablet layout, deep links, file backup/restore, AndBible `.abdb` and `.abmd` import, clean-room SWORD Bibles/commentaries/dictionaries, FirstDay Sites church reading plans & sermon notes, and Android/iOS store release pipelines are in place. The app is live on the App Store and, in the United States, on Google Play. What each version added is in [CHANGELOG.md](CHANGELOG.md); see also [docs/ROADMAP.md](docs/ROADMAP.md) and [docs/RELEASE.md](docs/RELEASE.md).

## Highlights
- Public-domain translations bundled in the app: KJV (default), BSB and ASV. Other translations, such as the WEB, are free downloads from Manage Modules.
- Study tools: Greek and Hebrew interlinear and lexicons, inline Strong's numbers, cross references, and Easton's and Smith's Bible dictionaries. One Greek and one Hebrew dictionary (STEPBible's brief lexicons) come with the app; the interlinear texts, Strong's 1890 dictionaries and Easton's and Smith's are free downloads from the `study-data` release, checked by SHA-256.
- Daily reading plans with streaks, catch-up, local reminders and verse-image sharing.
- Several reading windows at once, side by side or one below the other, that can move together or be pinned; workspaces remember them.
- Compare translations, a study sheet for each verse, text options, tilt to scroll and reading progress.
- SWORD Bibles, commentaries and dictionaries through our own module reader, with Strong's numbers, footnotes and cross references from the Bibles that have them.
- Ask your own AI about a verse, with your own Claude, Gemini or ChatGPT key. Off until you connect one, and it can be left out of the menus.
- Backup and import to a file, including AndBible backups.
- Optional church features for churches that use FirstDay Sites.
- Free, with no ads, no in-app purchases, no accounts and no tracking.

## Project rules
- **Inspiration, not copying.** AndBible inspired many of these features, but none of its code is copied.
- **Only content with a clear licence.** Everything bundled is public domain or openly licensed, and is credited in [docs/ROADMAP.md](docs/ROADMAP.md).
- **Nothing that costs money to run.** The app needs no FirstDay server.
- **No secrets in the repository.** Release signing keys and client secrets live in GitHub Actions secrets.

FirstDay Bible doesn't accept outside code contributions; see [CONTRIBUTING.md](CONTRIBUTING.md). Bug reports and ideas are welcome as issues. To report a security problem, see [SECURITY.md](SECURITY.md).

## Building
Install Flutter 3.50.2 (the version CI uses), then run `flutter pub get`, `flutter analyze` and `flutter test`. `flutter run` starts the app on a connected phone or emulator.

## Licence
Copyright (C) 2026 FirstDay Studio LLC.

FirstDay Bible is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See [LICENSE](LICENSE) for details.

Bundled content (Bible texts, study data, maps) keeps its own licence, as listed in [docs/ROADMAP.md](docs/ROADMAP.md).

## Branding and marketing files (owner, Dec 23, 2026)

The full set of logos, app icons, banners and store pictures for every FirstDay and SouthernStar product is in the owner's Google Drive, folder "FirstDay Studio Secured" > "Marketing" (private).
This repository keeps the copies it builds from. When a logo, icon or store picture here is added or changed, put the
approved version in that folder too. If you cannot reach the folder, say so in the pull request.
