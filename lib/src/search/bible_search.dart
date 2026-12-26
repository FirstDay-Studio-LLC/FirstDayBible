// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:typed_data';

import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../bible/reference.dart';
import '../reader/compare_layout.dart' show plainVerseText;

/// Longest search text accepted, in characters.
const int maxQueryLength = 200;

/// Most search terms (words and phrases) in one query.
const int maxQueryTerms = 20;

/// Most results returned by [searchBible]. The total is still counted.
const int maxSearchResults = 500;

/// Which part of the Bible to search.
enum SearchScope {
  wholeBible('Whole Bible'),
  oldTestament('Old Testament'),
  newTestament('New Testament'),
  book('This book');

  const SearchScope(this.label);

  final String label;
}

/// One word in a search: matches a whole word, or any word starting with
/// [text] when [isPrefix] is true.
class SearchWord {
  const SearchWord(this.text, {this.isPrefix = false});

  /// Folded text (see [foldWord]).
  final String text;
  final bool isPrefix;

  bool matches(String folded) =>
      isPrefix ? folded.startsWith(text) : folded == text;

  @override
  bool operator ==(Object other) =>
      other is SearchWord && other.text == text && other.isPrefix == isPrefix;

  @override
  int get hashCode => Object.hash(text, isPrefix);

  @override
  String toString() => isPrefix ? '$text*' : text;
}

/// A parsed search. Every term must appear in a verse for it to match.
/// A term is one word, or a phrase: words that must appear together, in
/// order.
///
/// Syntax: words separated by spaces; `"quoted words"` for a phrase;
/// a `*` at the end of a word matches any word that starts with it
/// (`bless*` finds bless, blessed and blessing). Case, accents and
/// punctuation are ignored. Apostrophes and hyphens split words, so
/// `God's` is the two words `god s`.
class SearchQuery {
  const SearchQuery(this.terms);

  final List<List<SearchWord>> terms;

  bool get isEmpty => terms.isEmpty;

  /// Parses [input]. Text past [maxQueryLength] and terms past
  /// [maxQueryTerms] are ignored. Never throws.
  static SearchQuery parse(String input) {
    final text = input.length > maxQueryLength
        ? input.substring(0, maxQueryLength)
        : input;
    final terms = <List<SearchWord>>[];
    final parts = text.split('"');
    for (var i = 0; i < parts.length; i++) {
      final words = _words(parts[i]);
      if (words.isEmpty) continue;
      // Odd parts are inside quotes; an unclosed quote still makes a phrase.
      if (i.isOdd) {
        terms.add(words);
      } else {
        terms.addAll([
          for (final w in words) [w],
        ]);
      }
    }
    // Drop repeated terms so `love love` is the same as `love`.
    final unique = <String, List<SearchWord>>{};
    for (final t in terms) {
      unique.putIfAbsent(t.join(' '), () => t);
    }
    return SearchQuery(unique.values.take(maxQueryTerms).toList());
  }

  static List<SearchWord> _words(String text) => [
    for (final m in _queryWord.allMatches(text))
      if (foldWord(m[1]!).isNotEmpty)
        SearchWord(foldWord(m[1]!), isPrefix: m[2] != null),
  ];

  static final RegExp _queryWord = RegExp(
    r'([\p{L}\p{N}]+)(\*)?',
    unicode: true,
  );
}

/// A verse that matched a search.
class SearchHit {
  const SearchHit(this.ref, this.verseNumber, this.text, this.matches);

  /// The verse. For joined verses (`1-2`) this is the first one.
  final VerseRef ref;

  /// The verse number as printed, such as `16` or `1-2`.
  final String verseNumber;

  /// The verse text without paragraph or line marks.
  final String text;

  /// Start and end offsets in [text] of each match, in order, not
  /// overlapping.
  final List<(int, int)> matches;

  /// Label such as `John 3:16`.
  String get label => '${ref.book.name} ${ref.chapter}:$verseNumber';
}

/// What a search found.
class SearchResults {
  const SearchResults(this.hits, this.total);

  /// The first [maxSearchResults] matching verses, in Bible order.
  final List<SearchHit> hits;

  /// How many verses matched in all.
  final int total;

  bool get isTruncated => total > hits.length;
}

/// Lower-cases [word] and removes accents from common Latin letters, so
/// `Élie` and `elie` match.
String foldWord(String word) {
  final lower = word.toLowerCase();
  if (!_accented.hasMatch(lower)) return lower;
  final out = StringBuffer();
  for (final rune in lower.runes) {
    final c = String.fromCharCode(rune);
    out.write(_accents[c] ?? c);
  }
  return out.toString();
}

const Map<String, String> _accents = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'ā': 'a',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ō': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ç': 'c',
  'ñ': 'n',
  'ý': 'y',
  'ÿ': 'y',
  'æ': 'ae',
  'œ': 'oe',
};

final RegExp _accented = RegExp('[${_accents.keys.join()}]');

final RegExp _textWord = RegExp(r'[\p{L}\p{N}]+', unicode: true);

/// Searches [bible] for [query] within [scope]. [book] is the book
/// searched when [scope] is [SearchScope.book].
SearchResults searchBible(
  BibleText bible,
  SearchQuery query, {
  SearchScope scope = SearchScope.wholeBible,
  BibleBook? book,
  int limit = maxSearchResults,
}) {
  final found = _Found();
  for (final _ in _scan(bible, query, scope, book, limit, found)) {}
  return SearchResults(found.hits, found.total);
}

/// Like [searchBible], but lets the screen draw between chapters, so a whole
/// Bible can be searched without a freeze. Null if [cancelled] says a newer
/// search has taken its place.
Future<SearchResults?> searchBibleInSteps(
  BibleText bible,
  SearchQuery query, {
  SearchScope scope = SearchScope.wholeBible,
  BibleBook? book,
  int limit = maxSearchResults,
  bool Function()? cancelled,
}) async {
  final found = _Found();
  final step = Stopwatch()..start();
  for (final _ in _scan(bible, query, scope, book, limit, found)) {
    if (step.elapsedMilliseconds < _stepMilliseconds) continue;
    await Future<void>.delayed(Duration.zero);
    if (cancelled?.call() ?? false) return null;
    step.reset();
  }
  return SearchResults(found.hits, found.total);
}

/// Half of one frame at 60 a second.
const int _stepMilliseconds = 8;

class _Found {
  final List<SearchHit> hits = [];
  int total = 0;
}

/// Searches one chapter each time it is asked for the next element.
Iterable<void> _scan(
  BibleText bible,
  SearchQuery query,
  SearchScope scope,
  BibleBook? book,
  int limit,
  _Found found,
) sync* {
  if (query.isEmpty) return;
  final books = switch (scope) {
    SearchScope.wholeBible => bible.books,
    SearchScope.oldTestament => bible.books.where(
      (b) => b.testament == Testament.old,
    ),
    SearchScope.newTestament => bible.books.where(
      (b) => b.testament == Testament.newTestament,
    ),
    SearchScope.book => [?book],
  };
  final needles = [for (final term in query.terms) ?_needle(term)];
  // A term with a * before its last word can't be looked up as one piece.
  final exact = needles.length == query.terms.length;
  final index = _indexes[bible] ??= {};
  for (final b in books) {
    for (var c = 1; c <= b.chapterCount; c++) {
      final words = index[(b, c)] ??= [
        for (final verse in bible.verses(b, c)) wordsOf(verse.text),
      ];
      var i = 0;
      for (final verse in bible.verses(b, c)) {
        final line = words[i++];
        if (!needles.every(line.contains)) continue;
        if (exact && found.hits.length >= limit) {
          found.total++;
          continue;
        }
        final text = plainVerseText(verse.text);
        final matches = matchVerse(text, query);
        if (matches == null) continue;
        found.total++;
        if (found.hits.length < limit) {
          found.hits.add(
            SearchHit(VerseRef(b, c, verse.first), verse.number, text, matches),
          );
        }
      }
      yield null;
    }
  }
}

/// The [wordsOf] each verse, by chapter, kept as long as the Bible is.
final Expando<Map<(BibleBook, int), List<String>>> _indexes = Expando();

/// What to look for in [wordsOf] a verse to find [term], or null if a word
/// before the last may be cut short with a `*`.
String? _needle(List<SearchWord> term) {
  if (term.take(term.length - 1).any((w) => w.isPrefix)) return null;
  final words = ' ${term.map((w) => w.text).join(' ')}';
  return term.last.isPrefix ? words : '$words ';
}

/// The folded words of [text] (see [foldWord]) with one space around each,
/// such as ` for god so loved `.
String wordsOf(String text) {
  final out = Uint8List(text.length * 2 + 2)..[0] = 0x20;
  var n = 1;
  for (var i = 0; i < text.length; i++) {
    var c = text.codeUnitAt(i);
    if (c >= 0x41 && c <= 0x5A) c += 0x20;
    if (c >= 0x61 && c <= 0x7A || c >= 0x30 && c <= 0x39) {
      out[n++] = c;
    } else if (c < 0x80 || c >= 0x2010 && c <= 0x2029) {
      // Punctuation, spaces, dashes and curly quotes.
      if (out[n - 1] != 0x20) out[n++] = 0x20;
    } else {
      final words = [
        for (final m in _textWord.allMatches(text)) foldWord(m[0]!),
      ];
      return ' ${words.join(' ')} ';
    }
  }
  if (out[n - 1] != 0x20) out[n++] = 0x20;
  return String.fromCharCodes(out, 0, n);
}

/// The match ranges of [query] in [text], or null if some term is missing.
List<(int, int)>? matchVerse(String text, SearchQuery query) {
  final words = [
    for (final m in _textWord.allMatches(text))
      (m.start, m.end, foldWord(m[0]!)),
  ];
  final ranges = <(int, int)>[];
  for (final term in query.terms) {
    var found = false;
    for (var i = 0; i + term.length <= words.length; i++) {
      var ok = true;
      for (var k = 0; k < term.length; k++) {
        if (!term[k].matches(words[i + k].$3)) {
          ok = false;
          break;
        }
      }
      if (ok) {
        found = true;
        ranges.add((words[i].$1, words[i + term.length - 1].$2));
      }
    }
    if (!found) return null;
  }
  return _merge(ranges);
}

List<(int, int)> _merge(List<(int, int)> ranges) {
  ranges.sort((a, b) => a.$1.compareTo(b.$1));
  final out = <(int, int)>[];
  for (final r in ranges) {
    if (out.isNotEmpty && r.$1 <= out.last.$2) {
      final last = out.removeLast();
      out.add((last.$1, r.$2 > last.$2 ? r.$2 : last.$2));
    } else {
      out.add(r);
    }
  }
  return out;
}
