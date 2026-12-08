// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// The app's cross reference file format, `#FDXREF1`. This file has no
// Flutter imports so tool/build_cross_references.dart can use it.
//
// A file is UTF-8 text, one record per line, fields separated by tabs:
//
//   #FDXREF1
//   #source  <url>
//   #sha256  <checksum of the download>
//   #licence <licence>
//   #credit  <credit line>
//   GEN.1.1  JHN.1.1-3  HEB.11.3  PSA.33.6 ...
//
// Each data line is a verse code followed by the passages it points to,
// most relevant first. Passage codes use the deep-link form of
// [Passage.code].

import '../bible/reference.dart';

/// First line of every cross reference file.
const String crossReferenceMagic = '#FDXREF1';

/// Converts an OSIS book name, as used by OpenBible.info (such as `Gen`,
/// `1Sam` or `Phlm`), to its USFM code. Returns null if unknown.
String? osisToUsfm(String osis) => _osisBooks[osis];

const Map<String, String> _osisBooks = {
  'Gen': 'GEN',
  'Exod': 'EXO',
  'Lev': 'LEV',
  'Num': 'NUM',
  'Deut': 'DEU',
  'Josh': 'JOS',
  'Judg': 'JDG',
  'Ruth': 'RUT',
  '1Sam': '1SA',
  '2Sam': '2SA',
  '1Kgs': '1KI',
  '2Kgs': '2KI',
  '1Chr': '1CH',
  '2Chr': '2CH',
  'Ezra': 'EZR',
  'Neh': 'NEH',
  'Esth': 'EST',
  'Job': 'JOB',
  'Ps': 'PSA',
  'Prov': 'PRO',
  'Eccl': 'ECC',
  'Song': 'SNG',
  'Isa': 'ISA',
  'Jer': 'JER',
  'Lam': 'LAM',
  'Ezek': 'EZK',
  'Dan': 'DAN',
  'Hos': 'HOS',
  'Joel': 'JOL',
  'Amos': 'AMO',
  'Obad': 'OBA',
  'Jonah': 'JON',
  'Mic': 'MIC',
  'Nah': 'NAM',
  'Hab': 'HAB',
  'Zeph': 'ZEP',
  'Hag': 'HAG',
  'Zech': 'ZEC',
  'Mal': 'MAL',
  'Matt': 'MAT',
  'Mark': 'MRK',
  'Luke': 'LUK',
  'John': 'JHN',
  'Acts': 'ACT',
  'Rom': 'ROM',
  '1Cor': '1CO',
  '2Cor': '2CO',
  'Gal': 'GAL',
  'Eph': 'EPH',
  'Phil': 'PHP',
  'Col': 'COL',
  '1Thess': '1TH',
  '2Thess': '2TH',
  '1Tim': '1TI',
  '2Tim': '2TI',
  'Titus': 'TIT',
  'Phlm': 'PHM',
  'Heb': 'HEB',
  'Jas': 'JAS',
  '1Pet': '1PE',
  '2Pet': '2PE',
  '1John': '1JN',
  '2John': '2JN',
  '3John': '3JN',
  'Jude': 'JUD',
  'Rev': 'REV',
};

/// Parses one OSIS verse such as `Gen.1.1`. Returns null if malformed.
VerseRef? parseOsisVerse(String text) {
  final bits = text.trim().split('.');
  if (bits.length != 3) return null;
  final code = osisToUsfm(bits[0]);
  if (code == null) return null;
  final passage = Passage.tryParse('$code.${bits[1]}.${bits[2]}');
  return passage?.start;
}

/// Parses an OSIS verse or range such as `Prov.8.22-Prov.8.30`. Returns
/// null if malformed or outside the 66-book English versification.
Passage? parseOsisPassage(String text) {
  final parts = text.trim().split('-');
  if (parts.isEmpty || parts.length > 2) return null;
  final start = parseOsisVerse(parts[0]);
  if (start == null) return null;
  if (parts.length == 1) return Passage.verses(start);
  final end = parseOsisVerse(parts[1]);
  if (end == null || end.compareTo(start) < 0) return null;
  return Passage.verses(start, end);
}

/// Cross references for every verse, read from a `#FDXREF1` file.
///
/// Lines are indexed when the file is read and a verse's passages are
/// parsed only when asked for, so opening the file stays quick.
class CrossReferences {
  CrossReferences._(this._lines, this.meta);

  /// Reads a `#FDXREF1` file. Throws [FormatException] if the first line
  /// is not [crossReferenceMagic].
  factory CrossReferences.parse(String text) {
    final lines = text.split('\n');
    if (lines.isEmpty || lines.first.trim() != crossReferenceMagic) {
      throw const FormatException('Not a cross reference file');
    }
    final meta = <String, String>{};
    final index = <String, String>{};
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.isEmpty) continue;
      final tab = line.indexOf('\t');
      if (tab <= 0) continue;
      final key = line.substring(0, tab);
      final rest = line.substring(tab + 1);
      if (key.startsWith('#')) {
        meta[key.substring(1)] = rest.trim();
      } else {
        index[key] = rest;
      }
    }
    return CrossReferences._(index, meta);
  }

  final Map<String, String> _lines;

  /// Header fields such as `source`, `licence` and `credit`.
  final Map<String, String> meta;

  /// Number of verses that have at least one cross reference.
  int get verseCount => _lines.length;

  /// Passages that [ref] points to, most relevant first. Empty if none.
  /// Malformed entries are skipped.
  List<Passage> forVerse(VerseRef ref) {
    final line = _lines[ref.code];
    if (line == null) return const [];
    return [
      for (final code in line.split('\t'))
        if (Passage.tryParse(code) case final passage?) passage,
    ];
  }
}

/// Writes one data line: [verse] and its [passages], in order.
String crossReferenceLine(VerseRef verse, Iterable<Passage> passages) =>
    [verse.code, for (final p in passages) p.code].join('\t');
