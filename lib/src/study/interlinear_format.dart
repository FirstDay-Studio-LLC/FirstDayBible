// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// The interlinears: each verse's Greek (New Testament) or Hebrew and
// Aramaic (Old Testament) words with a transliteration, an English gloss,
// Strong's numbers and grammar, from STEPBible's Translators Amalgamated
// Greek NT (TAGNT) and Hebrew OT (TAHOT), both CC BY 4.0.
//
// This file has no Flutter imports, so tool/build_interlinear.dart can use
// it to write the bundled file and check that the app can read it back.
//
// File format (`#FDINT1`, UTF-8 text, gzip-compressed in the app):
//
//   #FDINT1<TAB><greek-nt or hebrew-ot>
//   #<key><TAB><value>          metadata (source, sha256, licence, credit)
//   @<BOOK><TAB><chapter>       a chapter, by USFM book code
//   =<verse>                    a verse of that chapter (0 is a psalm's
//                               title, which the Hebrew numbers as verse 1)
//   <word line>                 one word of that verse
//
// A word line has six tab-separated fields: where the word is found (`N`
// for the Nestle-Aland text that most modern translations use, `K` for
// words found only in the text behind the KJV, `M` for the Hebrew
// Masoretic text), the word, its transliteration, an English gloss, its
// Strong's numbers and its grammar codes. A word that joins two words (such
// as κἀγώ, "and I", or a Hebrew word with a prefix like בְּ, "in") has
// several Strong's numbers and grammar codes, separated by `+`. Hebrew
// grammar codes start with `H` (Hebrew) or `A` (Aramaic).

/// Where a word is found.
enum WordSource {
  /// The Nestle-Aland text (NA27/NA28) used by most modern translations.
  nestleAland('N'),

  /// Only in the Greek text behind the KJV (Scrivener's 1894 Textus
  /// Receptus), not in Nestle-Aland.
  traditional('K'),

  /// The Hebrew and Aramaic Masoretic text of the Old Testament (Leningrad
  /// Codex, with the scribes' marginal readings).
  masoretic('M');

  const WordSource(this.code);

  /// The letter used in the file.
  final String code;
}

/// One Greek, Hebrew or Aramaic word in a verse.
class InterlinearWord {
  const InterlinearWord({
    required this.source,
    required this.original,
    required this.transliteration,
    required this.english,
    required this.strongs,
    required this.grammar,
  });

  final WordSource source;

  /// The word as printed, with any punctuation after it.
  final String original;
  final String transliteration;

  /// A short English gloss. Words in angle brackets (`<the>`) are usually
  /// left untranslated.
  final String english;

  /// Strong's numbers, such as `G2316` or `H0430G`. Usually one; a joined
  /// word has two or more.
  final List<String> strongs;

  /// Grammar codes, such as `N-NSM`, `V-AAI-3S` or `HNcmpa`, one per
  /// Strong's number.
  final List<String> grammar;

  /// The grammar in words, such as "noun, nominative singular masculine".
  String get grammarText => grammar
      .map(
        source == WordSource.masoretic
            ? describeHebrewGrammar
            : describeGreekGrammar,
      )
      .join(' + ');

  /// True for an Old Testament word, which reads right to left.
  bool get isHebrew => source == WordSource.masoretic;
}

/// One verse of the interlinear.
class InterlinearVerse {
  const InterlinearVerse(this.verse, this.words);

  final int verse;
  final List<InterlinearWord> words;

  /// The words to show: every Nestle-Aland or Hebrew word, plus the words
  /// found only in the KJV's Greek text when [traditional] is true.
  List<InterlinearWord> wordsFor({required bool traditional}) => [
    for (final w in words)
      if (traditional || w.source != WordSource.traditional) w,
  ];
}

/// A whole interlinear: the Greek New Testament or the Hebrew Old
/// Testament.
class Interlinear {
  Interlinear._(this.meta, this._chapters);

  /// Reads a `#FDINT1` file. Throws [FormatException] if it is not one.
  factory Interlinear.parse(String text) {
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
          if (verses == null || verse == null || verse < 0) {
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
            'M' => WordSource.masoretic,
            _ => throw FormatException('Bad word source line ${i + 1}'),
          };
          words.add(
            InterlinearWord(
              source: source,
              original: f[1],
              transliteration: f[2],
              english: f[3],
              strongs: f[4].split('+'),
              grammar: f[5].split('+'),
            ),
          );
      }
    }
    return Interlinear._(meta, chapters);
  }

  /// Metadata from the file's `#` lines (source, sha256, licence, credit).
  final Map<String, String> meta;
  final Map<String, List<InterlinearVerse>> _chapters;

  /// Number of chapters in the file.
  int get chapterCount => _chapters.length;

  /// The verses of a chapter, by USFM book code; empty if the book is not
  /// in this interlinear.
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

/// One word line of TAGNT or TAHOT, read by [parseTagntWord] or
/// [parseTahotWord].
class ParsedWord {
  const ParsedWord({
    required this.book,
    required this.chapter,
    required this.verse,
    required this.word,
  });

  /// USFM book code.
  final String book;
  final int chapter;

  /// The verse number: TAGNT's own (NRSV) numbering, or TAHOT's English
  /// numbering.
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
ParsedWord? parseTagntWord(String line) {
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
  return ParsedWord(
    book: book,
    chapter: int.parse(ref.group(2)!),
    verse: int.parse(ref.group(3)!),
    word: InterlinearWord(
      source: source,
      original: clean(gt.group(1)!),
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
  w.original,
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

/// STEPBible book abbreviations (as used in TAHOT) to USFM codes.
const Map<String, String> tahotBooks = {
  'Gen': 'GEN',
  'Exo': 'EXO',
  'Lev': 'LEV',
  'Num': 'NUM',
  'Deu': 'DEU',
  'Jos': 'JOS',
  'Jdg': 'JDG',
  'Rut': 'RUT',
  '1Sa': '1SA',
  '2Sa': '2SA',
  '1Ki': '1KI',
  '2Ki': '2KI',
  '1Ch': '1CH',
  '2Ch': '2CH',
  'Ezr': 'EZR',
  'Neh': 'NEH',
  'Est': 'EST',
  'Job': 'JOB',
  'Psa': 'PSA',
  'Pro': 'PRO',
  'Ecc': 'ECC',
  'Sng': 'SNG',
  'Isa': 'ISA',
  'Jer': 'JER',
  'Lam': 'LAM',
  'Ezk': 'EZK',
  'Dan': 'DAN',
  'Hos': 'HOS',
  'Jol': 'JOL',
  'Amo': 'AMO',
  'Oba': 'OBA',
  'Jon': 'JON',
  'Mic': 'MIC',
  'Nam': 'NAM',
  'Hab': 'HAB',
  'Zep': 'ZEP',
  'Hag': 'HAG',
  'Zec': 'ZEC',
  'Mal': 'MAL',
};

final RegExp _tahotRef = RegExp(
  r'^([1-3]?[A-Z][a-z]{1,2})\.(\d+)\.(\d+)'
  r'(?:\([\d.]+\))?#\d+=([A-Za-z()+]+)$',
);
final RegExp _hebrewStrong = RegExp(r'^H\d{4}[A-Za-z]?$');

/// Reads one word line of STEPBible's TAHOT file. Verse numbers are the
/// English ones (TAHOT gives the Hebrew numbering in brackets; a psalm's
/// title is verse 0). Returns null for lines that are not word lines, for
/// empty placeholders, and for words not in the Leningrad Codex (TAHOT
/// types X, from Greek sources, and V, other manuscripts). For a scribal
/// correction the corrected reading (Qere) is kept.
/// Throws [FormatException] for a word line it cannot read.
ParsedWord? parseTahotWord(String line) {
  final f = line.split('\t');
  final ref = _tahotRef.firstMatch(f.first.trim());
  if (ref == null) return null;
  final book = tahotBooks[ref.group(1)];
  if (book == null) throw FormatException('Unknown book in ${f.first}');
  if (f.length < 6) throw FormatException('Short line ${f.first}');
  // L = Leningrad Codex, R = restored from a Leningrad parallel, Q = the
  // scribes' correction; letters in brackets are minor variants.
  final type = ref.group(4)![0];
  if (!const {'L', 'R', 'Q'}.contains(type)) return null;
  String clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
  // `/` divides a word's parts; `//` divides two words read as one.
  String words(String s) => clean(s.replaceAll('//', ' '));
  final hebrew = words(f[1].replaceAll(RegExp(r'(?<!/)/(?!/)|\\'), ''));
  if (hebrew.isEmpty) return null;
  // Punctuation (sof pasuq, maqqef, paragraph marks) follows a backslash;
  // `{}` marks the main word and `+` a name joined to the next word.
  final strongParts = f[4]
      .replaceAll(RegExp(r'\\[^/]*'), '')
      .replaceAll(RegExp('[{}+]'), '')
      .split('/')
      .map((s) => s.trim())
      .toList();
  final grammarField = f[5].trim();
  if (grammarField.isEmpty || !'HA'.contains(grammarField[0])) {
    throw FormatException('Bad grammar in ${f.first}');
  }
  final language = grammarField[0];
  final grammarParts = grammarField.substring(1).split('/');
  if (grammarParts.length != strongParts.length) {
    throw FormatException('Grammar does not match words in ${f.first}');
  }
  // A part with no grammar is a divider (`//`) or a maqqef (H9014).
  final strongs = <String>[];
  final grammar = <String>[];
  for (var i = 0; i < strongParts.length; i++) {
    final g = grammarParts[i].trim();
    if (g.isEmpty) continue;
    if (!_hebrewStrong.hasMatch(strongParts[i]) || g.contains(' ')) {
      throw FormatException('Bad Strong\'s in ${f.first}');
    }
    strongs.add(strongParts[i]);
    grammar.add('$language$g');
  }
  if (strongs.isEmpty) throw FormatException('No words in ${f.first}');
  return ParsedWord(
    book: book,
    chapter: int.parse(ref.group(2)!),
    verse: int.parse(ref.group(3)!),
    word: InterlinearWord(
      source: WordSource.masoretic,
      original: hebrew,
      transliteration: words(f[2].replaceAll(RegExp(r'(?<!/)/(?!/)'), '')),
      english: words(f[3].replaceAll(RegExp(r'(?<!/)/(?!/)'), ' ')),
      strongs: strongs,
      grammar: grammar,
    ),
  );
}

const Map<String, String> _hebrewGender = {
  'm': 'masculine',
  'f': 'feminine',
  'b': 'common',
  'c': 'common',
};
const Map<String, String> _hebrewNumber = {
  's': 'singular',
  'p': 'plural',
  'd': 'dual',
};
const Map<String, String> _hebrewState = {
  'a': 'absolute',
  'c': 'construct',
  'd': 'determined',
};
const Map<String, String> _hebrewStem = {
  'q': 'qal',
  'N': 'niphal',
  'p': 'piel',
  'P': 'pual',
  'h': 'hiphil',
  'H': 'hophal',
  't': 'hithpael',
  'o': 'polel',
  'O': 'polal',
  'r': 'hithpolel',
  'm': 'poel',
  'M': 'poal',
  'k': 'palel',
  'K': 'pulal',
  'Q': 'qal passive',
  'l': 'pilpel',
  'L': 'polpal',
  'f': 'hithpalpel',
  'D': 'nithpael',
  'j': 'pealal',
  'i': 'pilel',
  'u': 'hothpaal',
  'c': 'tiphil',
  'v': 'hishtaphel',
  'w': 'nithpalel',
  'y': 'nithpoel',
  'z': 'hithpoel',
};
const Map<String, String> _aramaicStem = {
  'q': 'peal',
  'Q': 'peil',
  'u': 'hithpeel',
  'N': 'niphal',
  'p': 'pael',
  'P': 'ithpaal',
  'M': 'hithpaal',
  'a': 'aphel',
  'h': 'haphel',
  's': 'saphel',
  'e': 'shaphel',
  'H': 'hophal',
  'i': 'ithpeel',
  't': 'hishtaphel',
  'v': 'ishtaphel',
  'w': 'hithaphel',
  'o': 'polel',
  'z': 'ithpoel',
  'r': 'hithpolel',
  'f': 'hithpalpel',
  'b': 'hephal',
  'c': 'tiphel',
  'm': 'poel',
  'l': 'palpel',
  'L': 'ithpalpel',
  'O': 'ithpolel',
  'G': 'ittaphal',
};
const Map<String, String> _hebrewVerbForm = {
  'p': 'perfect',
  'q': 'sequential perfect',
  'i': 'imperfect',
  'w': 'sequential imperfect',
  'h': 'cohortative',
  'j': 'jussive',
  'v': 'imperative',
  'r': 'active participle',
  's': 'passive participle',
  'a': 'infinitive absolute',
  'c': 'infinitive construct',
};
const Map<String, String> _adjectiveType = {
  'a': 'adjective',
  'c': 'number',
  'g': 'gentilic adjective',
  'o': 'ordinal number',
};
const Map<String, String> _pronounType = {
  'd': 'demonstrative pronoun',
  'f': 'indefinite pronoun',
  'i': 'interrogative pronoun',
  'p': 'personal pronoun',
  'r': 'relative pronoun',
};
const Map<String, String> _suffixType = {
  'd': 'directional ending',
  'h': 'added ending (he)',
  'n': 'added ending (nun)',
  'p': 'pronoun suffix',
};
const Map<String, String> _particleType = {
  'a': 'particle of affirmation',
  'd': 'definite article',
  'e': 'particle of exhortation',
  'i': 'interrogative particle',
  'j': 'interjection',
  'm': 'demonstrative particle',
  'n': 'negative particle',
  'o': 'direct object marker',
  'r': 'relative particle',
};
const Map<String, String> _properNounType = {
  'm': 'name of a man',
  'f': 'name of a woman',
  'l': 'name of a place',
  't': 'title',
};

/// Describes a Hebrew or Aramaic grammar code from TAHOT in words, such as
/// `HVqp3ms` → "verb, qal perfect, 3rd person masculine singular". The
/// first letter is the language (`H` Hebrew, `A` Aramaic). Parts it does
/// not know are left out; an unknown code is returned as is.
String describeHebrewGrammar(String code) {
  if (code.length < 2 || !'HA'.contains(code[0])) return code;
  final aramaic = code[0] == 'A';
  final c = code.substring(1);
  String at(int i) => i < c.length ? c[i] : '';
  String? join(List<String?> parts) {
    final kept = parts.whereType<String>().where((p) => p.isNotEmpty);
    return kept.isEmpty ? null : kept.join(' ');
  }

  String? personGenderNumber(int from) {
    final person = at(from);
    return join([
      if ('123'.contains(person) && person.isNotEmpty)
        '$person${_ordinal(person)} person',
      _hebrewGender[at(from + 1)],
      _hebrewNumber[at(from + 2)],
    ]);
  }

  String? genderNumberState(int from) => join([
    _hebrewGender[at(from)],
    _hebrewNumber[at(from + 1)],
    _hebrewState[at(from + 2)],
  ]);

  String? kind;
  final details = <String?>[];
  switch (at(0)) {
    case 'A':
      kind = _adjectiveType[at(1)] ?? 'adjective';
      details.add(genderNumberState(2));
    case 'C':
      kind = 'conjunction';
    case 'c':
      kind = 'conjunction (joined to the verb)';
    case 'D':
      kind = 'adverb';
    case 'N':
      if (at(1) == 'p') {
        kind = 'proper noun';
        details.add(_properNounType[at(2)]);
      } else {
        kind = at(1) == 'g' ? 'gentilic noun' : 'noun';
        details.add(genderNumberState(2));
      }
    case 'P':
      kind = _pronounType[at(1)] ?? 'pronoun';
      details.add(personGenderNumber(2));
    case 'R':
      kind = at(1) == 'd' ? 'preposition with the article' : 'preposition';
    case 'S':
      kind = _suffixType[at(1)] ?? 'suffix';
      if (at(1) == 'p') details.add(personGenderNumber(2));
    case 'T':
      kind = _particleType[at(1)] ?? 'particle';
    case 'V':
      kind = 'verb';
      final form = at(2);
      details.add(
        join([
          (aramaic ? _aramaicStem : _hebrewStem)[at(1)],
          _hebrewVerbForm[form],
        ]),
      );
      if (form == 'r' || form == 's') {
        details.add(genderNumberState(3));
      } else if (form != 'a' && form != 'c') {
        details.add(personGenderNumber(3));
      }
  }
  if (kind == null) return code;
  final described = details.whereType<String>().join(', ');
  final text = described.isEmpty ? kind : '$kind, $described';
  return aramaic ? '$text (Aramaic)' : text;
}
