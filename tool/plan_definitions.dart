// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// The reading plans that are made by splitting books into days. Used by
// tool/build_plans.dart and by the test that checks the bundled files.

import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/plans/plan_builder.dart';
import 'package:firstday_bible/src/plans/reading_plan.dart';

class SplitPlan {
  const SplitPlan({
    required this.id,
    required this.name,
    required this.description,
    required this.books,
    required this.days,
  });

  final String id;
  final String name;
  final String description;
  final List<String> books;
  final int days;

  /// Builds the plan, balancing days by the number of words in [weights].
  ReadingPlan build(BibleText weights) {
    final chapters = chaptersOf([for (final b in books) bookByCode(b)!]);
    return ReadingPlan(
      id: id,
      name: name,
      description: description,
      days: splitIntoDays(chapters, days, (p) => wordCount(weights, p)),
    );
  }
}

/// Number of words in a whole chapter.
int wordCount(BibleText text, Passage chapter) {
  var words = 0;
  for (final v in text.verses(chapter.book, chapter.chapter)) {
    words += v.text.split(' ').where((w) => w.isNotEmpty).length;
  }
  return words;
}

List<String> _codes(Testament? t) => [
  for (final b in bibleBooks)
    if (t == null || b.testament == t) b.code,
];

final List<SplitPlan> splitPlans = [
  SplitPlan(
    id: 'canonical-365',
    name: 'The Bible in a year',
    description:
        'The whole Bible from Genesis to Revelation in 365 days, in the '
        'order of the books. Days are balanced by length, so each takes '
        'about the same time to read.',
    books: _codes(null),
    days: 365,
  ),
  SplitPlan(
    id: 'new-testament-90',
    name: 'New Testament in 90 days',
    description:
        'Matthew to Revelation in 90 days, in the order of the books, with '
        'days balanced by length.',
    books: _codes(Testament.newTestament),
    days: 90,
  ),
  SplitPlan(
    id: 'old-testament-180',
    name: 'Old Testament in 180 days',
    description:
        'Genesis to Malachi in 180 days, in the order of the books, with '
        'days balanced by length.',
    books: _codes(Testament.old),
    days: 180,
  ),
  const SplitPlan(
    id: 'gospels-30',
    name: 'The Gospels in 30 days',
    description:
        'Matthew, Mark, Luke and John in 30 days, with days balanced by '
        'length.',
    books: ['MAT', 'MRK', 'LUK', 'JHN'],
    days: 30,
  ),
];
