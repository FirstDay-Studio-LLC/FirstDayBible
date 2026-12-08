// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/reader/compare_layout.dart';
import 'package:flutter_test/flutter_test.dart';

/// Writes rows as `label: 1,2 | 1` using verse numbers.
List<String> describe(List<CompareRow> rows) => [
  for (final r in rows)
    '${r.label}: ${r.left.map((v) => v.number).join(',')} | '
        '${r.right.map((v) => v.number).join(',')}',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('verses with the same numbers pair up and headings are left out', () {
    final rows = pairVerses(
      const [Heading('Title'), Verse('1', 'a'), Verse('2', 'b')],
      const [Verse('1', 'x'), Heading('Other'), Verse('2', 'y')],
    );
    expect(describe(rows), ['1: 1 | 1', '2: 2 | 2']);
    expect(rows.first.left.single.text, 'a');
    expect(rows.first.right.single.text, 'x');
  });

  test('a joined verse is matched with the verses it covers', () {
    final rows = pairVerses(
      const [Verse('1-2', 'ab'), Verse('3', 'c')],
      const [Verse('1', 'x'), Verse('2', 'y'), Verse('3', 'z')],
    );
    expect(describe(rows), ['1-2: 1-2 | 1,2', '3: 3 | 3']);

    final flipped = pairVerses(
      const [Verse('1', 'x'), Verse('2', 'y'), Verse('3', 'z')],
      const [Verse('1-2', 'ab'), Verse('3', 'c')],
    );
    expect(describe(flipped), ['1-2: 1,2 | 1-2', '3: 3 | 3']);
  });

  test('overlapping joins on both sides end on the same verse', () {
    final rows = pairVerses(
      const [Verse('1-2', 'a'), Verse('3-4', 'b'), Verse('5', 'c')],
      const [Verse('1', 'x'), Verse('2-3', 'y'), Verse('4', 'z')],
    );
    expect(describe(rows), ['1-4: 1-2,3-4 | 1,2-3,4', '5: 5 | ']);
  });

  test('a verse missing from one translation has an empty side', () {
    final rows = pairVerses(
      const [Verse('20', 'a'), Verse('21', 'b'), Verse('22', 'c')],
      const [Verse('20', 'x'), Verse('22', 'z')],
    );
    expect(describe(rows), ['20: 20 | 20', '21: 21 | ', '22: 22 | 22']);

    final other = pairVerses(
      const [Verse('1', 'a')],
      const [Verse('1', 'x'), Verse('2', 'y')],
    );
    expect(describe(other), ['1: 1 | 1', '2:  | 2']);
  });

  test('empty chapters give no rows', () {
    expect(pairVerses(const [], const []), isEmpty);
    expect(describe(pairVerses(const [Verse('1', 'a')], const [])), [
      '1: 1 | ',
    ]);
  });

  test('plain text turns paragraph and poetry marks into spaces', () {
    expect(
      plainVerseText('One.${paragraphBreak}Two,$lineBreak  three.'),
      'One. Two, three.',
    );
  });

  test(
    'every verse of the bundled Bibles appears once in split view',
    () async {
      final texts = [
        for (final b in BundledBible.values) await loadBundledBible(b),
      ];
      var oneSided = 0;
      for (final book in bibleBooks) {
        for (var c = 1; c <= book.chapterCount; c++) {
          for (final other in texts.skip(1)) {
            final left = texts.first.chapter(book, c);
            final right = other.chapter(book, c);
            final rows = pairVerses(left, right);
            expect(
              rows.expand((r) => r.left).toList(),
              left.whereType<Verse>().toList(),
            );
            expect(
              rows.expand((r) => r.right).toList(),
              right.whereType<Verse>().toList(),
            );
            oneSided += rows
                .where((r) => r.left.isEmpty || r.right.isEmpty)
                .length;
          }
        }
      }
      // Only a few verses are missing from one translation or the other.
      expect(oneSided, lessThan(200));
    },
  );
}
