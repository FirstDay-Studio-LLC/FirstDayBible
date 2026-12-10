// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Strong's-tagged English words, `#FDTAG1`. This file has no Flutter
// imports so tool/build_tagged_text.dart can use it.
//
// The words come from the King James Version USFM published by ebible.org,
// which marks English words with the Strong's numbers of the Hebrew or Greek
// words they translate:
//
//   \v 1 \w In|strong="H0871a"\w* \w the beginning|strong="H7225"\w* ...
//
// The file is UTF-8 text, one record per line, fields separated by tabs:
//
//   #FDTAG1  KJV
//   #source  <url>
//   #sha256  <checksum of the download>
//   #licence <licence>
//   GEN.1.1  In  H0871a  the beginning  H7225  God  H0430 ...
//
// Each data line is a verse code followed by pairs of fields: the English
// words, then their Strong's numbers separated by spaces.

import '../bible/books.dart';
import '../bible/reference.dart';
import '../bible/usfm.dart' show cleanInline;
import 'lexicon_format.dart' show normalizeStrong;

/// First field of the first line of every tagged text file.
const String taggedTextMagic = '#FDTAG1';

/// Longest phrase kept for one tagged word; longer ones are cut.
const int maxTaggedPhraseLength = 80;

/// Most Strong's numbers kept for one tagged word.
const int maxStrongsPerWord = 6;

/// English words and the Strong's numbers of the words they translate.
class TaggedWord {
  const TaggedWord(this.text, this.strongs);

  /// The English words as printed, such as `the beginning`.
  final String text;

  /// Normalised Strong's numbers, such as `H7225` → `H7225`, `G25` →
  /// `G0025`. Never empty.
  final List<String> strongs;

  @override
  bool operator ==(Object other) =>
      other is TaggedWord &&
      other.text == text &&
      other.strongs.join(' ') == strongs.join(' ');

  @override
  int get hashCode => Object.hash(text, strongs.join(' '));

  @override
  String toString() => 'TaggedWord($text, $strongs)';
}

/// A translation's Strong's-tagged words, by verse.
class TaggedText {
  TaggedText._(this.abbreviation, this.meta, this._verses);

  /// Reads a `#FDTAG1` file. Throws [FormatException] if it is not one.
  factory TaggedText.parse(String text) {
    final lines = text.split('\n');
    final header = lines.first.split('\t');
    if (header.first.trim() != taggedTextMagic || header.length < 2) {
      throw const FormatException('Not a tagged text file');
    }
    final meta = <String, String>{};
    final verses = <String, List<TaggedWord>>{};
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.isEmpty) continue;
      final fields = line.split('\t');
      if (line.startsWith('#')) {
        if (fields.length >= 2) meta[fields[0].substring(1)] = fields[1];
        continue;
      }
      if (fields.length.isEven) {
        throw FormatException('Line ${i + 1}: odd number of fields');
      }
      final code = fields[0];
      if (_parseVerseCode(code) == null) {
        throw FormatException('Line ${i + 1}: bad verse "$code"');
      }
      final words = <TaggedWord>[];
      for (var f = 1; f < fields.length; f += 2) {
        final strongs = [
          for (final s in fields[f + 1].split(' ')) ?normalizeStrong(s),
        ];
        if (strongs.isEmpty) {
          throw FormatException('Line ${i + 1}: word without a number');
        }
        words.add(TaggedWord(fields[f], List.unmodifiable(strongs)));
      }
      verses[code] = List.unmodifiable(words);
    }
    return TaggedText._(header[1].trim(), meta, verses);
  }

  /// The translation's abbreviation, such as `KJV`.
  final String abbreviation;

  /// Header values: source, sha256, licence.
  final Map<String, String> meta;

  final Map<String, List<TaggedWord>> _verses;

  /// How many verses have tagged words.
  int get verseCount => _verses.length;

  /// The tagged words of [ref], in order; empty if it has none.
  List<TaggedWord> forVerse(VerseRef ref) => _verses[ref.code] ?? const [];
}

VerseRef? _parseVerseCode(String code) {
  final parts = code.split('.');
  if (parts.length != 3) return null;
  final book = bookByCode(parts[0]);
  final chapter = int.tryParse(parts[1]);
  final verse = int.tryParse(parts[2]);
  if (book == null || chapter == null || verse == null) return null;
  if (chapter < 1 || chapter > book.chapterCount || verse < 0) return null;
  return VerseRef(book, chapter, verse);
}

/// Writes one data line.
String taggedTextLine(VerseRef ref, List<TaggedWord> words) {
  String clean(String s) => s.replaceAll(RegExp(r'[\t\n\r]'), ' ');
  return [
    ref.code,
    for (final w in words) ...[clean(w.text), w.strongs.join(' ')],
  ].join('\t');
}

// \w words|attributes\w* (or \+w ... \+w* when nested in another marker).
final RegExp _wordMarker = RegExp(
  r'\\(\+?)w\s+([^|\\]*(?:\\(?!\+?w\*)[^|\\]*)*)\|([^\\]*)\\\1w\*',
);
final RegExp _strongAttribute = RegExp(r'''\bstrong\s*=\s*"([^"]*)"''');
final RegExp _spaces = RegExp(r'\s+');

/// The Strong's-tagged words in one verse's USFM text, in order. Words with
/// no `strong` attribute, or none that is a Strong's number, are skipped.
List<TaggedWord> taggedWordsInUsfm(String usfm) {
  final out = <TaggedWord>[];
  for (final m in _wordMarker.allMatches(usfm)) {
    final attribute = _strongAttribute.firstMatch(m.group(3)!);
    if (attribute == null) continue;
    final strongs = <String>[];
    for (final raw in attribute.group(1)!.split(RegExp(r'[\s,;]+'))) {
      final n = normalizeStrong(raw);
      if (n != null && !strongs.contains(n)) strongs.add(n);
      if (strongs.length == maxStrongsPerWord) break;
    }
    if (strongs.isEmpty) continue;
    var text = cleanInline(m.group(2)!).replaceAll(_spaces, ' ').trim();
    if (text.isEmpty) continue;
    if (text.length > maxTaggedPhraseLength) {
      text = text.substring(0, maxTaggedPhraseLength);
    }
    out.add(TaggedWord(text, List.unmodifiable(strongs)));
  }
  return out;
}

// Footnotes, cross references and similar notes, removed with their text.
final RegExp _notes = RegExp(
  r'\\(f|fe|x|ef|ex|fig|va|vp|ca|rq)\s.*?\\\1\*',
  dotAll: true,
);
final RegExp _lineMarker = RegExp(r'^\\([a-z]+[0-9]*)(?:\s+|$)');
final RegExp _headingMarker = RegExp(r'^(s[0-9]?|ms[0-9]?|mr|sr|r|d|qa|sp)$');
final RegExp _verseMarker = RegExp(r'\\v\s+(\d{1,3})(?:-\d{1,3})?[a-z]?\s');

/// Tagged words for every verse of one USFM book, keyed by verse. Returns
/// null for files that are not one of the 66 books. Verse ranges (`\v 1-2`)
/// are kept under their first verse.
Map<VerseRef, List<TaggedWord>>? taggedWordsInUsfmBook(String usfm) {
  final source = usfm.replaceAll('\r\n', '\n').replaceAll(_notes, '');
  BibleBook? book;
  var chapter = 0;
  int? verse;
  final buffer = StringBuffer();
  final out = <VerseRef, List<TaggedWord>>{};

  void finish() {
    if (book != null && verse != null) {
      final words = taggedWordsInUsfm(buffer.toString());
      if (words.isNotEmpty) {
        final ref = VerseRef(book, chapter, verse!);
        out[ref] = [...?out[ref], ...words];
      }
    }
    buffer.clear();
    verse = null;
  }

  for (final raw in source.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final lineMarker = _lineMarker.firstMatch(line);
    final marker = lineMarker?.group(1);
    final rest = lineMarker == null ? line : line.substring(lineMarker.end);
    if (marker == 'id') {
      book = bookByCode(rest.split(' ').first.toUpperCase());
      if (book == null) return null;
      continue;
    }
    if (book == null) continue;
    if (marker == 'c') {
      finish();
      chapter = int.tryParse(rest.split(' ').first) ?? 0;
      if (chapter < 1 || chapter > book.chapterCount) {
        throw FormatException('${book.code}: bad chapter "$rest"');
      }
      continue;
    }
    if (chapter == 0) continue;
    // Headings are skipped, except a psalm title (`\d`) that starts a
    // verse, as in `\d \v 1 A Psalm of David.`
    if (marker != null &&
        _headingMarker.hasMatch(marker) &&
        !(marker == 'd' && _verseMarker.hasMatch('$rest '))) {
      continue;
    }
    // Split the line at each \v; text before the first belongs to the
    // verse already open.
    final text = '$line ';
    var start = 0;
    for (final m in _verseMarker.allMatches(text)) {
      if (verse != null) buffer.write(text.substring(start, m.start));
      finish();
      verse = int.parse(m.group(1)!);
      start = m.end;
    }
    if (verse != null) buffer.write(text.substring(start));
  }
  finish();
  return out;
}
