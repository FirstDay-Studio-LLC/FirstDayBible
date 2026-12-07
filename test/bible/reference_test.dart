// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('canon has 66 books and 1189 chapters', () {
    expect(bibleBooks, hasLength(66));
    expect(bibleBooks.fold<int>(0, (n, b) => n + b.chapterCount), 1189);
    expect(
      bibleBooks.where((b) => b.testament == Testament.old),
      hasLength(39),
    );
    expect(bookIndex, hasLength(66));
    expect(bookByCode('jhn')!.name, 'John');
    expect(bookByCode('XXX'), isNull);
  });

  test('parses chapters, verses and ranges', () {
    expect(Passage.tryParse('PSA.23')!.label, 'Psalms 23');
    expect(Passage.tryParse('PSA.23')!.isWholeChapter, isTrue);
    expect(Passage.tryParse('JHN.3.16')!.label, 'John 3:16');
    expect(Passage.tryParse('jhn.3.16-18')!.code, 'JHN.3.16-18');
    expect(Passage.tryParse('JHN.3.16-18')!.label, 'John 3:16-18');
    expect(Passage.tryParse('ROM.8.28-ROM.9.5')!.code, 'ROM.8.28-ROM.9.5');
    expect(Passage.tryParse('ROM.8.28-9.5')!.label, 'Romans 8:28-9:5');
    expect(
      Passage.tryParse('MAL.4.6-MAT.1.1')!.label,
      'Malachi 4:6-Matthew 1:1',
    );
  });

  test('rejects bad or unsafe input', () {
    for (final bad in [
      '',
      'JHN',
      'JHN.0',
      'JHN.22',
      'JHN.3.0',
      'JHN.3.177',
      'JHN.3.16-15',
      'ROM.9.5-ROM.8.28',
      'JHN.3-5',
      'XYZ.1.1',
      'JHN.3.16.1',
      'JHN.+3.16',
      'JHN.3.1e1',
      'JHN.3.16-18-19',
      'JHN.${'1' * 50}',
      '../etc/passwd',
    ]) {
      expect(Passage.tryParse(bad), isNull, reason: bad);
    }
  });

  test('verse references compare in canonical order', () {
    final gen = VerseRef(bookByCode('GEN')!, 50, 26);
    final exo = VerseRef(bookByCode('EXO')!, 1, 1);
    expect(gen.compareTo(exo), lessThan(0));
    expect(VerseRef(bookByCode('GEN')!, 1, 1), VerseRef(bibleBooks[0], 1, 1));
  });
}
