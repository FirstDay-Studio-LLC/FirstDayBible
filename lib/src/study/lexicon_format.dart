// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// The Greek and Hebrew lexicons bundled with the app. They are built by
// tool/build_lexicon.dart from STEPBible Data's brief lexicons (TBESG and
// TBESH, CC BY 4.0, credited to STEP Bible, https://www.stepbible.org).
//
// File format (`#FDLEX1`), UTF-8, one record per line, fields separated by
// tabs:
//
//   #FDLEX1<TAB><language: greek|hebrew>
//   #<meta key><TAB><value>                 (source, sha256, licence, credit)
//   <key><TAB><strong><TAB><lemma><TAB><transliteration><TAB><morph>
//       <TAB><gloss><TAB><definition>
//
// `key` is the extended Strong's number (such as H0001G), unique in a file.
// `strong` is the plain Strong's number it belongs to (such as H0001).
// The definition is plain text; a backslash escapes a newline (`\n`) or a
// backslash (`\\`).

import 'dart:convert';

/// Which lexicon an entry belongs to.
enum LexiconLanguage {
  greek('greek', 'G', 'Greek'),
  hebrew('hebrew', 'H', 'Hebrew');

  const LexiconLanguage(this.id, this.prefix, this.label);

  /// The name used in the file header.
  final String id;

  /// The letter Strong's numbers start with.
  final String prefix;

  /// The language name shown to people.
  final String label;

  /// Asset path of the compressed lexicon.
  String get assetPath => 'assets/lexicon/$id.fdl.gz';
}

/// Which dictionary a Strong's number is looked up in.
enum StrongsDictionary {
  /// STEPBible's brief lexicons (TBESG and TBESH), the default.
  brief('Brief lexicon', 'STEPBible, based on Abbott-Smith and BDB'),

  /// Strong's own Hebrew and Greek dictionaries (1890).
  strongs("Strong's dictionary", 'James Strong, 1890');

  const StrongsDictionary(this.label, this.description);

  /// Name shown to people.
  final String label;

  /// Where it comes from, shown under the name.
  final String description;

  /// Asset path of this dictionary's compressed lexicon for [language].
  String assetPath(LexiconLanguage language) => switch (this) {
    brief => language.assetPath,
    strongs => 'assets/lexicon/strongs-${language.id}.fdl.gz',
  };
}

/// One lexicon entry: a Greek or Hebrew word with its Strong's number.
class LexiconEntry {
  const LexiconEntry({
    required this.key,
    required this.strong,
    required this.lemma,
    required this.transliteration,
    required this.morph,
    required this.gloss,
    required this.definition,
  });

  /// Extended Strong's number, such as `H0001G` or `G0026`.
  final String key;

  /// Plain Strong's number, such as `H0001`.
  final String strong;

  /// The word in Greek or Hebrew.
  final String lemma;

  /// The word in Latin letters.
  final String transliteration;

  /// STEPBible's short grammar code, such as `G:N-F`.
  final String morph;

  /// A short English meaning.
  final String gloss;

  /// The definition as plain text, with line breaks.
  final String definition;

  /// The kind of word in plain English, such as "Greek noun (feminine)".
  String get wordKind => describeMorph(morph);
}

/// A parsed lexicon file.
class Lexicon {
  Lexicon._(this.language, this.meta, this._entries) {
    for (final entry in _entries) {
      _byKey[entry.key] = entry;
      (_byStrong[entry.strong] ??= []).add(entry);
    }
  }

  /// Parses an `#FDLEX1` file. Throws [FormatException] if it is malformed.
  factory Lexicon.parse(String text) {
    final lines = const LineSplitter().convert(text);
    if (lines.isEmpty) throw const FormatException('Empty lexicon file');
    final header = lines.first.split('\t');
    if (header.length != 2 || header[0] != '#FDLEX1') {
      throw const FormatException('Not a lexicon file');
    }
    final language = LexiconLanguage.values.where((l) => l.id == header[1]);
    if (language.isEmpty) {
      throw FormatException('Unknown lexicon language "${header[1]}"');
    }
    final lang = language.first;
    final meta = <String, String>{};
    final entries = <LexiconEntry>[];
    final keys = <String>{};
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.isEmpty) continue;
      final fields = line.split('\t');
      if (line.startsWith('#')) {
        if (fields.length != 2) {
          throw FormatException('Bad meta line ${i + 1}');
        }
        meta[fields[0].substring(1)] = fields[1];
        continue;
      }
      if (fields.length != 7) {
        throw FormatException('Line ${i + 1} has ${fields.length} fields');
      }
      final key = fields[0];
      final strong = fields[1];
      if (normalizeStrong(key) == null ||
          normalizeStrong(strong) != strong ||
          !key.startsWith(lang.prefix)) {
        throw FormatException('Bad Strong\'s number on line ${i + 1}');
      }
      if (!keys.add(key)) {
        throw FormatException('$key appears twice');
      }
      entries.add(
        LexiconEntry(
          key: key,
          strong: strong,
          lemma: fields[2],
          transliteration: fields[3],
          morph: fields[4],
          gloss: fields[5],
          definition: unescapeField(fields[6]),
        ),
      );
    }
    return Lexicon._(lang, meta, List.unmodifiable(entries));
  }

  /// Greek or Hebrew.
  final LexiconLanguage language;

  /// Source, checksum, licence and credit of the data.
  final Map<String, String> meta;

  final List<LexiconEntry> _entries;
  final Map<String, LexiconEntry> _byKey = {};
  final Map<String, List<LexiconEntry>> _byStrong = {};
  List<(String, String)>? _folded;

  /// Every entry, in file order.
  List<LexiconEntry> get entries => _entries;

  /// The entries for a Strong's number typed in any common form (`G26`,
  /// `g0026`, `H430`, `H0001G`). An extended number finds that one entry;
  /// a plain number finds every entry that shares it.
  List<LexiconEntry> lookup(String number) {
    final normal = normalizeStrong(number);
    if (normal == null || !normal.startsWith(language.prefix)) return const [];
    final exact = _byKey[normal];
    if (exact != null) return [exact];
    final shared = _byStrong[normal];
    if (shared != null) return List.unmodifiable(shared);
    final extended = _byKey[_upperLastLetter(normal)];
    return extended == null ? const [] : [extended];
  }

  /// Entries whose gloss, transliteration or lemma contains every word of
  /// [query], best matches first (gloss starts with the query, then the
  /// rest in Strong's order). At most [limit] results.
  List<LexiconEntry> search(String query, {int limit = 100}) {
    final words = foldForSearch(query)
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return const [];
    final first = <LexiconEntry>[];
    final rest = <LexiconEntry>[];
    final phrase = words.join(' ');
    final folded = _folded ??= [
      for (final e in _entries)
        (
          foldForSearch(e.gloss),
          // Dots only divide syllables: "sha.lom" is found by "shalom".
          '${foldForSearch(e.gloss)} '
              '${foldForSearch(e.transliteration.replaceAll('.', ''))} '
              '${foldForSearch(e.lemma)}',
        ),
    ];
    for (var i = 0; i < _entries.length; i++) {
      final (gloss, haystack) = folded[i];
      if (!words.every(haystack.contains)) continue;
      (gloss.startsWith(phrase) ? first : rest).add(_entries[i]);
      if (first.length >= limit) break;
    }
    return List.unmodifiable([...first, ...rest].take(limit));
  }
}

String _upperLastLetter(String strong) => strong.length == 6
    ? '${strong.substring(0, 5)}${strong[5].toUpperCase()}'
    : strong;

final RegExp _strongPattern = RegExp(r'^([GHgh])0*(\d{1,4})([A-Za-z]?)$');

/// Puts a Strong's number into the form used in the lexicon files: a capital
/// G or H, four digits and an optional letter (`g26` → `G0026`,
/// `h430g` → `H0430g`). The letter keeps its case, because STEPBible uses
/// lower case for variants of the original Strong's numbers (`H0001a`) and
/// capitals for its extended numbers (`H0001G`). Returns null if [input] is
/// not a Strong's number.
String? normalizeStrong(String input) {
  final match = _strongPattern.firstMatch(input.trim());
  if (match == null) return null;
  final digits = match.group(2)!;
  if (int.parse(digits) == 0) return null;
  return '${match.group(1)!.toUpperCase()}${digits.padLeft(4, '0')}'
      '${match.group(3)!}';
}

/// Lower-cases [text], removes Greek and Hebrew accents and vowel points,
/// and turns punctuation into spaces, so searches match loosely.
String foldForSearch(String text) {
  final out = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    // Combining marks: Greek accents, Hebrew points and cantillation.
    if ((rune >= 0x0300 && rune <= 0x036F) ||
        (rune >= 0x0591 && rune <= 0x05C7)) {
      continue;
    }
    final base = _greekBase[rune];
    if (base != null) {
      out.writeCharCode(base);
    } else if (rune == 0x3C2) {
      out.writeCharCode(0x3C3); // final sigma
    } else if (_isWordRune(rune)) {
      out.writeCharCode(rune);
    } else {
      out.write(' ');
    }
  }
  return out.toString().replaceAll(RegExp(' +'), ' ').trim();
}

bool _isWordRune(int rune) =>
    (rune >= 0x30 && rune <= 0x39) ||
    (rune >= 0x61 && rune <= 0x7A) ||
    (rune >= 0xC0 && (rune < 0x2000 || rune > 0x206F));

/// Greek letters with accents or breathings, mapped to the plain small
/// letter (generated from Unicode's decompositions).
const Map<int, int> _greekBase = {
  // The long e and o of transliterations, such as "agapē".
  0x113: 0x65,
  0x14D: 0x6F,
  0x386: 0x3B1,
  0x388: 0x3B5,
  0x389: 0x3B7,
  0x38A: 0x3B9,
  0x38C: 0x3BF,
  0x38E: 0x3C5,
  0x38F: 0x3C9,
  0x390: 0x3B9,
  0x391: 0x3B1,
  0x392: 0x3B2,
  0x393: 0x3B3,
  0x394: 0x3B4,
  0x395: 0x3B5,
  0x396: 0x3B6,
  0x397: 0x3B7,
  0x398: 0x3B8,
  0x399: 0x3B9,
  0x39A: 0x3BA,
  0x39B: 0x3BB,
  0x39C: 0x3BC,
  0x39D: 0x3BD,
  0x39E: 0x3BE,
  0x39F: 0x3BF,
  0x3A0: 0x3C0,
  0x3A1: 0x3C1,
  0x3A3: 0x3C3,
  0x3A4: 0x3C4,
  0x3A5: 0x3C5,
  0x3A6: 0x3C6,
  0x3A7: 0x3C7,
  0x3A8: 0x3C8,
  0x3A9: 0x3C9,
  0x3AA: 0x3B9,
  0x3AB: 0x3C5,
  0x3AC: 0x3B1,
  0x3AD: 0x3B5,
  0x3AE: 0x3B7,
  0x3AF: 0x3B9,
  0x3B0: 0x3C5,
  0x3CA: 0x3B9,
  0x3CB: 0x3C5,
  0x3CC: 0x3BF,
  0x3CD: 0x3C5,
  0x3CE: 0x3C9,
  0x3F4: 0x3B8,
  0x1F00: 0x3B1,
  0x1F01: 0x3B1,
  0x1F02: 0x3B1,
  0x1F03: 0x3B1,
  0x1F04: 0x3B1,
  0x1F05: 0x3B1,
  0x1F06: 0x3B1,
  0x1F07: 0x3B1,
  0x1F08: 0x3B1,
  0x1F09: 0x3B1,
  0x1F0A: 0x3B1,
  0x1F0B: 0x3B1,
  0x1F0C: 0x3B1,
  0x1F0D: 0x3B1,
  0x1F0E: 0x3B1,
  0x1F0F: 0x3B1,
  0x1F10: 0x3B5,
  0x1F11: 0x3B5,
  0x1F12: 0x3B5,
  0x1F13: 0x3B5,
  0x1F14: 0x3B5,
  0x1F15: 0x3B5,
  0x1F18: 0x3B5,
  0x1F19: 0x3B5,
  0x1F1A: 0x3B5,
  0x1F1B: 0x3B5,
  0x1F1C: 0x3B5,
  0x1F1D: 0x3B5,
  0x1F20: 0x3B7,
  0x1F21: 0x3B7,
  0x1F22: 0x3B7,
  0x1F23: 0x3B7,
  0x1F24: 0x3B7,
  0x1F25: 0x3B7,
  0x1F26: 0x3B7,
  0x1F27: 0x3B7,
  0x1F28: 0x3B7,
  0x1F29: 0x3B7,
  0x1F2A: 0x3B7,
  0x1F2B: 0x3B7,
  0x1F2C: 0x3B7,
  0x1F2D: 0x3B7,
  0x1F2E: 0x3B7,
  0x1F2F: 0x3B7,
  0x1F30: 0x3B9,
  0x1F31: 0x3B9,
  0x1F32: 0x3B9,
  0x1F33: 0x3B9,
  0x1F34: 0x3B9,
  0x1F35: 0x3B9,
  0x1F36: 0x3B9,
  0x1F37: 0x3B9,
  0x1F38: 0x3B9,
  0x1F39: 0x3B9,
  0x1F3A: 0x3B9,
  0x1F3B: 0x3B9,
  0x1F3C: 0x3B9,
  0x1F3D: 0x3B9,
  0x1F3E: 0x3B9,
  0x1F3F: 0x3B9,
  0x1F40: 0x3BF,
  0x1F41: 0x3BF,
  0x1F42: 0x3BF,
  0x1F43: 0x3BF,
  0x1F44: 0x3BF,
  0x1F45: 0x3BF,
  0x1F48: 0x3BF,
  0x1F49: 0x3BF,
  0x1F4A: 0x3BF,
  0x1F4B: 0x3BF,
  0x1F4C: 0x3BF,
  0x1F4D: 0x3BF,
  0x1F50: 0x3C5,
  0x1F51: 0x3C5,
  0x1F52: 0x3C5,
  0x1F53: 0x3C5,
  0x1F54: 0x3C5,
  0x1F55: 0x3C5,
  0x1F56: 0x3C5,
  0x1F57: 0x3C5,
  0x1F59: 0x3C5,
  0x1F5B: 0x3C5,
  0x1F5D: 0x3C5,
  0x1F5F: 0x3C5,
  0x1F60: 0x3C9,
  0x1F61: 0x3C9,
  0x1F62: 0x3C9,
  0x1F63: 0x3C9,
  0x1F64: 0x3C9,
  0x1F65: 0x3C9,
  0x1F66: 0x3C9,
  0x1F67: 0x3C9,
  0x1F68: 0x3C9,
  0x1F69: 0x3C9,
  0x1F6A: 0x3C9,
  0x1F6B: 0x3C9,
  0x1F6C: 0x3C9,
  0x1F6D: 0x3C9,
  0x1F6E: 0x3C9,
  0x1F6F: 0x3C9,
  0x1F70: 0x3B1,
  0x1F71: 0x3B1,
  0x1F72: 0x3B5,
  0x1F73: 0x3B5,
  0x1F74: 0x3B7,
  0x1F75: 0x3B7,
  0x1F76: 0x3B9,
  0x1F77: 0x3B9,
  0x1F78: 0x3BF,
  0x1F79: 0x3BF,
  0x1F7A: 0x3C5,
  0x1F7B: 0x3C5,
  0x1F7C: 0x3C9,
  0x1F7D: 0x3C9,
  0x1F80: 0x3B1,
  0x1F81: 0x3B1,
  0x1F82: 0x3B1,
  0x1F83: 0x3B1,
  0x1F84: 0x3B1,
  0x1F85: 0x3B1,
  0x1F86: 0x3B1,
  0x1F87: 0x3B1,
  0x1F88: 0x3B1,
  0x1F89: 0x3B1,
  0x1F8A: 0x3B1,
  0x1F8B: 0x3B1,
  0x1F8C: 0x3B1,
  0x1F8D: 0x3B1,
  0x1F8E: 0x3B1,
  0x1F8F: 0x3B1,
  0x1F90: 0x3B7,
  0x1F91: 0x3B7,
  0x1F92: 0x3B7,
  0x1F93: 0x3B7,
  0x1F94: 0x3B7,
  0x1F95: 0x3B7,
  0x1F96: 0x3B7,
  0x1F97: 0x3B7,
  0x1F98: 0x3B7,
  0x1F99: 0x3B7,
  0x1F9A: 0x3B7,
  0x1F9B: 0x3B7,
  0x1F9C: 0x3B7,
  0x1F9D: 0x3B7,
  0x1F9E: 0x3B7,
  0x1F9F: 0x3B7,
  0x1FA0: 0x3C9,
  0x1FA1: 0x3C9,
  0x1FA2: 0x3C9,
  0x1FA3: 0x3C9,
  0x1FA4: 0x3C9,
  0x1FA5: 0x3C9,
  0x1FA6: 0x3C9,
  0x1FA7: 0x3C9,
  0x1FA8: 0x3C9,
  0x1FA9: 0x3C9,
  0x1FAA: 0x3C9,
  0x1FAB: 0x3C9,
  0x1FAC: 0x3C9,
  0x1FAD: 0x3C9,
  0x1FAE: 0x3C9,
  0x1FAF: 0x3C9,
  0x1FB0: 0x3B1,
  0x1FB1: 0x3B1,
  0x1FB2: 0x3B1,
  0x1FB3: 0x3B1,
  0x1FB4: 0x3B1,
  0x1FB6: 0x3B1,
  0x1FB7: 0x3B1,
  0x1FB8: 0x3B1,
  0x1FB9: 0x3B1,
  0x1FBA: 0x3B1,
  0x1FBB: 0x3B1,
  0x1FBC: 0x3B1,
  0x1FBE: 0x3B9,
  0x1FC2: 0x3B7,
  0x1FC3: 0x3B7,
  0x1FC4: 0x3B7,
  0x1FC6: 0x3B7,
  0x1FC7: 0x3B7,
  0x1FC8: 0x3B5,
  0x1FC9: 0x3B5,
  0x1FCA: 0x3B7,
  0x1FCB: 0x3B7,
  0x1FCC: 0x3B7,
  0x1FD0: 0x3B9,
  0x1FD1: 0x3B9,
  0x1FD2: 0x3B9,
  0x1FD3: 0x3B9,
  0x1FD6: 0x3B9,
  0x1FD7: 0x3B9,
  0x1FD8: 0x3B9,
  0x1FD9: 0x3B9,
  0x1FDA: 0x3B9,
  0x1FDB: 0x3B9,
  0x1FE0: 0x3C5,
  0x1FE1: 0x3C5,
  0x1FE2: 0x3C5,
  0x1FE3: 0x3C5,
  0x1FE4: 0x3C1,
  0x1FE5: 0x3C1,
  0x1FE6: 0x3C5,
  0x1FE7: 0x3C5,
  0x1FE8: 0x3C5,
  0x1FE9: 0x3C5,
  0x1FEA: 0x3C5,
  0x1FEB: 0x3C5,
  0x1FEC: 0x3C1,
  0x1FF2: 0x3C9,
  0x1FF3: 0x3C9,
  0x1FF4: 0x3C9,
  0x1FF6: 0x3C9,
  0x1FF7: 0x3C9,
  0x1FF8: 0x3BF,
  0x1FF9: 0x3BF,
  0x1FFA: 0x3C9,
  0x1FFB: 0x3C9,
  0x1FFC: 0x3C9,
};

/// Escapes a definition for one line of a lexicon file.
String escapeField(String text) => text
    .replaceAll('\\', r'\\')
    .replaceAll('\t', ' ')
    .replaceAll('\r', '')
    .replaceAll('\n', r'\n');

/// Reverses [escapeField].
String unescapeField(String text) {
  if (!text.contains('\\')) return text;
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == '\\' && i + 1 < text.length) {
      final next = text[++i];
      out.write(next == 'n' ? '\n' : next);
    } else {
      out.write(c);
    }
  }
  return out.toString();
}

/// Turns one of STEPBible's lexicon definitions, which use a few HTML tags
/// (`<br>`, `<b>`, `<i>`, `<ref=...>`), into plain text with line breaks.
/// Every tag is removed; only its text is kept.
String lexiconHtmlToText(String html) {
  var text = html
      .replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp('<[^>]*>'), '')
      .replaceAll('__', '  ');
  text = text
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&');
  final lines = text
      .split('\n')
      .map((l) => l.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .where((l) => l.isNotEmpty);
  return lines.join('\n');
}

const Map<String, String> _languages = {
  'G': 'Greek',
  'H': 'Hebrew',
  'A': 'Aramaic',
};

// Parts of speech, from the codes STEPBible's lexicons use (Robinson's codes
// for Greek, OpenScriptures-style names for Hebrew and Aramaic).
const Map<String, String> _kinds = {
  'V': 'verb',
  'N': 'noun',
  'A': 'adjective',
  'ADV': 'adverb',
  'Adv': 'adverb',
  'PREP': 'preposition',
  'Prep': 'preposition',
  'CONJ': 'conjunction',
  'Conj': 'conjunction',
  'PRT': 'particle',
  'Part': 'particle',
  'INJ': 'interjection',
  'Intj': 'interjection',
  'COND': 'conditional',
  'Cond': 'conditional',
  'Neg': 'negative',
  'Intg': 'interrogative',
  'T': 'article',
  'P': 'personal pronoun',
  'PerP': 'personal pronoun',
  'R': 'relative pronoun',
  'RelP': 'relative pronoun',
  'D': 'demonstrative pronoun',
  'DemP': 'demonstrative pronoun',
  'F': 'reflexive pronoun',
  'S': 'possessive pronoun',
  'C': 'reciprocal pronoun',
  'K': 'correlative pronoun',
  'I': 'interrogative pronoun',
  'X': 'indefinite pronoun',
  'IndP': 'indefinite pronoun',
};

const Map<String, String> _genders = {
  'M': 'masculine',
  'F': 'feminine',
  'N': 'neuter',
  'M/F': 'masculine or feminine',
  'M/N': 'masculine or neuter',
};

/// Describes a STEPBible lexicon grammar code in plain English, such as
/// `G:N-F` → "Greek noun (feminine)" and `N:N-M-P` → "Name of a person".
/// A code with alternatives (`G:A / G:ADV`) or parts (`G:PRT-N+G:CONJ`) is
/// described part by part. Unknown codes are returned as they are.
String describeMorph(String code) {
  final trimmed = code.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.contains('/') && trimmed.contains(' ')) {
    return _describeAll(trimmed.split('/'), ' or ', trimmed);
  }
  if (trimmed.contains('+')) {
    return _describeAll(trimmed.split('+'), ' + ', trimmed);
  }
  return _describeOne(trimmed) ?? trimmed;
}

String _describeAll(List<String> parts, String joiner, String code) {
  final described = <String>[];
  for (final part in parts) {
    final d = _describeOne(part.trim());
    if (d == null) return code;
    described.add(d);
  }
  return described.join(joiner);
}

String? _describeOne(String code) {
  if (code.length < 3 || code[1] != ':') return null;
  final parts = code.substring(2).split('-');
  if (code[0] == 'N') {
    if (parts.first != 'N' && parts.first != 'A') return null;
    final what = parts.length > 2 ? parts[2] : '';
    if (what.startsWith('P')) return 'Name of a person';
    if (what.startsWith('L')) return 'Name of a place';
    return 'Name';
  }
  final language = _languages[code[0]];
  if (language == null) return null;
  final kind = _kinds[parts.first];
  if (kind == null) return null;
  final gender = (parts.first == 'N' || parts.first == 'A') && parts.length > 1
      ? _genders[parts[1]]
      : null;
  return gender == null ? '$language $kind' : '$language $kind ($gender)';
}
