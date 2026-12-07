// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Converts USFM (Unified Standard Format Markers, a public format published
// by the United Bible Societies at https://ubsicap.github.io/usfm/) into the
// app's compact `#FDB1` text format. Used by tool/build_bibles.dart; pure
// Dart with no Flutter imports.

import 'bible_text.dart';
import 'books.dart';

/// One converted book.
class UsfmBook {
  UsfmBook(this.book);

  final BibleBook book;

  /// Chapters in order; each is a list of `H`, `D` or `V` records.
  final List<List<ChapterItem>> chapters = [];

  int get verseCount =>
      [for (final c in chapters) c.whereType<Verse>().length]
          .fold(0, (a, b) => a + b);
}

/// Thrown when a USFM file can't be converted.
class UsfmException implements Exception {
  UsfmException(this.message);

  final String message;

  @override
  String toString() => 'UsfmException: $message';
}

// Paragraph-level markers that start a new paragraph.
const Set<String> _paragraphMarkers = {
  'p', 'm', 'pi', 'pi1', 'pi2', 'pi3', 'pmo', 'pm', 'pmc', 'pmr', 'po', //
  'pc', 'pr', 'ph', 'ph1', 'ph2', 'mi', 'cls', 'b', 'nb', 'lh', 'lf', //
  'li', 'li1', 'li2', 'li3', 'li4', 'lim', 'lim1', 'lim2', //
};

// Poetry markers: start a new line; the number is the indent level.
const Map<String, int> _poetryMarkers = {
  'q': 1, 'q1': 1, 'q2': 2, 'q3': 3, 'q4': 4, 'qr': 1, 'qc': 1, //
  'qm': 1, 'qm1': 1, 'qm2': 2, 'qm3': 3, 'qd': 1, //
};

// Markers whose whole line is a section heading.
final RegExp _headingMarker = RegExp(r'^(s[0-9]?|ms[0-9]?|qa|sp)$');

// Note-like spans removed with their content: footnotes, cross references,
// figures, alternate/published verse and chapter numbers.
final RegExp _notes = RegExp(
  r'\\(f|fe|x|ef|ex|fig|va|vp|ca|rq)\s.*?\\\1\*',
  dotAll: true,
);

final RegExp _lineMarker = RegExp(r'^\\([a-z]+[0-9]*)(?:\s+|$)');
final RegExp _attributes = RegExp(r'\|[^\\]*(?=\\\+?[a-z]+[0-9]*\*)');
final RegExp _openMarker = RegExp(r'\\\+?[a-z]+[0-9]*\s');
final RegExp _closeMarker = RegExp(r'\\\+?[a-z]+[0-9]*\*');
final RegExp _bareMarker = RegExp(r'\\\+?[a-z]+[0-9]*');
final RegExp _spaces = RegExp(r'[ \t\r]+');
// A space left before closing punctuation where a footnote was removed.
final RegExp _spaceBeforePunctuation = RegExp(r'(?<=\w) +(?=[,.;:?!])');
final RegExp _verseToken = RegExp(r'^\d{1,3}(-\d{1,3})?[a-z]?$');

/// Removes inline character markers (`\w`, `\add`, `\wj`, `\nd`, ...) and
/// their attributes, keeping the words, and collapses spaces.
String cleanInline(String text) => text
    .replaceAll(_attributes, '')
    .replaceAll(_openMarker, '')
    .replaceAll(_closeMarker, '')
    .replaceAll(_bareMarker, '')
    .replaceAll(_spaces, ' ');

/// Converts one USFM book. Returns null for files that are not one of the
/// 66 books (front matter, glossary, deuterocanon and so on).
UsfmBook? convertUsfm(String usfm) {
  final source = usfm.replaceAll('\r\n', '\n').replaceAll(_notes, '');
  final lines = source.split('\n');
  UsfmBook? out;
  List<ChapterItem>? chapter;
  // Text of the verse being built, and its number.
  StringBuffer? verseText;
  String? verseNumber;
  var pendingBreak = '';

  void finishVerse() {
    if (verseNumber != null && chapter != null) {
      final text = _trimSpaces(
        verseText
            .toString()
            .replaceAll(_spaces, ' ')
            .replaceAll(_spaceBeforePunctuation, ''),
      );
      chapter.add(Verse(verseNumber!, _tidyBreaks(text)));
    }
    verseNumber = null;
    verseText = null;
  }

  void addText(String raw) {
    final text = cleanInline(raw);
    if (text.trim().isEmpty) return;
    if (verseText == null) return; // Text before the first verse: skip.
    if (pendingBreak.isNotEmpty &&
        _trimSpaces(verseText!.toString())
            .replaceAll(RegExp('[$paragraphBreak$lineBreak\u2003]'), '')
            .isNotEmpty) {
      verseText!.write(pendingBreak);
      pendingBreak = '';
    }
    verseText!.write(text);
  }

  void setBreak(String marker) {
    final level = _poetryMarkers[marker];
    if (level != null) {
      // A paragraph break already pending wins over a line break.
      if (pendingBreak != paragraphBreak) {
        pendingBreak = lineBreak + '\u2003' * (level - 1);
      }
    } else {
      pendingBreak = paragraphBreak;
    }
  }

  for (final rawLine in lines) {
    var line = rawLine.trim();
    if (line.isEmpty) continue;
    final m = _lineMarker.firstMatch(line);
    final marker = m?.group(1);
    final rest = m == null ? line : line.substring(m.end);

    if (marker == 'id') {
      final code = rest.split(' ').first.toUpperCase();
      final book = bookByCode(code);
      if (book == null) return null;
      out = UsfmBook(book);
      continue;
    }
    if (out == null) continue;

    if (marker == 'c') {
      finishVerse();
      final n = int.tryParse(rest.split(' ').first);
      if (n != out.chapters.length + 1) {
        throw UsfmException('${out.book.code}: chapter $n out of order');
      }
      chapter = [];
      out.chapters.add(chapter);
      pendingBreak = '';
      continue;
    }
    if (marker != null && _headingMarker.hasMatch(marker)) {
      final text = cleanInline(rest).trim();
      if (text.isNotEmpty && chapter != null) {
        finishVerse();
        chapter.add(Heading(text));
        pendingBreak = paragraphBreak;
      }
      continue;
    }
    if (marker == 'd') {
      final text = cleanInline(rest).trim();
      if (text.isNotEmpty && chapter != null) {
        finishVerse();
        chapter.add(Heading(text, isPsalmTitle: true));
        pendingBreak = paragraphBreak;
      }
      continue;
    }
    if (marker != null &&
        !_paragraphMarkers.contains(marker) &&
        !_poetryMarkers.containsKey(marker) &&
        marker != 'v') {
      // Identification, titles, introductions, \r parallel references,
      // \cl chapter labels and anything else that isn't Bible text.
      continue;
    }
    if (marker != null && marker != 'v') {
      setBreak(marker);
      line = rest;
    }
    if (chapter == null) continue;

    // The rest of the line: text with \v markers and paragraph markers.
    final parts = line.split(RegExp(r'(?=\\v\s)|(?=\\(?:q[0-9]?|p|m)\s)'));
    for (final part in parts) {
      if (part.startsWith(r'\v ')) {
        final after = part.substring(3).trimLeft();
        final space = after.indexOf(' ');
        final number = space < 0 ? after : after.substring(0, space);
        if (!_verseToken.hasMatch(number)) {
          throw UsfmException('${out.book.code}: bad verse "$number"');
        }
        finishVerse();
        verseNumber = number;
        verseText = StringBuffer(pendingBreak);
        pendingBreak = '';
        addText(space < 0 ? '' : after.substring(space + 1));
      } else {
        final pm = _lineMarker.firstMatch(part);
        if (pm != null &&
            (_paragraphMarkers.contains(pm.group(1)) ||
                _poetryMarkers.containsKey(pm.group(1)))) {
          setBreak(pm.group(1)!);
          addText(part.substring(pm.end));
        } else {
          addText(' $part ');
        }
      }
    }
    // A line ends with whitespace in USFM.
    verseText?.write(' ');
  }
  finishVerse();
  return out;
}

// Trims plain spaces only: String.trim would also remove the breaks and
// the em spaces that indent poetry.
String _trimSpaces(String s) {
  var start = 0;
  var end = s.length;
  while (start < end && s.codeUnitAt(start) == 0x20) {
    start++;
  }
  while (end > start && s.codeUnitAt(end - 1) == 0x20) {
    end--;
  }
  return s.substring(start, end);
}

// Removes spaces around breaks and a break at the very end.
String _tidyBreaks(String text) {
  var t = text.replaceAllMapped(
    RegExp(' *([$paragraphBreak$lineBreak]\u2003*) *'),
    (m) => m[1]!,
  );
  while (t.endsWith(paragraphBreak) || t.endsWith(lineBreak)) {
    t = t.substring(0, t.length - 1);
  }
  return t;
}

/// Writes books in the `#FDB1` format read by [BibleText.parse].
String writeBibleText({
  required String abbreviation,
  required String name,
  required Map<String, String> meta,
  required Iterable<UsfmBook> books,
}) {
  String clean(String s) => s.replaceAll(RegExp(r'[\t\n]'), ' ');
  final out = StringBuffer()
    ..writeln('$bibleFileMagic\t${clean(abbreviation)}\t${clean(name)}');
  meta.forEach((k, v) => out.writeln('#${clean(k)}\t${clean(v)}'));
  final sorted = books.toList()
    ..sort((a, b) => a.book.index.compareTo(b.book.index));
  for (final book in sorted) {
    out.writeln('B\t${book.book.code}');
    for (var c = 0; c < book.chapters.length; c++) {
      out.writeln('C\t${c + 1}');
      for (final item in book.chapters[c]) {
        switch (item) {
          case Heading(:final text, :final isPsalmTitle):
            out.writeln('${isPsalmTitle ? 'D' : 'H'}\t${clean(text)}');
          case Verse(:final number, :final text):
            out.writeln('V\t$number\t${clean(text)}');
        }
      }
    }
  }
  return out.toString();
}
