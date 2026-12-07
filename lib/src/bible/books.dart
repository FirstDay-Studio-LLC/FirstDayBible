// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

/// Which part of the Bible a book belongs to.
enum Testament { old, newTestament }

/// One book of the 66-book Protestant canon, identified by its USFM code.
class BibleBook {
  const BibleBook(this.code, this.name, this.chapterCount, this.testament);

  /// Three-letter USFM 3.0 book code, such as `GEN` or `JHN`.
  final String code;

  /// English name shown to people.
  final String name;

  /// Number of chapters in English (KJV-tradition) versification.
  final int chapterCount;

  final Testament testament;

  /// Position in [bibleBooks], from 0.
  int get index => bookIndex[code]!;

  @override
  String toString() => code;
}

/// The books in canonical order.
const List<BibleBook> bibleBooks = [
  BibleBook('GEN', 'Genesis', 50, Testament.old),
  BibleBook('EXO', 'Exodus', 40, Testament.old),
  BibleBook('LEV', 'Leviticus', 27, Testament.old),
  BibleBook('NUM', 'Numbers', 36, Testament.old),
  BibleBook('DEU', 'Deuteronomy', 34, Testament.old),
  BibleBook('JOS', 'Joshua', 24, Testament.old),
  BibleBook('JDG', 'Judges', 21, Testament.old),
  BibleBook('RUT', 'Ruth', 4, Testament.old),
  BibleBook('1SA', '1 Samuel', 31, Testament.old),
  BibleBook('2SA', '2 Samuel', 24, Testament.old),
  BibleBook('1KI', '1 Kings', 22, Testament.old),
  BibleBook('2KI', '2 Kings', 25, Testament.old),
  BibleBook('1CH', '1 Chronicles', 29, Testament.old),
  BibleBook('2CH', '2 Chronicles', 36, Testament.old),
  BibleBook('EZR', 'Ezra', 10, Testament.old),
  BibleBook('NEH', 'Nehemiah', 13, Testament.old),
  BibleBook('EST', 'Esther', 10, Testament.old),
  BibleBook('JOB', 'Job', 42, Testament.old),
  BibleBook('PSA', 'Psalms', 150, Testament.old),
  BibleBook('PRO', 'Proverbs', 31, Testament.old),
  BibleBook('ECC', 'Ecclesiastes', 12, Testament.old),
  BibleBook('SNG', 'Song of Solomon', 8, Testament.old),
  BibleBook('ISA', 'Isaiah', 66, Testament.old),
  BibleBook('JER', 'Jeremiah', 52, Testament.old),
  BibleBook('LAM', 'Lamentations', 5, Testament.old),
  BibleBook('EZK', 'Ezekiel', 48, Testament.old),
  BibleBook('DAN', 'Daniel', 12, Testament.old),
  BibleBook('HOS', 'Hosea', 14, Testament.old),
  BibleBook('JOL', 'Joel', 3, Testament.old),
  BibleBook('AMO', 'Amos', 9, Testament.old),
  BibleBook('OBA', 'Obadiah', 1, Testament.old),
  BibleBook('JON', 'Jonah', 4, Testament.old),
  BibleBook('MIC', 'Micah', 7, Testament.old),
  BibleBook('NAM', 'Nahum', 3, Testament.old),
  BibleBook('HAB', 'Habakkuk', 3, Testament.old),
  BibleBook('ZEP', 'Zephaniah', 3, Testament.old),
  BibleBook('HAG', 'Haggai', 2, Testament.old),
  BibleBook('ZEC', 'Zechariah', 14, Testament.old),
  BibleBook('MAL', 'Malachi', 4, Testament.old),
  BibleBook('MAT', 'Matthew', 28, Testament.newTestament),
  BibleBook('MRK', 'Mark', 16, Testament.newTestament),
  BibleBook('LUK', 'Luke', 24, Testament.newTestament),
  BibleBook('JHN', 'John', 21, Testament.newTestament),
  BibleBook('ACT', 'Acts', 28, Testament.newTestament),
  BibleBook('ROM', 'Romans', 16, Testament.newTestament),
  BibleBook('1CO', '1 Corinthians', 16, Testament.newTestament),
  BibleBook('2CO', '2 Corinthians', 13, Testament.newTestament),
  BibleBook('GAL', 'Galatians', 6, Testament.newTestament),
  BibleBook('EPH', 'Ephesians', 6, Testament.newTestament),
  BibleBook('PHP', 'Philippians', 4, Testament.newTestament),
  BibleBook('COL', 'Colossians', 4, Testament.newTestament),
  BibleBook('1TH', '1 Thessalonians', 5, Testament.newTestament),
  BibleBook('2TH', '2 Thessalonians', 3, Testament.newTestament),
  BibleBook('1TI', '1 Timothy', 6, Testament.newTestament),
  BibleBook('2TI', '2 Timothy', 4, Testament.newTestament),
  BibleBook('TIT', 'Titus', 3, Testament.newTestament),
  BibleBook('PHM', 'Philemon', 1, Testament.newTestament),
  BibleBook('HEB', 'Hebrews', 13, Testament.newTestament),
  BibleBook('JAS', 'James', 5, Testament.newTestament),
  BibleBook('1PE', '1 Peter', 5, Testament.newTestament),
  BibleBook('2PE', '2 Peter', 3, Testament.newTestament),
  BibleBook('1JN', '1 John', 5, Testament.newTestament),
  BibleBook('2JN', '2 John', 1, Testament.newTestament),
  BibleBook('3JN', '3 John', 1, Testament.newTestament),
  BibleBook('JUD', 'Jude', 1, Testament.newTestament),
  BibleBook('REV', 'Revelation', 22, Testament.newTestament),
];

/// USFM code to position in [bibleBooks].
final Map<String, int> bookIndex = {
  for (var i = 0; i < bibleBooks.length; i++) bibleBooks[i].code: i,
};

/// Looks up a book by USFM code, ignoring case. Returns null if unknown.
BibleBook? bookByCode(String code) {
  final i = bookIndex[code.toUpperCase()];
  return i == null ? null : bibleBooks[i];
}
