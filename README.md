# FirstDay Bible

FirstDay Bible is a free, offline Bible study and daily reading app for Android and iPhone, built in Flutter by FirstDay Studio LLC. It is open source.

**Status:** in development. The app foundation (Flutter app, tests and CI) is in place; the reader is next. See [docs/ROADMAP.md](docs/ROADMAP.md) for what's planned.

## Highlights
- Public-domain translations bundled in the app: BSB, WEB, KJV and ASV.
- Study tools: Greek and Hebrew words with Strong's numbers, cross references, commentaries and dictionaries.
- Daily reading plans with summaries, quizzes, maps, a timeline and reminders.
- SWORD module support, through our own module reader.
- Backup and import to a file or your own Google Drive.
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
