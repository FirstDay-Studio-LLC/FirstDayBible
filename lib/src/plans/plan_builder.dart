// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import '../bible/books.dart';
import '../bible/reference.dart';

/// Every chapter of [books], in the order given.
List<Passage> chaptersOf(Iterable<BibleBook> books) => [
  for (final book in books)
    for (var c = 1; c <= book.chapterCount; c++) Passage.chapter(book, c),
];

/// Splits [chapters] into [dayCount] days of whole chapters, keeping their
/// order, so that each day's total [weight] (for example its number of
/// words) is as even as whole chapters allow.
///
/// Day `d` ends at the chapter where the running total comes closest to
/// `d / dayCount` of the whole. Every day gets at least one chapter.
List<List<Passage>> splitIntoDays(
  List<Passage> chapters,
  int dayCount,
  int Function(Passage chapter) weight,
) {
  if (dayCount < 1 || dayCount > chapters.length) {
    throw ArgumentError.value(dayCount, 'dayCount');
  }
  final cumulative = <int>[];
  var total = 0;
  for (final c in chapters) {
    final w = weight(c);
    if (w < 0) throw ArgumentError.value(w, 'weight');
    total += w;
    cumulative.add(total);
  }
  final days = <List<Passage>>[];
  var start = 0;
  for (var d = 1; d <= dayCount; d++) {
    int end; // exclusive
    if (d == dayCount) {
      end = chapters.length;
    } else {
      final target = total * d / dayCount;
      final minEnd = start + 1;
      final maxEnd = chapters.length - (dayCount - d);
      end = minEnd;
      var best = (cumulative[end - 1] - target).abs();
      for (var e = minEnd + 1; e <= maxEnd; e++) {
        final diff = (cumulative[e - 1] - target).abs();
        if (diff >= best) break;
        best = diff;
        end = e;
      }
    }
    days.add(chapters.sublist(start, end));
    start = end;
  }
  return days;
}
