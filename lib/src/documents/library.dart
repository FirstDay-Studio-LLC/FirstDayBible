// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

/// What kind of document something is, as shown in the library filters.
enum DocumentType {
  bible('Bible', Icons.menu_book_outlined),
  commentary('Commentary', Icons.comment_outlined),
  dictionary('Dictionary', Icons.translate),
  book('Book', Icons.auto_stories_outlined),
  map('Map', Icons.map_outlined),
  addOn('Add-ons', Icons.extension_outlined);

  const DocumentType(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// A language documents can be in. Codes are ISO 639.
enum DocumentLanguage {
  english('en', 'English'),
  greek('grc', 'Greek'),
  hebrew('hbo', 'Hebrew'),
  chinese('zh', 'Chinese'),
  dutch('nl', 'Dutch'),
  french('fr', 'French'),
  german('de', 'German'),
  italian('it', 'Italian'),
  korean('ko', 'Korean'),
  latin('la', 'Latin'),
  portuguese('pt', 'Portuguese'),
  russian('ru', 'Russian'),
  spanish('es', 'Spanish'),
  other('', 'Other languages');

  const DocumentLanguage(this.code, this.label);

  final String code;
  final String label;

  /// The library language for a SWORD `Lang=` code such as `de` or `zh-Hans`.
  static DocumentLanguage fromCode(String code) {
    final base = code.trim().toLowerCase().split(RegExp('[-_]')).first;
    return switch (base) {
      '' || 'en' => DocumentLanguage.english,
      'grc' || 'el' => DocumentLanguage.greek,
      'hbo' || 'he' => DocumentLanguage.hebrew,
      _ => DocumentLanguage.values.firstWhere(
        (l) => l.code.isNotEmpty && l.code == base,
        orElse: () => DocumentLanguage.other,
      ),
    };
  }
}

/// One document in the app's library: a Bible, dictionary or other
/// resource, with who made it and the terms it may be used under.
@immutable
class LibraryDocument {
  const LibraryDocument({
    required this.id,
    required this.abbreviation,
    required this.title,
    required this.type,
    required this.language,
    required this.publisher,
    required this.licence,
    required this.copyright,
    required this.source,
    this.recommended = false,
    this.installed = true,
  });

  /// Stable id, such as `KJV` or `easton`.
  final String id;

  /// Short name shown in lists, such as `KJV`.
  final String abbreviation;

  final String title;
  final DocumentType type;
  final DocumentLanguage language;

  /// Who made or published it.
  final String publisher;

  /// Short licence name, such as "Public domain" or "CC BY 4.0".
  final String licence;

  /// The full copyright and licence notice, with credit and any changes.
  final String copyright;

  /// Where the text was taken from.
  final String source;

  /// Shown first, with a star.
  final bool recommended;

  /// Already in the app.
  final bool installed;

  /// Whether [query] appears in the name, title or publisher.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return abbreviation.toLowerCase().contains(q) ||
        title.toLowerCase().contains(q) ||
        publisher.toLowerCase().contains(q);
  }
}

const String _ccBy =
    'Licensed under the Creative Commons Attribution 4.0 International '
    'licence (CC BY 4.0): https://creativecommons.org/licenses/by/4.0/';

/// Everything that comes with the app, in the order the Copyrights page
/// lists it. Download sources join this list when module downloads arrive.
const List<LibraryDocument> bundledDocuments = [
  LibraryDocument(
    id: 'KJV',
    abbreviation: 'KJV',
    title: 'King James Version',
    type: DocumentType.bible,
    language: DocumentLanguage.english,
    publisher: 'eBible.org',
    licence: 'Public domain',
    recommended: true,
    copyright:
        'The King James Version (Authorized Version, 1611; this text follows '
        'the 1769 Oxford edition) is in the public domain in the United '
        'States and most of the world. In the United Kingdom the rights are '
        'held by the Crown and administered by the King\'s Printer '
        'under letters patent. Its Strong\'s numbers come from the same '
        'eBible.org edition ("with Strong\'s numbers added").',
    source: 'https://ebible.org/eng-kjv2006/',
  ),
  LibraryDocument(
    id: 'BSB',
    abbreviation: 'BSB',
    title: 'Berean Standard Bible',
    type: DocumentType.bible,
    language: DocumentLanguage.english,
    publisher: 'Berean Bible / eBible.org',
    licence: 'Public domain',
    recommended: true,
    copyright:
        'The Holy Bible, Berean Standard Bible, BSB. The Berean Bible text '
        'was dedicated to the public domain (CC0) on April 30, 2023, and may '
        'be freely used, copied and shared. See https://berean.bible/terms.htm '
        "Its Strong's numbers come from the Berean translation tables (also "
        'public domain), as converted to USFM by BSB-publishing/bsb2usfm '
        '(https://github.com/BSB-publishing/bsb2usfm, Unlicense).',
    source: 'https://ebible.org/Scriptures/engbsb_usfm.zip',
  ),
  LibraryDocument(
    id: 'WEB',
    abbreviation: 'WEB',
    title: 'World English Bible',
    type: DocumentType.bible,
    language: DocumentLanguage.english,
    publisher: 'eBible.org',
    licence: 'Public domain',
    copyright:
        'The World English Bible is in the public domain. "World English '
        'Bible" is a trademark of eBible.org, so the text is shown exactly '
        'as published. See https://ebible.org/engwebp/copyright.htm',
    source: 'https://ebible.org/Scriptures/engwebp_usfm.zip',
  ),
  LibraryDocument(
    id: 'ASV',
    abbreviation: 'ASV',
    title: 'American Standard Version (1901)',
    type: DocumentType.bible,
    language: DocumentLanguage.english,
    publisher: 'eBible.org',
    licence: 'Public domain',
    copyright:
        'The American Standard Version was published in 1901 and is in the '
        'public domain.',
    source: 'https://ebible.org/eng-asv/',
  ),
  LibraryDocument(
    id: 'TAGNT',
    abbreviation: 'Greek NT',
    title: 'Greek New Testament, word by word (TAGNT)',
    type: DocumentType.bible,
    language: DocumentLanguage.greek,
    publisher: 'Tyndale House Cambridge and STEP Bible',
    licence: 'CC BY 4.0',
    copyright:
        'Translators Amalgamated Greek New Testament (TAGNT), STEPBible '
        'Data, by Tyndale House Cambridge and STEP Bible '
        '(https://www.stepbible.org). $_ccBy\n\n'
        'Changes: only words found in the Nestle-Aland or KJV (Textus '
        'Receptus) Greek text are kept, with their Greek, transliteration, '
        "English gloss, Strong's numbers and grammar; other columns and "
        'variant notes are left out.',
    source: 'https://github.com/STEPBible/STEPBible-Data',
  ),
  LibraryDocument(
    id: 'TAHOT',
    abbreviation: 'Hebrew OT',
    title: 'Hebrew Old Testament, word by word (TAHOT)',
    type: DocumentType.bible,
    language: DocumentLanguage.hebrew,
    publisher: 'Tyndale House Cambridge and STEP Bible',
    licence: 'CC BY 4.0',
    copyright:
        'Translators Amalgamated Hebrew Old Testament (TAHOT), STEPBible '
        'Data, by Tyndale House Cambridge and STEP Bible '
        '(https://www.stepbible.org). $_ccBy\n\n'
        'Changes: only the Leningrad text and its restored and corrected '
        'words are kept, with their Hebrew, transliteration, English gloss, '
        "Strong's numbers and grammar.",
    source: 'https://github.com/STEPBible/STEPBible-Data',
  ),
  LibraryDocument(
    id: 'TBESG',
    abbreviation: 'TBESG',
    title: 'Brief Greek lexicon (Extended Strong\'s)',
    type: DocumentType.dictionary,
    language: DocumentLanguage.english,
    publisher: 'STEP Bible',
    licence: 'CC BY 4.0',
    copyright:
        "TBESG, Translators Brief lexicon of Extended Strong's for Greek, "
        'STEPBible Data, credit STEP Bible (https://www.stepbible.org). '
        '$_ccBy\n\nChanges: HTML tags are removed.',
    source: 'https://github.com/STEPBible/STEPBible-Data',
  ),
  LibraryDocument(
    id: 'TBESH',
    abbreviation: 'TBESH',
    title: 'Brief Hebrew lexicon (Extended Strong\'s)',
    type: DocumentType.dictionary,
    language: DocumentLanguage.english,
    publisher: 'STEP Bible',
    licence: 'CC BY 4.0',
    copyright:
        "TBESH, Translators Brief lexicon of Extended Strong's for Hebrew, "
        'STEPBible Data, credit STEP Bible (https://www.stepbible.org). '
        '$_ccBy\n\nChanges: HTML tags are removed.',
    source: 'https://github.com/STEPBible/STEPBible-Data',
  ),
  LibraryDocument(
    id: 'StrongsGreek',
    abbreviation: "Strong's Greek",
    title: "Strong's Greek Dictionary (1890)",
    type: DocumentType.dictionary,
    language: DocumentLanguage.english,
    publisher: 'Open Scriptures',
    licence: 'Public domain',
    copyright:
        "Dictionary of Greek Words, from Strong's Exhaustive Concordance by "
        'James Strong (1890). Public domain ("Public Domain -- Copy '
        'Freely"). XML edition by Ulrik Petersen, from Open Scriptures '
        '(https://github.com/openscriptures/strongs).\n\n'
        'Changes: the XML is turned into plain text and the numbers it '
        "links to are written as Strong's numbers.",
    source: 'https://github.com/openscriptures/strongs',
  ),
  LibraryDocument(
    id: 'StrongsHebrew',
    abbreviation: "Strong's Hebrew",
    title: "Strong's Hebrew Dictionary (1890)",
    type: DocumentType.dictionary,
    language: DocumentLanguage.english,
    publisher: 'Open Scriptures Hebrew Bible Project',
    licence: 'CC BY 4.0',
    copyright:
        "Hebrew and Chaldee Dictionary, from Strong's Exhaustive Concordance "
        'by James Strong (1890); the text is in the public domain. '
        'Electronic edition by the Open Scriptures Hebrew Bible Project '
        '(https://github.com/openscriptures/HebrewLexicon). $_ccBy\n\n'
        'Changes: the XML is turned into plain text, the numbers it links to '
        "are written as Strong's numbers, and part of speech codes are "
        'spelled out.',
    source: 'https://github.com/openscriptures/HebrewLexicon',
  ),
  LibraryDocument(
    id: 'easton',
    abbreviation: 'Easton',
    title: "Easton's Bible Dictionary (1897)",
    type: DocumentType.dictionary,
    language: DocumentLanguage.english,
    publisher: 'Christian Classics Ethereal Library',
    licence: 'Public domain',
    copyright:
        "Easton's Bible Dictionary by M. G. Easton (1897) is in the public "
        'domain. Text from the Christian Classics Ethereal Library '
        '(ccel.org) edition, which is marked public domain.',
    source: 'https://ccel.org',
  ),
  LibraryDocument(
    id: 'smith',
    abbreviation: 'Smith',
    title: "Smith's Bible Dictionary (1884)",
    type: DocumentType.dictionary,
    language: DocumentLanguage.english,
    publisher: 'Christian Classics Ethereal Library',
    licence: 'Public domain',
    copyright:
        "Smith's Bible Dictionary by William Smith (1884 edition) is in the "
        'public domain. Text from the Christian Classics Ethereal Library '
        '(ccel.org) edition, which is marked public domain.',
    source: 'https://ccel.org',
  ),
  LibraryDocument(
    id: 'openbible-xrefs',
    abbreviation: 'Cross refs',
    title: 'Cross references',
    type: DocumentType.addOn,
    language: DocumentLanguage.english,
    publisher: 'OpenBible.info',
    licence: 'CC BY 4.0',
    copyright:
        'Cross references from OpenBible.info '
        '(https://www.openbible.info/labs/cross-references/). $_ccBy\n\n'
        'Changes: book names are changed to USFM codes, references outside '
        'the 66-book English versification are left out, and each verse\'s '
        'references are listed most-voted first without the vote counts.',
    source: 'https://www.openbible.info/labs/cross-references/',
  ),
  LibraryDocument(
    id: 'plans',
    abbreviation: 'Plans',
    title: 'Reading plans',
    type: DocumentType.addOn,
    language: DocumentLanguage.english,
    publisher: 'FirstDay Studio LLC',
    licence: 'GPL-3.0-or-later',
    copyright:
        'Reading plans made by FirstDay Studio LLC for this app. Copyright '
        '(C) 2026 FirstDay Studio LLC, shared under the same licence as the '
        'app (GPL-3.0-or-later).',
    source: 'https://github.com/FirstDay-Studio-LLC/FirstDayBible',
  ),
];
