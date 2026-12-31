// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:math' show max;

import '../study/tagged_text_format.dart' show TaggedWord;
import 'books.dart';
import 'reference.dart';

/// Starts a new paragraph inside verse text.
const String paragraphBreak = ' ';

/// Starts a new poetry line inside verse text. Indented poetry lines follow
/// it with one em space per extra level.
const String lineBreak = ' ';

/// First line of every bundled Bible file.
const String bibleFileMagic = '#FDB1';

/// Largest Bible file accepted by [BibleText.parse], in characters.
const int maxBibleFileLength = 16 * 1024 * 1024;

/// One item in a chapter: a heading or a verse.
sealed class ChapterItem {
  const ChapterItem();
}

/// A section heading, a psalm title or another non-verse line.
class Heading extends ChapterItem {
  const Heading(this.text, {this.isPsalmTitle = false});

  final String text;

  /// Psalm titles (USFM `\d`) are part of the text and shown in italics.
  final bool isPsalmTitle;
}

/// One verse. [number] is usually a plain number such as `16`, but a few
/// translations join verses (`1-2`).
class Verse extends ChapterItem {
  const Verse(this.number, this.text);

  final String number;

  /// Verse text. May contain [paragraphBreak] and [lineBreak].
  final String text;

  /// First verse number as an integer.
  int get first => verseStart(number);

  /// Last verse number: 2 for verses joined as `1-2`, else [first].
  int get last {
    final dash = number.lastIndexOf('-');
    return dash < 0
        ? first
        : max(first, verseStart(number.substring(dash + 1)));
  }

  /// The verse's words with their Strong's numbers, when the text itself
  /// carries them (downloaded and imported Bibles), in order.
  List<TaggedWord> get words => const [];

  /// Footnotes and cross-reference marks inside [text], in order.
  List<VerseNote> get notes => const [];
}

/// A footnote or a cross-reference mark in a verse.
class VerseNote {
  const VerseNote({
    required this.offset,
    required this.label,
    required this.text,
    this.isCrossReference = false,
    this.passages = const [],
  });

  /// Where the mark stands in the verse's text, in characters.
  final int offset;

  /// The mark as shown, such as `a` or `1`.
  final String label;

  /// What the note says.
  final String text;

  /// Whether this lists related verses rather than explaining the text.
  final bool isCrossReference;

  /// The passages the note points to.
  final List<Passage> passages;
}

final RegExp _leadingDigits = RegExp(r'^\d+');

/// First verse number of a verse label such as `16`, `1-2` or `3a`, or 0 if
/// it doesn't start with a number.
int verseStart(String number) =>
    int.tryParse(_leadingDigits.firstMatch(number)?[0] ?? '') ?? 0;

/// The text of one translation, held in memory.
class BibleText {
  BibleText._(this.abbreviation, this.name, this.meta, this._chapters);

  /// Creates an immutable [BibleText] from parsed [chapters].
  factory BibleText.fromChapters({
    required String abbreviation,
    required String name,
    Map<String, String> meta = const {},
    required Map<String, List<List<ChapterItem>>> chapters,
  }) {
    final frozen = <String, List<List<ChapterItem>>>{
      for (final entry in chapters.entries)
        entry.key: List<List<ChapterItem>>.unmodifiable([
          for (final chapter in entry.value)
            List<ChapterItem>.unmodifiable(chapter),
        ]),
    };
    return BibleText._(
      abbreviation,
      name,
      Map<String, String>.unmodifiable(meta),
      frozen,
    );
  }

  /// Short name such as `BSB`.
  final String abbreviation;

  /// Full name such as `Berean Standard Bible`.
  final String name;

  /// Extra `#key value` header lines, such as `source` and `licence`.
  final Map<String, String> meta;

  final Map<String, List<List<ChapterItem>>> _chapters;

  /// Whether the text itself carries Strong's numbers ([Verse.words]).
  bool get hasStrongs => meta[strongsMeta] == 'yes';

  /// Name of the [meta] value behind [hasStrongs].
  static const String strongsMeta = 'strongs';

  /// Books present in this translation, in canonical order.
  List<BibleBook> get books => [
    for (final b in bibleBooks)
      if (_chapters.containsKey(b.code)) b,
  ];

  /// Items of [chapter] (from 1) of [book], or an empty list.
  List<ChapterItem> chapter(BibleBook book, int chapter) {
    final chapters = _chapters[book.code];
    if (chapters == null || chapter < 1 || chapter > chapters.length) {
      return const [];
    }
    return chapters[chapter - 1];
  }

  /// Verses of a chapter, without headings.
  Iterable<Verse> verses(BibleBook book, int chapter) =>
      this.chapter(book, chapter).whereType<Verse>();

  /// Parses the bundled `#FDB1` text format. Throws [FormatException] if
  /// the file is malformed.
  ///
  /// Format, one record per line, fields separated by tabs:
  /// `#FDB1 <abbr> <name>`, then optional `#<key> <value>` lines, then
  /// `B <USFM code>` starts a book, `C <n>` a chapter, `H <text>` a
  /// heading, `D <text>` a psalm title and `V <number> <text>` a verse.
  static BibleText parse(String source) {
    if (source.length > maxBibleFileLength) {
      throw const FormatException('Bible file is too large');
    }
    final lines = source.split('\n');
    final header = lines.first.split('\t');
    if (header.length != 3 || header[0] != bibleFileMagic) {
      throw const FormatException('Not a FirstDay Bible text file');
    }
    final meta = <String, String>{};
    final chapters = <String, List<List<ChapterItem>>>{};
    List<List<ChapterItem>>? book;
    BibleBook? bookInfo;
    List<ChapterItem>? chapter;

    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.isEmpty) continue;
      final tab = line.indexOf('\t');
      if (tab < 0) throw FormatException('Bad line', line, i);
      final kind = line.substring(0, tab);
      final rest = line.substring(tab + 1);
      switch (kind) {
        case 'B':
          bookInfo = bookByCode(rest);
          if (bookInfo == null || chapters.containsKey(bookInfo.code)) {
            throw FormatException('Unknown or repeated book', rest, i);
          }
          book = chapters[bookInfo.code] = [];
          chapter = null;
        case 'C':
          final n = int.tryParse(rest);
          if (book == null ||
              bookInfo == null ||
              n != book.length + 1 ||
              n! > bookInfo.chapterCount) {
            throw FormatException('Chapter out of order', rest, i);
          }
          chapter = [];
          book.add(chapter);
        case 'H' || 'D':
          if (chapter == null) {
            throw FormatException('Text before \\c', line, i);
          }
          chapter.add(Heading(rest, isPsalmTitle: kind == 'D'));
        case 'V':
          final t = rest.indexOf('\t');
          if (chapter == null || t < 1) {
            throw FormatException('Bad verse', line, i);
          }
          final number = rest.substring(0, t);
          if (!_verseNumber.hasMatch(number)) {
            throw FormatException('Bad verse number', line, i);
          }
          // The KJV file keeps the printed paragraph sign beside its own
          // paragraph break; only the break is wanted on screen.
          chapter.add(
            Verse(number, rest.substring(t + 1).replaceAll(_paragraphSign, '')),
          );
        default:
          if (kind.startsWith('#') && book == null) {
            meta[kind.substring(1)] = rest;
          } else {
            throw FormatException('Unknown record', line, i);
          }
      }
    }
    return BibleText._(header[1], header[2], meta, chapters);
  }

  static final RegExp _paragraphSign = RegExp('¶ ?');

  static final RegExp _verseNumber = RegExp(r'^\d{1,3}(-\d{1,3})?[a-z]?$');
}
