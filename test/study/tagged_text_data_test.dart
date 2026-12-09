// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Checks the real tagged KJV file. It is built by
// tool/build_tagged_text.dart and not committed, so these tests are skipped
// when it has not been built (the Strong's tagged text data workflow builds
// it first).

import 'dart:convert';
import 'dart:io';

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/study/tagged_text_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final file = File('assets/tagged/kjv-strongs.fdt.gz');
  final skip = file.existsSync() ? false : 'tagged text file not built';

  test("real tagged KJV reads and has the expected Strong's numbers", () {
    final tagged = TaggedText.parse(
      utf8.decode(gzip.decode(file.readAsBytesSync())),
    );
    expect(tagged.abbreviation, 'KJV');
    expect(tagged.verseCount, greaterThan(30000));
    expect(tagged.meta['source'], startsWith('https://ebible.org/'));

    List<String> numbersFor(String book, int c, int v, String word) => [
      for (final w in tagged.forVerse(VerseRef(bookByCode(book)!, c, v)))
        if (w.text.toLowerCase().contains(word)) ...w.strongs,
    ];

    expect(numbersFor('GEN', 1, 1, 'beginning'), contains('H7225'));
    expect(numbersFor('GEN', 1, 1, 'created'), contains('H1254'));
    expect(numbersFor('JHN', 3, 16, 'loved'), contains('G0025'));
    expect(numbersFor('JHN', 3, 16, 'world'), contains('G2889'));
    for (final ref in [
      VerseRef(bookByCode('PSA')!, 23, 1),
      VerseRef(bookByCode('MAL')!, 4, 6),
      VerseRef(bookByCode('MAT')!, 1, 1),
      VerseRef(bookByCode('REV')!, 22, 21),
    ]) {
      expect(tagged.forVerse(ref), isNotEmpty, reason: ref.code);
    }
  }, skip: skip);
}
