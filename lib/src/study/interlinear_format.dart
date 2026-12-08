// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// The Greek New Testament interlinear: each verse's Greek words with a
// transliteration, an English gloss, Strong's numbers and grammar, from
// STEPBible's Translators Amalgamated Greek NT (TAGNT, CC BY 4.0).
//
// This file has no Flutter imports, so tool/build_interlinear.dart can use
// it to write the bundled file and check that the app can read it back.
//
// File format (`#FDINT1`, UTF-8 text, gzip-compressed in the app):
//
//   #FDINT1<TAB>greek-nt
//   #<key><TAB><value>          metadata (source, sha256, licence, credit)
//   @<BOOK><TAB><chapter>       a chapter, by USFM book code
//   =<verse>                    a verse of that chapter
//   <word line>                 one Greek word of that verse
//
// A word line has six tab-separated fields: where the word is found (`N`
// for the Nestle-Aland text that most modern translations use, `K` for
// words found only in the text behind the KJV), the Greek word, its
// transliteration, an English gloss, its Strong's numbers and its grammar
// codes. A word that joins two words (such as κἀγώ, "and I") has several
// Strong's numbers and grammar codes, separated by `+`.

/// Where a word is found.
enum WordSource {
  /// The Nestle-Aland text (NA27/NA28) used by most modern translations.
  nestleAland('N'),

  /// Only in the Greek text behind the KJV (Scrivener's 1894 Textus
  /// Receptus), not in Nestle-Aland.
  traditional('K');

  const WordSource(this.code);

  /// The letter used in the file.
  final String code;
}

/// One Greek word in a verse.
class InterlinearWord {
  const InterlinearWord({
    required this.source,
    required this.greek,
    required this.transliteration,
    required this.english,
    required this.strongs,
    required this.grammar,
  });

  final WordSource source;

  /// The Greek word as printed, with any punctuation after it.
  final String greek;
  final String transliteration;

  /// A short English gloss. Words in angle brackets (`<the>`) are usually
  /// left untranslated.
  final String english;

  /// Strong's numbers, such as `G2316`. Usually one; a joined word has two
  /// or more.
  final List<String> strongs;

  /// Grammar codes, such as `N-NSM` or `V-AAI-3S`, one per Strong's number.
  final List<String> grammar;

  /// The grammar in words, such as "noun, nominative singular masculine".
  String get grammarText => grammar.map(describeGreekGrammar).join(' + ');
}

/// One verse of the interlinear.
class InterlinearVerse {
  const InterlinearVerse(this.verse, this.words);

  final int verse;
  final List<InterlinearWord> words;

  /// The words to show: every Nestle-Aland word, plus the words found only
  /// in the KJV's Greek text when [traditional] is true.
  List<InterlinearWord> wordsFor({required bool traditional}) => [
    for (final w in words)
      if (traditional || w.source == WordSource.nestleAland) w,
  ];
}

/// The whole Greek New Testament interlinear.
class GreekInterlinear {
  GreekInterlinear._(this.meta, this._chapters);

  /// Reads a `#FDINT1` file. Throws [FormatException] if it is not one.
  factory GreekInterlinear.parse(String text) {
    final lines = text.split('\n');
    if (lines.isEmpty || !lines.first.startsWith('#FDINT1\t')) {
      throw const FormatException('Not a FirstDay interlinear file');
    }
    final meta = <String, String>{};
    final chapters = <String, List<InterlinearVerse>>{};
    List<InterlinearVerse>? verses;
    List<InterlinearWord>? words;
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.isEmpty) continue;
      switch (line[0]) {
        case '#':
          final tab = line.indexOf('\t');
          if (tab > 1) meta[line.substring(1, tab)] = line.substring(tab + 1);
        case '@':
          final parts = line.substring(1).split('\t');
          final chapter = parts.length == 2 ? int.tryParse(parts[1]) : null;
          if (chapter == null || chapter < 1) {
            throw FormatException('Bad chapter line ${i + 1}');
          }
          verses = chapters.putIfAbsent(_key(parts[0], chapter), () => []);
          words = null;
        case '=':
          final verse = int.tryParse(line.substring(1));
          if (verses == null || verse == null || verse < 1) {
            throw FormatException('Bad verse line ${i + 1}');
          }
          words = [];
          verses.add(InterlinearVerse(verse, words));
        default:
          final f = line.split('\t');
          if (words == null || f.length != 6) {
            throw FormatException('Bad word line ${i + 1}');
          }
          final source = switch (f[0]) {
            'N' => WordSource.nestleAland,
            'K' => WordSource.traditional,
            _ => throw FormatException('Bad word source line ${i + 1}'),
          };
          words.add(
            InterlinearWord(
              source: source,
              greek: f[1],
              transliteration: f[2],
              english: f[3],
              strongs: f[4].split('+'),
              grammar: f[5].split('+'),
            ),
          );
      }
    }
    return GreekInterlinear._(meta, chapters);
  }

  /// Metadata from the file's `#` lines (source, sha256, licence, credit).
  final Map<String, String> meta;
  final Map<String, List<InterlinearVerse>> _chapters;

  /// Number of chapters in the file.
  int get chapterCount => _chapters.length;

  /// The verses of a chapter, by USFM book code; empty if the book is not
  /// in the New Testament.
  List<InterlinearVerse> chapter(String bookCode, int chapter) =>
      _chapters[_key(bookCode, chapter)] ?? const [];

  static String _key(String book, int chapter) => '$book.$chapter';
}

/// STEPBible book abbreviations (as used in TAGNT) to USFM codes.
const Map<String, String> tagntBooks = {
  'Mat': 'MAT',
  'Mrk': 'MRK',
  'Luk': 'LUK',
  'Jhn': 'JHN',
  'Act': 'ACT',
  'Rom': 'ROM',
  '1Co': '1CO',
  '2Co': '2CO',
  'Gal': 'GAL',
  'Eph': 'EPH',
  'Php': 'PHP',
  'Col': 'COL',
  '1Th': '1TH',
  '2Th': '2TH',
  '1Ti': '1TI',
  '2Ti': '2TI',
  'Tit': 'TIT',
  'Phm': 'PHM',
  'Heb': 'HEB',
  'Jas': 'JAS',
  '1Pe': '1PE',
  '2Pe': '2PE',
  '1Jn': '1JN',
  '2Jn': '2JN',
  '3Jn': '3JN',
  'Jud': 'JUD',
  'Rev': 'REV',
};

/// One word line of TAGNT, read by [parseTagntWord].
class TagntWord {
  const TagntWord({
    required this.book,
    required this.chapter,
    required this.verse,
    required this.word,
  });

  /// USFM book code.
  final String book;
  final int chapter;

  /// The verse number in TAGNT's own (NRSV) numbering.
  final int verse;
  final InterlinearWord word;
}

final RegExp _tagntRef = RegExp(
  r'^([1-3]?[A-Z][a-z]{1,2})\.(\d+)\.(\d+)'
  r'(?:[\[\(\{][\d.]+[\]\)\}])?#\d+=([A-Za-z()]+)$',
);
final RegExp _greekAndTranslit = RegExp(r'^(.+) \(([^()]+)\)$');
final RegExp _strongAndGrammar = RegExp(r'^(G\d{4,5}[A-Za-z]?)=([A-Z0-9-]+)$');

/// Reads one word line of STEPBible's TAGNT file. Returns null for lines
/// that are not word lines, and for words found in neither the
/// Nestle-Aland text nor the KJV's Greek text (TAGNT type "O" only).
/// Throws [FormatException] for a word line it cannot read.
TagntWord? parseTagntWord(String line) {
  final f = line.split('\t');
  final ref = _tagntRef.firstMatch(f.first.trim());
  if (ref == null) return null;
  final book = tagntBooks[ref.group(1)];
  if (book == null) throw FormatException('Unknown book in ${f.first}');
  if (f.length < 4) throw FormatException('Short line ${f.first}');
  final type = ref.group(4)!;
  // The letters outside brackets say where the word is: N (Nestle-Aland),
  // K (KJV's text), O (others); lower case is a minor difference.
  final main = type.replaceAll(RegExp(r'\([^)]*\)'), '').toUpperCase();
  final WordSource source;
  if (main.startsWith('N')) {
    source = WordSource.nestleAland;
  } else if (main.startsWith('K')) {
    source = WordSource.traditional;
  } else {
    return null;
  }
  final gt = _greekAndTranslit.firstMatch(f[1].trim());
  if (gt == null) throw FormatException('Bad Greek in ${f.first}');
  final strongs = <String>[];
  final grammar = <String>[];
  for (final part in f[3].split(' + ')) {
    final sg = _strongAndGrammar.firstMatch(part.trim());
    if (sg == null) throw FormatException('Bad Strong\'s in ${f.first}');
    strongs.add(sg.group(1)!);
    grammar.add(sg.group(2)!);
  }
  String clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return TagntWord(
    book: book,
    chapter: int.parse(ref.group(2)!),
    verse: int.parse(ref.group(3)!),
    word: InterlinearWord(
      source: source,
      greek: clean(gt.group(1)!),
      transliteration: clean(gt.group(2)!),
      english: clean(f[2]),
      strongs: strongs,
      grammar: grammar,
    ),
  );
}

/// Writes one word as a `#FDINT1` word line.
String interlinearWordLine(InterlinearWord w) => [
  w.source.code,
  w.greek,
  w.transliteration,
  w.english,
  w.strongs.join('+'),
  w.grammar.join('+'),
].join('\t');

const Map<String, String> _partOfSpeech = {
  'N': 'noun',
  'V': 'verb',
  'A': 'adjective',
  'T': 'article',
  'P': 'personal pronoun',
  'R': 'relative pronoun',
  'C': 'reciprocal pronoun',
  'D': 'demonstrative pronoun',
  'K': 'correlative pronoun',
  'I': 'interrogative pronoun',
  'X': 'indefinite pronoun',
  'Q': 'correlative or interrogative pronoun',
  'F': 'reflexive pronoun',
  'S': 'possessive pronoun',
  'ADV': 'adverb',
  'CONJ': 'conjunction',
  'COND': 'conditional',
  'PREP': 'preposition',
  'PRT': 'particle',
  'INJ': 'interjection',
  'HEB': 'Hebrew word',
  'ARAM': 'Aramaic word',
};
const Map<String, String> _case = {
  'N': 'nominative',
  'G': 'genitive',
  'D': 'dative',
  'A': 'accusative',
  'V': 'vocative',
};
const Map<String, String> _number = {'S': 'singular', 'P': 'plural'};
const Map<String, String> _gender = {
  'M': 'masculine',
  'F': 'feminine',
  'N': 'neuter',
};
const Map<String, String> _tense = {
  'P': 'present',
  'I': 'imperfect',
  'F': 'future',
  'A': 'aorist',
  'R': 'perfect',
  'L': 'pluperfect',
};
const Map<String, String> _voice = {
  'A': 'active',
  'M': 'middle',
  'P': 'passive',
  'E': 'middle or passive',
  'D': 'middle deponent',
  'O': 'passive deponent',
  'N': 'middle or passive deponent',
};
const Map<String, String> _mood = {
  'I': 'indicative',
  'S': 'subjunctive',
  'O': 'optative',
  'M': 'imperative',
  'N': 'infinitive',
  'P': 'participle',
};

/// Describes a Greek grammar code from TAGNT in words, such as
/// `V-AAI-3S` → "verb, aorist active indicative, 3rd person singular".
/// Parts it does not know are left out; an unknown code is returned as is.
String describeGreekGrammar(String code) {
  final parts = code.split('-');
  final kind = _partOfSpeech[parts.first];
  if (kind == null) return code;
  final details = <String>[];
  if (parts.first == 'V' && parts.length > 1) {
    // Tense may have a "2" for second aorist etc.: V-2AAI-3S.
    final tvm = parts[1].replaceFirst(RegExp(r'^\d'), '');
    if (tvm.length >= 3) {
      details.add(
        [
          _tense[tvm[0]],
          _voice[tvm[1]],
          _mood[tvm[2]],
        ].whereType<String>().join(' '),
      );
    }
    if (parts.length > 2) details.add(_caseOrPerson(parts[2]));
  } else if (parts.length > 1) {
    details.add(_caseOrPerson(parts[1]));
  }
  final described = details.where((d) => d.isNotEmpty).join(', ');
  return described.isEmpty ? kind : '$kind, $described';
}

String _caseOrPerson(String s) {
  final person = RegExp(r'^([123])([NGDAV]?)([SP])([MFN]?)$').firstMatch(s);
  if (person != null) {
    return [
      '${person.group(1)}${_ordinal(person.group(1)!)} person',
      _case[person.group(2)],
      _number[person.group(3)],
      _gender[person.group(4)],
    ].whereType<String>().join(' ');
  }
  final cng = RegExp(r'^([NGDAV])([SP])([MFN]?)$').firstMatch(s);
  if (cng != null) {
    return [
      _case[cng.group(1)],
      _number[cng.group(2)],
      _gender[cng.group(3)],
    ].whereType<String>().join(' ');
  }
  return '';
}

String _ordinal(String digit) => switch (digit) {
  '1' => 'st',
  '2' => 'nd',
  _ => 'rd',
};
