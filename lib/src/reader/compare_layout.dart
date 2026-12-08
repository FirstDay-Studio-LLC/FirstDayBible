// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import '../bible/bible_text.dart';

/// One row of the split view: verses of two translations side by side.
///
/// Usually each side holds one verse with the same number. When one
/// translation joins verses (`1-2`) or puts verses in a different order, a
/// row holds every verse needed for both sides to cover the same verses. A
/// verse that one translation leaves out has an empty side.
class CompareRow {
  const CompareRow(this.left, this.right);

  final List<Verse> left;
  final List<Verse> right;

  /// The verse number shown for the row, such as `16` or `1-2`.
  String get label {
    final all = [...left, ...right];
    if (all.isEmpty) return '';
    var first = _range(all.first).$1;
    var last = _range(all.first).$2;
    for (final v in all.skip(1)) {
      final (a, b) = _range(v);
      if (a < first) first = a;
      if (b > last) last = b;
    }
    return first == last ? '$first' : '$first-$last';
  }
}

/// Verse text as plain text for the split view: paragraph and poetry marks
/// become single spaces.
String plainVerseText(String text) => text
    .replaceAll(RegExp('[$paragraphBreak$lineBreak] *'), ' ')
    .replaceAll(RegExp(r' {2,}'), ' ')
    .trim();

final RegExp _verseRange = RegExp(r'^(\d+)(?:-(\d+))?');

/// The first and last verse a verse label covers: `16` is (16, 16), `1-2`
/// is (1, 2) and `3a` is (3, 3). A label that doesn't start with a number
/// is (0, 0).
(int, int) verseRange(String number) {
  final m = _verseRange.firstMatch(number);
  if (m == null) return (0, 0);
  final first = int.parse(m[1]!);
  final last = m[2] == null ? first : int.parse(m[2]!);
  return (first, last < first ? first : last);
}

/// The first and last verse a [Verse] covers.
(int, int) _range(Verse v) => verseRange(v.number);

/// Lines up the verses of one chapter in two translations. Headings are
/// left out: the split view shows verses only.
List<CompareRow> pairVerses(List<ChapterItem> left, List<ChapterItem> right) {
  final a = left.whereType<Verse>().toList();
  final b = right.whereType<Verse>().toList();
  final rows = <CompareRow>[];
  var i = 0;
  var j = 0;
  while (i < a.length || j < b.length) {
    if (i >= a.length) {
      rows.add(CompareRow(const [], [b[j++]]));
      continue;
    }
    if (j >= b.length) {
      rows.add(CompareRow([a[i++]], const []));
      continue;
    }
    final (aStart, aEnd) = _range(a[i]);
    final (bStart, bEnd) = _range(b[j]);
    if (aEnd < bStart) {
      rows.add(CompareRow([a[i++]], const []));
      continue;
    }
    if (bEnd < aStart) {
      rows.add(CompareRow(const [], [b[j++]]));
      continue;
    }
    // The two verses overlap: take more verses from whichever side ends
    // first until both sides end at the same verse.
    final leftRow = [a[i++]];
    final rightRow = [b[j++]];
    var leftEnd = aEnd;
    var rightEnd = bEnd;
    while (leftEnd != rightEnd) {
      if (leftEnd < rightEnd) {
        if (i >= a.length || _range(a[i]).$1 > rightEnd) break;
        final end = _range(a[i]).$2;
        leftRow.add(a[i++]);
        if (end > leftEnd) leftEnd = end;
      } else {
        if (j >= b.length || _range(b[j]).$1 > leftEnd) break;
        final end = _range(b[j]).$2;
        rightRow.add(b[j++]);
        if (end > rightEnd) rightEnd = end;
      }
    }
    rows.add(CompareRow(leftRow, rightRow));
  }
  return rows;
}
