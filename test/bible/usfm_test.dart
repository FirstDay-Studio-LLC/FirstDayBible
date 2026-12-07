// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/usfm.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up sample text, written for these tests.
const String sample = r'''
\id JHN Sample
\h John
\toc1 The Gospel of John
\mt1 John
\is Introduction
\ip Some introduction that is not Bible text.
\c 1
\s1 The First Heading
\r (Sample 1:1)
\p
\v 1 First \w word|strong="G1234"\w* of the \add sample\add*.\f + \fr 1:1 \ft A footnote.\f*
\v 2 Second verse\x - \xo 1:2 \xt Gen 1:1\x* continues
on a new line.
\q1
\v 3 A poem line,
\q2 an indented line.
\p \v 4 \wj Words in red\f + \ft note\f*
?\wj*
\c 2
\d A title for the chapter
\v 1-2 Two verses joined.
\p
\v 3 Last.
''';

void main() {
  test('converts a USFM book', () {
    final book = convertUsfm(sample)!;
    expect(book.book.code, 'JHN');
    expect(book.chapters, hasLength(2));
    expect(book.verseCount, 6);

    final c1 = book.chapters[0];
    expect((c1[0] as Heading).text, 'The First Heading');
    final verses = c1.whereType<Verse>().toList();
    expect(verses[0].number, '1');
    expect(verses[0].text, '${paragraphBreak}First word of the sample.');
    expect(verses[1].text, 'Second verse continues on a new line.');
    expect(
      verses[2].text,
      '${lineBreak}A poem line,$lineBreak an indented line.',
    );
    expect(verses[3].text, '${paragraphBreak}Words in red?');

    final c2 = book.chapters[1];
    expect((c2[0] as Heading).isPsalmTitle, isTrue);
    expect((c2[1] as Verse).number, '1-2');
    expect((c2[1] as Verse).first, 1);
    expect((c2[2] as Verse).text, '${paragraphBreak}Last.');
  });

  test('skips books outside the 66', () {
    expect(convertUsfm('\\id FRT Front matter\n\\p Hello'), isNull);
    expect(convertUsfm('\\id TOB Tobit\n\\c 1\n\\v 1 Hi'), isNull);
  });

  test('rejects chapters out of order and bad verse numbers', () {
    expect(
      () => convertUsfm('\\id JHN\n\\c 2\n\\v 1 Hi'),
      throwsA(isA<UsfmException>()),
    );
    expect(
      () => convertUsfm('\\id JHN\n\\c 1\n\\v x Hi'),
      throwsA(isA<UsfmException>()),
    );
  });

  test('cleanInline keeps words and drops markers', () {
    expect(
      cleanInline(r'\w In|strong="H7225"\w* \+w the\+w* \nd Lord\nd*'),
      'In the Lord',
    );
  });

  test('written text round-trips through BibleText.parse', () {
    final out = writeBibleText(
      abbreviation: 'TST',
      name: 'Test\tBible',
      meta: {'licence': 'Made up for tests'},
      books: [convertUsfm(sample)!],
    );
    final bible = BibleText.parse(out);
    final john = bookByCode('JHN')!;
    expect(bible.abbreviation, 'TST');
    expect(bible.name, 'Test Bible');
    expect(bible.meta['licence'], 'Made up for tests');
    expect(bible.books, [john]);
    expect(bible.verses(john, 1), hasLength(4));
    expect(bible.verses(john, 1).first.text, contains('First word'));
    expect(bible.chapter(john, 3), isEmpty);
    expect(bible.chapter(bookByCode('GEN')!, 1), isEmpty);
  });

  test('BibleText.parse rejects malformed files', () {
    for (final bad in [
      'hello',
      '#FDB1\tX',
      '#FDB1\tX\tY\nB\tXXX',
      '#FDB1\tX\tY\nB\tJHN\nC\t2',
      '#FDB1\tX\tY\nB\tJHN\nV\t1\ttext',
      '#FDB1\tX\tY\nB\tJHN\nC\t1\nV\tabc\ttext',
      '#FDB1\tX\tY\nB\tJHN\nC\t1\nZ\tfoo',
      '#FDB1\tX\tY\nB\tJHN\nB\tJHN',
    ]) {
      expect(() => BibleText.parse(bad), throwsFormatException, reason: bad);
    }
  });
}
