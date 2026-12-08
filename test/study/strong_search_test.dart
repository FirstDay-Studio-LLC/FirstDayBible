// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/study/interlinear_format.dart';
import 'package:firstday_bible/src/study/strong_search.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_interlinear.dart';

void main() {
  group('StrongQuery.parse', () {
    test('reads the common forms', () {
      expect(StrongQuery.parse('G26'), const StrongQuery('G', 26));
      expect(StrongQuery.parse(' g0026 '), const StrongQuery('G', 26));
      expect(StrongQuery.parse('H430'), const StrongQuery('H', 430));
      expect(StrongQuery.parse('H0430G'), const StrongQuery('H', 430, 'G'));
      expect(StrongQuery.parse('h1121a'), const StrongQuery('H', 1121, 'A'));
      expect(StrongQuery.parse('G20447'), const StrongQuery('G', 20447));
    });

    test('refuses anything else', () {
      for (final bad in ['', 'G', 'G0', 'love', 'X26', 'G26ab', 'G123456']) {
        expect(StrongQuery.parse(bad), isNull, reason: bad);
      }
    });

    test('knows its testament and label', () {
      expect(StrongQuery.parse('H430')!.testament, Testament.old);
      expect(StrongQuery.parse('G26')!.testament, Testament.newTestament);
      expect(StrongQuery.parse('H0430g')!.label, 'H430G');
    });
  });

  group('StrongQuery.matches', () {
    test('a plain number matches every letter', () {
      final q = StrongQuery.parse('H430')!;
      expect(q.matches('H0430G'), isTrue);
      expect(q.matches('H0430J'), isTrue);
      expect(q.matches('H0430'), isTrue);
      expect(q.matches('H4300'), isFalse);
      expect(q.matches('H0043'), isFalse);
      expect(q.matches('G0430'), isFalse);
    });

    test('a number with a letter matches only that letter', () {
      final q = StrongQuery.parse('H1121A')!;
      expect(q.matches('H1121A'), isTrue);
      expect(q.matches('H1121a'), isTrue);
      expect(q.matches('H1121G'), isFalse);
      expect(q.matches('H1121'), isFalse);
    });

    test('ignores malformed numbers', () {
      final q = StrongQuery.parse('G26')!;
      for (final bad in ['', 'G', 'GX26', 'G26AB', 'G0026-']) {
        expect(q.matches(bad), isFalse, reason: bad);
      }
    });
  });

  group('searchStrong', () {
    final greek = Interlinear.parse(fakeInterlinearSource);
    final hebrew = Interlinear.parse(fakeHebrewInterlinearSource);

    test('finds the verses that use a word', () {
      final r = searchStrong(
        greek,
        StrongQuery.parse('G2316')!,
        books: bibleBooks,
      );
      expect(r.verseTotal, 1);
      expect(r.wordTotal, 1);
      expect(r.hits.single.label, 'John 3:16');
      expect(r.hits.single.words.single.english, 'God-test');
    });

    test('finds a number inside a joined word', () {
      final r = searchStrong(
        greek,
        StrongQuery.parse('G1473')!,
        books: bibleBooks,
      );
      expect(r.hits.single.words.single.original, 'κἀγώ');
    });

    test("counts the KJV's extra words only when asked", () {
      final q = StrongQuery.parse('G26')!;
      expect(searchStrong(greek, q, books: bibleBooks).verseTotal, 0);
      final r = searchStrong(greek, q, books: bibleBooks, traditional: true);
      expect(r.verseTotal, 1);
    });

    test('keeps to the books given and the right testament', () {
      final q = StrongQuery.parse('G2316')!;
      expect(searchStrong(greek, q, books: [bookByCode('MAT')!]).verseTotal, 0);
      expect(
        searchStrong(
          hebrew,
          StrongQuery.parse('H430')!,
          books: [bookByCode('JHN')!],
        ).verseTotal,
        0,
      );
    });

    test('a psalm title opens at verse 1', () {
      final r = searchStrong(
        hebrew,
        StrongQuery.parse('H4210')!,
        books: bibleBooks,
      );
      expect(r.hits.single.verse, 0);
      expect(r.hits.single.openVerse, 1);
      expect(r.hits.single.label, 'Psalms 3 (title)');
    });

    test('stops listing at the limit but keeps counting', () {
      final r = searchStrong(
        hebrew,
        StrongQuery.parse('H430')!,
        books: bibleBooks,
        limit: 0,
      );
      expect(r.hits, isEmpty);
      expect(r.verseTotal, 1);
      expect(r.isTruncated, isTrue);
    });
  });
}
