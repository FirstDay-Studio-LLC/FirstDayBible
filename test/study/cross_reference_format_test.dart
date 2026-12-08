// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/study/cross_reference_format.dart';
import 'package:flutter_test/flutter_test.dart';

VerseRef v(String book, int c, int verse) =>
    VerseRef(bookByCode(book)!, c, verse);

void main() {
  test('OSIS book names map to USFM codes for all 66 books', () {
    final codes = {
      for (final osis in [
        'Gen',
        'Exod',
        'Lev',
        'Num',
        'Deut',
        'Josh',
        'Judg',
        'Ruth',
        '1Sam',
        '2Sam',
        '1Kgs',
        '2Kgs',
        '1Chr',
        '2Chr',
        'Ezra',
        'Neh',
        'Esth',
        'Job',
        'Ps',
        'Prov',
        'Eccl',
        'Song',
        'Isa',
        'Jer',
        'Lam',
        'Ezek',
        'Dan',
        'Hos',
        'Joel',
        'Amos',
        'Obad',
        'Jonah',
        'Mic',
        'Nah',
        'Hab',
        'Zeph',
        'Hag',
        'Zech',
        'Mal',
        'Matt',
        'Mark',
        'Luke',
        'John',
        'Acts',
        'Rom',
        '1Cor',
        '2Cor',
        'Gal',
        'Eph',
        'Phil',
        'Col',
        '1Thess',
        '2Thess',
        '1Tim',
        '2Tim',
        'Titus',
        'Phlm',
        'Heb',
        'Jas',
        '1Pet',
        '2Pet',
        '1John',
        '2John',
        '3John',
        'Jude',
        'Rev',
      ])
        osisToUsfm(osis),
    };
    expect(codes, {for (final b in bibleBooks) b.code});
    expect(osisToUsfm('Tob'), isNull);
  });

  test('parses OSIS verses and ranges', () {
    expect(parseOsisVerse('Gen.1.1'), v('GEN', 1, 1));
    expect(parseOsisVerse('1Sam.3.10'), v('1SA', 3, 10));
    expect(parseOsisVerse('Gen.1'), isNull);
    expect(parseOsisVerse('Gen.51.1'), isNull);
    expect(parseOsisVerse('Tob.1.1'), isNull);
    expect(parseOsisPassage('Prov.8.22-Prov.8.30')?.code, 'PRO.8.22-30');
    expect(parseOsisPassage('Ps.74.9-Ps.75.1')?.code, 'PSA.74.9-PSA.75.1');
    expect(parseOsisPassage('Heb.11.3')?.code, 'HEB.11.3');
    expect(parseOsisPassage('John.1.3-John.1.1'), isNull);
    expect(parseOsisPassage('a-b-c'), isNull);
  });

  test('reads a file and returns passages in order', () {
    final text = [
      crossReferenceMagic,
      '#licence\tCC BY 4.0',
      '#credit\tOpenBible.info',
      crossReferenceLine(v('GEN', 1, 1), [
        Passage.verses(v('JHN', 1, 1), v('JHN', 1, 3)),
        Passage.verses(v('HEB', 11, 3)),
      ]),
      'GEN.1.2\tnot-a-passage\tPSA.104.30',
      '',
    ].join('\n');
    final refs = CrossReferences.parse(text);
    expect(refs.verseCount, 2);
    expect(refs.meta['licence'], 'CC BY 4.0');
    expect(refs.forVerse(v('GEN', 1, 1)).map((p) => p.code), [
      'JHN.1.1-3',
      'HEB.11.3',
    ]);
    expect(refs.forVerse(v('GEN', 1, 2)).map((p) => p.code), ['PSA.104.30']);
    expect(refs.forVerse(v('REV', 1, 1)), isEmpty);
  });

  test('rejects files without the header', () {
    expect(
      () => CrossReferences.parse('GEN.1.1\tJHN.1.1'),
      throwsFormatException,
    );
  });
}
