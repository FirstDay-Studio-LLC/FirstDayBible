// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Search by Strong's number: find every verse where a Greek or Hebrew word
// is used, from the bundled interlinears. No Flutter imports, so it can be
// tested and used anywhere.

import '../bible/books.dart';
import 'interlinear_format.dart';

/// Most verses returned by [searchStrong]. The totals are still counted.
const int maxStrongResults = 500;

final RegExp _strongNumber = RegExp(r'^([GHgh])0*(\d{1,5})([A-Za-z]?)$');

/// A Strong's number to search for, such as `G26`, `H430` or `H0430G`.
///
/// A number without a letter at the end matches every word with that
/// number, whatever its letter (`H430` finds `H0430G` and `H0430J`). A
/// number with a letter matches only that letter, ignoring case
/// (STEPBible's extended numbers, such as `H1121A`, son, and `H1121B`,
/// Ben-oni).
class StrongQuery {
  const StrongQuery(this.prefix, this.number, [this.letter = '']);

  /// `G` (Greek) or `H` (Hebrew and Aramaic).
  final String prefix;

  /// The number, without leading zeros.
  final int number;

  /// The letter at the end in upper case, or empty for any.
  final String letter;

  /// Parses a Strong's number typed in any common form (`G26`, `g0026`,
  /// `H430`, `H0430G`, `G20447`). Returns null if [input] is not one.
  static StrongQuery? parse(String input) {
    final match = _strongNumber.firstMatch(input.trim());
    if (match == null) return null;
    final number = int.parse(match.group(2)!);
    if (number == 0) return null;
    return StrongQuery(
      match.group(1)!.toUpperCase(),
      number,
      match.group(3)!.toUpperCase(),
    );
  }

  /// The testament whose interlinear has these words.
  Testament get testament =>
      prefix == 'H' ? Testament.old : Testament.newTestament;

  /// True if [strong], a number as written in the interlinear (such as
  /// `G0026` or `H0430G`), is this number.
  ///
  /// Written without a regular expression because a search checks every
  /// word of a testament.
  bool matches(String strong) {
    if (strong.isEmpty || strong[0].toUpperCase() != prefix) return false;
    var n = 0;
    var i = 1;
    for (; i < strong.length; i++) {
      final c = strong.codeUnitAt(i);
      if (c < 0x30 || c > 0x39) break;
      n = n * 10 + c - 0x30;
    }
    if (i == 1 || n != number) return false;
    final rest = strong.substring(i);
    if (rest.isEmpty) return letter.isEmpty;
    if (rest.length > 1 || !_isLetter(rest.codeUnitAt(0))) return false;
    return letter.isEmpty || rest.toUpperCase() == letter;
  }

  /// The number as shown, such as `G26` or `H430G`.
  String get label => '$prefix$number$letter';

  @override
  bool operator ==(Object other) =>
      other is StrongQuery &&
      other.prefix == prefix &&
      other.number == number &&
      other.letter == letter;

  @override
  int get hashCode => Object.hash(prefix, number, letter);

  @override
  String toString() => label;
}

/// One verse that uses the word searched for.
class StrongHit {
  const StrongHit(this.book, this.chapter, this.verse, this.words);

  final BibleBook book;
  final int chapter;

  /// The verse number in the interlinear. 0 is a psalm's title.
  final int verse;

  /// The words in this verse that have the number, in order.
  final List<InterlinearWord> words;

  /// The verse to open: a psalm's title opens at verse 1.
  int get openVerse => verse == 0 ? 1 : verse;

  /// Label such as `John 3:16` or `Psalm 3 (title)`.
  String get label => verse == 0
      ? '${book.name} $chapter (title)'
      : '${book.name} $chapter:$verse';
}

/// What a Strong's search found.
class StrongResults {
  const StrongResults(this.hits, this.verseTotal, this.wordTotal);

  static const StrongResults empty = StrongResults([], 0, 0);

  /// The first [maxStrongResults] verses, in Bible order.
  final List<StrongHit> hits;

  /// How many verses use the word.
  final int verseTotal;

  /// How many times the word is used in all.
  final int wordTotal;

  bool get isTruncated => verseTotal > hits.length;
}

/// Finds the verses of [interlinear] in [books] that use [query]. Words
/// found only in the Greek text behind the KJV are counted only when
/// [traditional] is true.
StrongResults searchStrong(
  Interlinear interlinear,
  StrongQuery query, {
  required Iterable<BibleBook> books,
  bool traditional = false,
  int limit = maxStrongResults,
}) {
  final hits = <StrongHit>[];
  var verses = 0;
  var words = 0;
  for (final book in books) {
    if (book.testament != query.testament) continue;
    for (var c = 1; c <= book.chapterCount; c++) {
      for (final verse in interlinear.chapter(book.code, c)) {
        final found = [
          for (final w in verse.wordsFor(traditional: traditional))
            if (w.strongs.any(query.matches)) w,
        ];
        if (found.isEmpty) continue;
        verses++;
        words += found.length;
        if (hits.length < limit) {
          hits.add(StrongHit(book, c, verse.verse, found));
        }
      }
    }
  }
  return StrongResults(hits, verses, words);
}

bool _isLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
