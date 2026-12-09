# FirstDay Bible roadmap

FirstDay Bible is a free, offline Bible study and daily reading app for Android and iPhone, built in Flutter. It has no ads, no in-app purchases, no accounts and no tracking, and there is no server to run.

Status: **in development.** The app foundation is in place (Flutter app for Android and iPhone, strict lints, tests, and CI builds). Work on the reader has started: the four bundled Bibles are built into the app, and you can read any chapter, pick a book and chapter, and switch translation. The app remembers where you were reading, and you can choose light or dark, an accent color and the text size. Split view shows two translations side by side, verse by verse. You can search a translation by words or phrases, in the whole Bible, either testament or one book. Tap a verse to bookmark it, highlight it in one of five colors or write a note; they show in every translation and are listed under More, "Bookmarks and notes". You can make your own labels, such as "Prayer" or "Promises", put them on verses and filter the list by label. Study pads keep your own notes together with the verses they are about: add a verse from the reader, write between verses, and drag entries into order. Opening a search result, bookmark or study pad verse takes you straight to that verse and marks it. Read aloud uses the phone's own text to speech: it reads the chapter verse by verse, marks the verse being read, goes on into the next chapter, and can pause, change speed or start from any verse. To memorize a verse, tap it and choose "Memorize this verse": the practice screen hides more of the verse step by step (down to first letters, then nothing), lets you tap a hidden word to peek, and checks the verse when you type it from memory. Your memory verses and how far you got are listed under More. The reader is complete. Daily reading has started: the Today tab lists four reading plans (the Bible in a year, the New Testament in 90 days, the Old Testament in 180 days and the Gospels in 30 days), each split into days of about equal reading time, and you can preview every day of a plan and open its passages. You can start a plan and follow several at once: the Today tab shows each plan's reading for today with a tick box for every passage. Opening a passage marks it read, and you can tick it instead if you read it in a paper Bible, or mark the whole day at once. A plan can follow the calendar (each day has a date, and missed days show as behind) or pick up where you left off. You can change the start date, jump to any day, start again or stop a plan, and see days read, passages read and your reading streak. A daily reminder can be turned on in Settings at a time you choose: it is a notification the phone shows by itself, so nothing is sent over the internet. You can share a verse (or up to eight verses in a row) or the day's reading as a picture: tap a verse and choose "Share as image", or use the share button on a plan's Today card, pick light, dark or accent colors, and send it with the phone's own share sheet. The picture is made on the phone and nothing is uploaded by the app. Chapter summaries, quizzes, and the map and timeline shown with them are not part of 1.0 (see "Possible later releases"); the screens for them are built but turned off. The Chronological and M'Cheyne plans are not part of 1.0, because no openly licensed source for them could be checked and built from. Study tools have started: the Study tab looks up any Greek or Hebrew word by its Strong's number (such as G26 or H430) or by its English meaning, and shows the word, how to say it, what kind of word it is and a short dictionary entry from STEPBible's brief lexicons, with links to the related words it mentions. In any New Testament chapter, the Greek button opens the chapter in Greek, word by word: each word shows how to say it, its English meaning and its Strong's number, and tapping a word shows its grammar in plain words (such as "verb, aorist active indicative, 3rd person singular") and its dictionary entry. It shows the Nestle-Aland Greek text that most modern translations use, and can add the extra words found in the Greek text behind the KJV. In any Old Testament chapter the same button opens the chapter in Hebrew (and Aramaic, in parts of Daniel and Ezra), read right to left, word by word, with each word's pronunciation, English meaning and Strong's number; tapping a word shows its grammar in plain words (such as "verb, qal perfect, 3rd person masculine singular") and the dictionary entries for the word and any prefix or suffix joined to it. Psalm titles are shown as the psalm's title. Search by Strong's number: type a number such as G26 or H430 in the search box (or tap "Find verses with this word" on a dictionary entry) to list every verse that uses that Greek or Hebrew word, with the word itself and the verse in your translation, and how many times it is used. Cross references: tap a verse and choose "Cross references" to see the verses it points to, most relevant first, each with the start of its text in your translation; tap one to open it. They come from OpenBible.info and are built from their pinned download when the app is built, so they are not stored in this repository. Bible dictionaries: the Study tab's dictionary button looks up any topic, person or place in Easton's Bible Dictionary (1897, public domain, 3,964 entries) and Smith's Bible Dictionary (1884 edition, public domain, 4,561 entries) at the same time, with the closest matches from each listed together and each result marked with its dictionary; Bible references in an entry open in the reader, and links to other entries open them. Tapping a word in the English text and commentaries come next.

## Progress
- [x] Foundation: Flutter app for Android and iPhone (app id `app.firstdaystudio.bible`), strict analysis, unit and widget tests, CI on GitHub-hosted runners (analyze, test, Android debug build, iOS build without signing), pinned Flutter version.
- [x] Reader: BSB, WEB, KJV and ASV bundled; book, chapter and verse navigation; split view; word and phrase search; bookmarks, highlights, notes, labels and study pads; theme, accent color and text size; read aloud; verse memorizing. (Search by Strong's number is part of the study tools.)
- [ ] Daily reading
- [ ] Study tools
- [ ] Backup and import (including restore from an AndBible backup)
- [ ] Deep links
- [ ] Release preparation for 1.0

## 1.0: reader, daily reading and study tools
**Reader**
- Bundled public-domain translations: Berean Standard Bible (BSB, the default), World English Bible (WEB), King James Version (KJV) and American Standard Version (ASV).
- Split view to compare two translations.
- Search by words or by Strong's number.
- Bookmarks, highlights, labels, notes and study pads (notes with linked verses).
- Read aloud with the phone's text to speech, and practice memorizing verses.
- Light, dark or the phone's setting, an accent color you choose, and adjustable text size.

**Study**
- Tap a word to see the Greek or Hebrew word, its Strong's number and a short definition. An interlinear view is also available.
- Cross references.
- Public-domain Bible dictionaries: Easton's and Smith's.

**Daily reading**
- Reading plans: the Bible in a year (canonical order), New Testament (90 days), Old Testament (180 days), and the Gospels in 30 days.
- Plans can follow the calendar date or pick up where you left off. You can preview a plan, set its start date, jump to any day or reset it.
- A schedule with catch-up, a streak, totals and a daily reminder.
- Each passage is marked done when you read it in the app, or you can tick it if you read it in a paper Bible.
- Share a verse or the day's reading as an image.

**Backup and import**
- Save a single backup file of your notes, highlights, bookmarks, plan progress and settings anywhere the phone's file picker can reach, including Google Drive and iCloud Drive.
- Optional automatic backups to your own Google Drive. The app can only see the backup files it created.
- Import shows what a backup holds, then merges it or replaces your current data. Backups work between Android and iPhone.
- **Restore from an AndBible backup:** bring your bookmarks, highlights, labels, notes, StudyPads and reading plan progress over from AndBible. You see a preview first, then choose to merge or replace. Anything that can't be brought over is listed in a report. (Importing AndBible's backed-up modules comes with SWORD support in 1.1.) This importer is written independently from real backup files; it uses no AndBible code.

## 1.1
- **Modules from an AndBible documents backup,** installed when their licence allows it.
- **SWORD modules,** read by our own module reader: browse CrossWire's module repositories, see each module's licence, then install Bibles, commentaries and dictionaries. Commentaries come to the app this way rather than bundled in 1.0.
- **Church features for churches that use FirstDay Sites:** the church's reading plan and its sermons, with notes tied to them.

## Possible later releases
- **Study guide for each day's reading:** a chapter summary, a short quiz, a map of the places in the reading and a timeline of its events. The screens are built but turned off in 1.0, because every summary, question, place and date must be reviewed by a person before it ships. They may come in a later release once that review is done.
- Bundled public-domain commentaries (such as B. W. Johnson's People's New Testament) and the Chronological and M'Cheyne reading plans, if a source we can check and build from is found.
- Two-way sync through your own Google Drive.
- Audio Bible (public-domain recordings), a tablet layout, and a "follow along" mode during services.

## Deep links
- Passage: `https://firstdaysites.com/bible/<BOOK>.<chapter>[.<verse>[-<verse>]]?t=<translation>`, using USFM book codes. Examples: `/bible/JHN.3.16-18?t=BSB` and `/bible/PSA.23`. A range can cross chapters, as in `ROM.8.28-ROM.9.5`.
- Study pad: `/bible/pad/<id>`. Note: `/bible/note/<id>`.
- Add `&church=<slug>` to apply a church's color and reading plan.
- These links open the app when it's installed. Otherwise they open a web reader. In-app links use `firstdaybible://bible/JHN.3.16`.

## Content and its licences
| Content | Licence |
|---|---|
| BSB | Dedicated to the public domain (CC0) since April 30, 2023 ([berean.bible](https://berean.bible/terms.htm)). Kept verbatim. |
| WEB | Public domain ([ebible.org](https://ebible.org/engwebp/copyright.htm)). "World English Bible" is a trademark, so the text is kept unchanged. |
| KJV, ASV | Public domain in the United States. |
| Greek and Hebrew data, lexicons | [STEPBible Data](https://github.com/STEPBible/STEPBible-Data), CC BY 4.0, credited to STEP Bible. |
| Bible places for maps | [OpenBible.info Bible Geocoding Data](https://github.com/openbibleinfo/Bible-Geocoding-Data), CC BY 4.0 (parts derived from OpenStreetMap are ODbL). |
| Greek New Testament interlinear | STEPBible Data's Translators Amalgamated Greek NT (TAGNT) ([GitHub](https://github.com/STEPBible/STEPBible-Data/tree/master/Translators%20Amalgamated%20OT%2BNT)), CC BY 4.0, by Tyndale House Cambridge and [STEP Bible](https://www.stepbible.org). Built by `tool/build_interlinear.dart` from the files pinned by SHA-256 in `tool/interlinear_sources.json`. Changes: only words in the Nestle-Aland or KJV (Textus Receptus) Greek text are kept, with their Greek, transliteration, English gloss, Strong's numbers and grammar; the other columns and variant notes are left out. Verse numbers follow TAGNT. |
| Hebrew Old Testament interlinear | STEPBible Data's Translators Amalgamated Hebrew OT (TAHOT) ([GitHub](https://github.com/STEPBible/STEPBible-Data/tree/master/Translators%20Amalgamated%20OT%2BNT)), CC BY 4.0, by Tyndale House Cambridge and [STEP Bible](https://www.stepbible.org). Built by `tool/build_interlinear.dart --hebrew` from the files pinned by SHA-256 in `tool/hebrew_interlinear_sources.json`. Changes: only words in the Leningrad Codex are kept (with the scribes' corrected reading, the Qere, where there is one), with their Hebrew or Aramaic, transliteration, English gloss, Strong's numbers and grammar; morpheme dividers, punctuation tags, the other columns and variant notes are left out. Verse numbers are TAHOT's English numbering. |
| Cross references | [OpenBible.info cross references](https://www.openbible.info/labs/cross-references/), CC BY 4.0. Built by `tool/build_cross_references.dart` from the download pinned by SHA-256 in `tool/cross_reference_sources.json` (not committed; release builds run the tool first). Changes: book names changed to USFM codes, references outside the 66-book English versification left out, each verse's references listed most-voted first without the vote counts. |
| Greek and Hebrew lexicons | STEPBible Data's brief lexicons TBESG and TBESH ([GitHub](https://github.com/STEPBible/STEPBible-Data/tree/master/Lexicons)), CC BY 4.0, credited to [STEP Bible](https://www.stepbible.org). Built by `tool/build_lexicon.dart` from the files pinned by SHA-256 in `tool/lexicon_sources.json`; only HTML tags are removed. |
| Easton's Bible Dictionary | M. G. Easton, *Illustrated Bible Dictionary* (1897), public domain; text from the Christian Classics Ethereal Library edition (marked Public Domain), as kept in [neuu-org/bible-dictionary-dataset](https://github.com/neuu-org/bible-dictionary-dataset) (`data/00_raw/ccel/xml/easton_ebd2.xml`). Built by `tool/build_dictionary.dart` from the file pinned by commit and SHA-256 in `tool/dictionary_sources.json`. Changes: markup only; the wording is unchanged. Bible references and links to other entries become links, italics and other markup become plain text, and the rows of a few plain-text tables are kept as separate lines. |
| Smith's Bible Dictionary | William Smith, *Smith's Bible Dictionary* (1884 edition; Smith died in 1893), public domain; text from the Christian Classics Ethereal Library edition (marked Public Domain), as kept in [neuu-org/bible-dictionary-dataset](https://github.com/neuu-org/bible-dictionary-dataset) (`data/00_raw/ccel/xml/smith_bibledict.xml`). Built by `tool/build_dictionary.dart` from the file pinned by commit and SHA-256 in `tool/dictionary_sources.json`. Changes: markup only; the wording is unchanged (including the edition's own spelling slips). Bible references and links to other entries become links, list items become paragraphs that start with a bullet, and other markup becomes plain text. |
| SWORD commentaries (1.1) | Public domain or openly licensed modules only; each module's licence is shown before it is installed. |
| Reading plans (and, in a later release, summaries, quizzes and timeline) | Written for this project. |

The four bundled Bibles are built from the USFM files published at [ebible.org](https://ebible.org/) by `tool/build_bibles.dart`. Each download is checked against the SHA-256 pinned in `tool/bible_sources.json`, and CI rebuilds the files to check they match. Footnotes, cross references and markup are removed; the words of each translation are kept as published.
| SWORD modules | Each module carries its own licence, which is shown before it is installed. Only modules whose licence allows it are offered. |
