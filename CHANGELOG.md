# Changelog

All notable changes to FirstDay Bible are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.21] - 2027-01-02
- Reading plans and memory verses keep the right day when the phone changes time zone.
- Typing a note or name and then tapping beside the box asks before it is thrown away.
- Read aloud no longer gets stuck when the phone's voice can't say a verse, and stops when you stop it.
- Split view offers the built-in Bible you were reading before.
- Greek and Hebrew dictionary search finds words written with dots or long vowels, such as "shalom" and "agape".
- A damaged link no longer stops the app from opening, and a link opens in the reader that is already there.
- Backups are checked for size before they are unpacked.

## [1.1.20] - 2026-12-27
- A Bible module named ".." in a backup or a repository is refused. Installing one could have deleted the app's saved notes and modules.
- Compare translations shows both Bibles when an installed one has the same short name as a built-in one. It kept loading before.
- Tapping into a second reading window no longer moves the first one back to an older verse.
- A name or note that is too long is never cut through the middle of an emoji.
- Backslashes in installed dictionaries show once, not twice.
- The suggested name of a backup file has today's date in your own time zone.

## [1.1.19] - 2026-12-26

### Added
- After chapters were marked read on four different days, the app may ask for a rating, with iPhone's own question, once a year at most.

### Fixed
- With large text or a small screen, the side menu, module details, commentaries, picture sharing and the Previous and Next buttons no longer run past the edge.
- Merging a backup now adds the chapters it marks as read. They were left out when this device already had some.
- A Bible, commentary or dictionary whose install is cut short, by a full device or a closed app, no longer shows as installed with parts missing.
- A download that stops arriving now ends with a message instead of saying "Installing..." forever.
- Closing a module's page while it installs no longer hides that the install failed, and an uninstall that fails says so.
- When the online library can't be reached, the message says so in plain words.
- Android: saving a backup over an older, longer one no longer leaves the end of the old one behind.
- A verse the Bible you are reading leaves out no longer shows, copies or sends the words of the verse before it.
- Bibles that number their verses another way show each verse in its place: the Douay-Rheims, Wycliffe, Vulgate, JPS, Septuagint, Hebrew, Darby's French, the Russian Synodal Bible and others showed text under the wrong verses.
- Bibles and commentaries packed by chapter or by verse can be read. Ones packed in a way the app can't read say so instead of opening empty.
- Importing the same AndBible backup again keeps study pads you have edited since.
- When bookmarks and notes can't be saved, for example on a full device, the reader says so.
- Read aloud uses a voice for the Bible's language, says when the device has none, and stops when you switch to an installed Bible.
- Installing a Bible again shows its new text without restarting the app.
- A reminder brought back by a restored backup asks for notification permission, and the reminder follows the device's time zone when it is set.
- The commentaries page shows a note that covers several verses on each of them, stops at the last verse, and names a commentary that can't be opened.
- The title goes back to the right chapter after tapping a verse further down and scrolling on.
- Study data saved by an older version of the app is replaced when newer data comes with an update.

### Changed
- Searching the whole Bible no longer freezes the screen, and searches after the first are many times faster.
- Installed Bibles, commentaries and dictionaries open away from the screen, and big backups are read there too.

## [1.1.18] - 2026-12-25

### Changed
- The reader's menu says what each choice does: Compare two Bibles (was Split view), Open another window, and Workspaces are explained as saved screen setups.
- A window's menu uses plain words: Move up or Move left by how the windows are lined up, Show only this one, Hide for now, Show a commentary or Bible.

## [1.1.17] - 2026-12-24

### Added
- **Several windows**: choose New window in the reader's menu to read up to four places or Bibles at once, one below the other or side by side. Drag the bar between two windows to give one more room. Windows move to the same verse together unless you turn that off for one.
- **Pinned windows** stay on screen. Of the windows you unpin, one shows at a time, and links tapped in a pinned window open there. Put a window away and bring it back from the bar at the bottom.
- A window can show one of your commentaries, following the verse you are reading.
- Workspaces remember their windows.
- **Ask your own AI** about a verse. FirstDay Bible has no AI of its own: you bring your Claude, Gemini or ChatGPT account by pasting a key from that company, which may charge you for what you use. Nothing is sent until you connect one and ask. No key? Send the verse and a question to the AI app you already have. AI can be left out of the menus in Settings.

## [1.1.16] - 2026-12-24

### Added
- **Strong's numbers, footnotes and cross references from your own Bibles**: a downloaded or imported Bible that has them now shows its own Strong's numbers beside the words, and small marks for its footnotes and cross references. Tap a mark to read the note or go to the verses. Paragraphs and lines of poetry show as the Bible lays them out.
- **Text options** in the reader's menu: line spacing, a book typeface, margins, a straight right edge, each verse on its own line, and switches for verse numbers, headings and note marks.
- **Compare translations**: a verse in every Bible on your device, from the verse menu. The Bible picker has a This verse tab that does the same.
- **Study this verse** in the reader's menu lists the commentaries that say something about the verse, with your note, other translations, cross references and the original words.
- **Workspaces** keep a place, Bibles and text options each, such as one for class and one for your own reading.
- **Tilt to scroll**: tip the top of the device away to go on, or toward you to go back.
- **Reading Progress** in the menu shows how much of the Bible you have read, book by book, and how your memory verses are coming along. Mark a chapter from the reader's menu; whole chapters finished in a reading plan are marked for you.
- Full screen is in the reader's menu too, for when there is no empty space to double-tap.

### Fixed
- Some downloaded and imported Bibles (those with NRSV verse numbering) showed Jude and Revelation one or two verses off.
- Split view now shows a downloaded or imported Bible beside another.
- The app opens again in the downloaded or imported Bible you were reading.
- A downloaded or imported Bible no longer shows the KJV's Strong's numbers as its own.

## [1.1.15] - 2026-12-23

### Changed
- **Full screen only from empty space**: double-tap the margins or the gaps between paragraphs to turn full screen on or off. Tapping a verse or word opens its menu at once again.

## [1.1.14] - 2026-12-23

### Added
- **Filter modules by type**: Manage Modules has a row of buttons for Bibles, Commentaries, Dictionaries, Study and Add-ons, each with how many there are. Installed modules has them too when you have more than one type. Cross references and the word-by-word Greek and Hebrew texts are now listed under Study.
- **Absolute black background**: a switch in Settings, under Theme, makes the background pure black whenever the app is dark.
- **Full screen**: double-tap the Bible text to hide the bars and see only the text; double-tap again to bring them back.

### Changed
- Tapping a verse opens its menu about a third of a second later, because the app first waits to see whether it is a double tap.

## [1.1.13] - 2026-12-23

### Added
- **A Privacy page** in the menu says in plain words what stays on your device and when the app goes online, with the address of the full privacy policy.

## [1.1.12] - 2026-12-21

### Added
- **Select several verses**: tap a verse, choose Select more verses, tap the others, then copy, highlight or bookmark them together. Copied text has the verse numbers and one reference, such as John 3:16-18.
- **A bar along the bottom on phones**: Read, Search, Today and Study, one tap from the text. Tablets keep the side menu.

### Changed
- **More room in the top bar**: the translation is a button with its short name (KJV), its full name shows without being cut off, and Strong's numbers and the word-by-word Greek or Hebrew are in the menu, named in words. Tablets keep their buttons.
- **Book names people know**: the book list says John, Mark, Phil and Song instead of Jhn, Mrk, Php and Sng.
- **The verse menu is grouped** into marking, Study and More.
- **Daily Reading waits for you**: opening a passage no longer marks it read. A Mark as read button stays under the text until you tap it.

### Fixed
- **Stray paragraph signs (¶) in the KJV** are gone.
- **Cross references build again**: OpenBible.info rebuilt its cross-reference file on December 21, 2026, so the pinned checksum is updated (343,633 references in the usual form, none dropped).

## [1.1.11] - 2026-12-20

### Changed
- **Every downloaded item can be uninstalled from Manage Modules**: downloaded study data (word-by-word Greek and Hebrew, Strong's dictionaries, Easton's and Smith's) now has an uninstall button on its row with a confirmation, like imported and downloaded Bible modules. Its details sheet says Uninstall instead of Remove.
- **Built-in items say so**: what comes inside the app (the KJV, ASV and BSB, the bundled Greek and Hebrew dictionaries, cross references and reading plans) shows a lock instead of a tick, and its details say "Built in" and that it can't be uninstalled, since it is part of the app itself.

### Fixed
- **Bundled Bibles showed as not installed** in Manage Modules when module storage was available (a 1.1.10 regression).

## [1.1.10] - 2026-12-20

### Changed
- **One Greek and one Hebrew dictionary come with the app; the rest are free downloads**: STEPBible's brief Greek and Hebrew dictionaries are built in. The word-by-word Greek New Testament and Hebrew Old Testament, Strong's own Greek and Hebrew dictionaries (1890), and Easton's and Smith's Bible dictionaries are downloaded the first time you open them (the Greek or Hebrew button, a Strong's search, the Strong's dictionary switch or the Bible dictionary): a Download button shows the size, and once downloaded they work offline. They can also be downloaded or removed in Manage Modules. Files come from this project's public GitHub release and are checked against a pinned SHA-256 before they are kept. The app is about 9.4 MB smaller.

## [1.1.9] - 2026-12-20

### Changed
- **Download Documents is now Manage Modules**: the page in the side menu that lists, downloads and uninstalls Bibles, commentaries and dictionaries has its new name everywhere in the app.
- **Uninstall from the module list**: every module on the device, imported from a FirstDay backup or an AndBible modules backup or downloaded, has an uninstall button right on its row in Manage Modules (with a confirmation), and stays listed whatever language filter is picked. The details sheet's Remove button is now Uninstall.

### Fixed
- **Damaged modules can be uninstalled**: a module folder whose description can't be read (such as an import cut short) used to be hidden while still taking space. It is now listed on the Installed modules page as a damaged module that can be uninstalled.

## [1.1.8] - 2026-12-20

### Changed
- **The text scrolls on from chapter to chapter**: scrolling down past the end of a chapter carries straight on into the next one (and into the next book), and scrolling up past the top carries on into the chapter before, without stopping. Each chapter starts with a small "Chapter N" heading, and the book's name where a new book begins. The title, saved place and history follow the chapter at the top of the screen. Swiping sideways still jumps a chapter, and split view still changes chapter by pulling past its ends. Reading aloud keeps going while you scroll.

## [1.1.6] - 2026-12-20

### Added
- **Uninstall imported modules**: a new Installed modules page lists every Bible, commentary and dictionary module on the device, whether it came from a FirstDay backup, an AndBible modules backup or a download, and uninstalls any of them after a confirmation. Open it with **Uninstall modules** under Restore on the Backup and restore page, or the bin button on the Download Documents page. Bookmarks, notes and highlights are kept. If the Bible you are reading (or the one in split view) is uninstalled, the reader goes back to a bundled Bible.

### Changed
- **Recent Bibles include imported ones**: the Recent tab of the Bible picker now lists Bibles from a FirstDay backup, an AndBible modules backup or a download when you have read them lately, in order with the bundled translations. Before, only the bundled translations were remembered. Uninstalled modules drop out of the list.

## [1.1.5] - 2026-12-20

### Changed
- **The app ships with three Bibles**: the King James Version (default), the American Standard Version and the Berean Standard Bible. Every other translation, including the World English Bible, is a free download from Download Documents (CrossWire and eBible.org). If you were reading or comparing with the bundled WEB, the app opens the KJV instead; download the WEB to keep using it. Your bookmarks, highlights and notes are kept, since they are stored by verse, not by translation. The app download is about 1.3 MB smaller.

## [1.1.4] - 2026-12-19

### Changed
- **My Church is hidden until FirstDay Sites is live**: the FirstDay Sites church connection (My Church in the menu and the "Connect to church" prompt from a link) is switched off in this release, as FirstDay Slides hides its Sites items. The feature stays built and tested; it returns when Sites opens.
- **App Store screenshots and previews**: promotional screenshots with headlines and 15-30 second App Previews for iPhone and iPad.

### Fixed
- **Cross references build again**: OpenBible.info rebuilt its cross-reference file, so the pinned checksum is updated.

## [1.1.3] - 2026-12-13

### Changed
- **Every readable module in a modules backup now imports**: Bibles, commentaries and dictionaries in your own modules backup install whatever their licence, as your own copy for use on this device. Before, copyrighted modules in a backup were left out without a message. Downloads from CrossWire, eBible.org and the FirstDay list still offer only public-domain and openly licensed modules. Modules locked by their publisher, or of a kind the app can't read yet, are listed as skipped with the reason. If one module fails to install, the others still install and the failed ones are named.

## [1.1.2] - 2026-12-13

### Changed
- **One import button**: Backup and restore has a single "Import backup or modules" button. It reads the chosen file to tell what it is (a FirstDay Bible backup, a notes backup archive or a modules backup archive) and opens the right preview, so there is no second button to pick. Messages, titles and hints no longer name another app, and the size, path, CRC and licence checks are unchanged.

### Added
- **Tap empty space to clear a marked verse**: After jumping to a verse from search, a bookmark, a cross reference, a study pad or a link, tap anywhere in the chapter that isn't a verse (the margins, between paragraphs or below the chapter) to remove the mark. Tapping a verse still opens its actions, and the chapter stays where it was. This works in split view too.

## [1.1.1] - 2026-12-13

### Added
- **Bibles and study books from the FirstDay list**: Download Documents now opens a short list of public-domain and openly licensed SWORD modules kept on firstdaystudio.app, with recommended ones starred. Each download comes straight from CrossWire or eBible.org and is checked against the size and SHA-256 in the list, and its licence is checked again before it installs. "Show everything from CrossWire and eBible.org" still lists every open module, and the app falls back to those repositories if the list can't be reached.

### Changed
- **Bigger AndBible modules backups**: `.abmd` backups up to 512 MB now import. The file is copied to the phone's cache and read from disk in pieces instead of all at once, free space is checked first, and every file is size- and CRC-checked as it is unpacked. A failed import leaves nothing half installed.
- **Module downloads** from CrossWire now use its real package address, and dictionaries whose files sit beside their folder name install correctly.

### Removed
- **Google Drive backup**: The optional Google Drive automatic backup, its sign-in and the release-build OAuth client IDs are gone. Backups are saved to and restored from a file. On first launch the app deletes any Drive sign-in an earlier build stored on the phone.

### Fixed
- **Clearing the mark on a verse you jumped to**: Opening a verse from search, a bookmark, a cross reference, a study pad or a link marks it, and that mark could only be cleared by changing chapter. Tap the verse and choose "No highlight" to remove it (saved highlights are not changed unless the verse has one). In split view, tap a marked row to remove the mark.

## [1.1.0] - 2026-12-12

### Added
- **Clean-room SWORD module engine and repository browser**: Browse open-licensed CrossWire and eBible.org SWORD modules in Download Documents, preview each module's full licence and copyright notice before installing, and read installed public-domain or open-licensed SWORD Bibles, commentaries, and dictionaries offline.
- **AndBible modules backup (`.abmd`) importer**: Import open-licensed modules from AndBible `.abmd` backups in Backup and restore, with a preview listing installable modules and clear licence/reason explanations for any skipped restricted modules.
- **FirstDay Sites church connection**: Connect to a FirstDay Sites church under My Church to follow your church's `#FDPLAN1` reading plan in Daily Reading, browse and search church sermons with tappable passages into the reader, and save offline personal sermon notes.

## [1.0.0] - 2026-12-12

### Added
- **Offline Bible reader**: King James Version (KJV, default), Berean Standard Bible (BSB), World English Bible (WEB), and American Standard Version (ASV), with book/chapter/verse navigation, split view, tablet layout, light/dark themes, accent colors, and adjustable text size.
- **Notes and study tools**: Bookmarks, five-color highlights, notes, custom labels, draggable Study Pads, read aloud (device text-to-speech), verse memorization practice, and full-text search by words or phrases.
- **Biblical languages and references**: Inline or tappable Strong's numbers in KJV and BSB, Strong's word/number search, NT Greek and OT Hebrew/Aramaic word-by-word interlinear views, STEPBible brief lexicons, Strong's 1890 dictionaries, Easton's and Smith's Bible dictionaries, and OpenBible cross references.
- **Daily reading plans**: Bible in a year (canonical), New Testament in 90 days, Old Testament in 180 days, and Gospels in 30 days, with calendar and catch-up modes, streaks, local daily reminders, and on-device share-as-image cards.
- **Backup, import, and deep links**: Single-file backup and restore (`.fdbak.json`), clean-room AndBible `.abdb` backup importer with preview and report, optional PKCE Google Drive automatic backup (`drive.file` scope), and `firstdaybible://` / `https://firstdaysites.com/bible/...` deep links.
