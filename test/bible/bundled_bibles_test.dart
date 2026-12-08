// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Expected verse counts of the pinned sources.
  const expectedVerses = {
    BundledBible.bsb: 31086,
    BundledBible.web: 31103,
    BundledBible.kjv: 31102,
    BundledBible.asv: 31102,
  };

  for (final bible in BundledBible.values) {
    test('${bible.abbreviation} is complete and readable', () {
      final text = decodeBundledBible(File(bible.assetPath).readAsBytesSync());
      expect(text.abbreviation, bible.abbreviation);
      expect(text.name, bible.name);
      expect(text.meta['licence'], isNotEmpty);
      expect(text.meta['source'], startsWith('https://ebible.org/'));
      expect(text.books, bibleBooks);
      var verses = 0;
      for (final book in bibleBooks) {
        for (var c = 1; c <= book.chapterCount; c++) {
          final chapter = text.verses(book, c).toList();
          expect(chapter, isNotEmpty, reason: '${book.code} $c');
          verses += chapter.length;
        }
      }
      expect(verses, expectedVerses[bible]);
      final john316 = text
          .verses(bookByCode('JHN')!, 3)
          .firstWhere((v) => v.number == '16');
      expect(john316.text, contains('God'));
      expect(john316.text, contains('world'));
      expect(text.verses(bookByCode('PSA')!, 119), hasLength(176));
    });
  }

  test('loads from the asset bundle', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final text = await loadBundledBible(defaultBible);
    expect(text.abbreviation, 'KJV');
    expect(
      text.verses(bookByCode('GEN')!, 1).first.text,
      contains('beginning'),
    );
  });
}
