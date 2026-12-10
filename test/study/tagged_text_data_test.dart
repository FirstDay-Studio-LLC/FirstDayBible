// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Checks the real tagged text files. They are built by
// tool/build_tagged_text.dart and not committed, so these tests are skipped
// when they have not been built (the Strong's tagged text data workflow
// builds them first).

import 'dart:convert';
import 'dart:io';

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/study/tagged_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final bible in biblesWithStrongs) {
    final file = File(strongsAsset(bible));
    final skip = file.existsSync() ? false : 'tagged text file not built';

    test(
      "real tagged ${bible.abbreviation} has the expected Strong's numbers",
      () {
        final tagged = TaggedText.parse(
          utf8.decode(gzip.decode(file.readAsBytesSync())),
        );
        expect(tagged.abbreviation, bible.abbreviation);
        expect(tagged.verseCount, greaterThan(29000));
        expect(
          tagged.meta['source'],
          anyOf(
            startsWith('https://ebible.org/'),
            startsWith('https://github.com/BSB-publishing/'),
          ),
        );

        List<String> numbersIn(String book, int c, int v) => [
          for (final w in tagged.forVerse(VerseRef(bookByCode(book)!, c, v)))
            ...w.strongs,
        ];

        // The same Hebrew and Greek words are behind every translation.
        expect(numbersIn('GEN', 1, 1), containsAll(['H7225', 'H1254']));
        expect(numbersIn('JHN', 3, 16), containsAll(['G0025', 'G2889']));
        for (final ref in [
          VerseRef(bookByCode('PSA')!, 23, 1),
          VerseRef(bookByCode('MAL')!, 4, 6),
          VerseRef(bookByCode('MAT')!, 1, 1),
          VerseRef(bookByCode('REV')!, 22, 21),
        ]) {
          expect(tagged.forVerse(ref), isNotEmpty, reason: ref.code);
        }
      },
      skip: skip,
    );
  }

  test('every translation with Strong\'s is marked in bible_sources.json', () {
    final config = jsonDecode(
      File('tool/bible_sources.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final marked = {
      for (final b
          in (config['bibles']! as List<Object?>).cast<Map<String, Object?>>())
        if (b['strongs'] != null) b['abbreviation'],
    };
    expect(marked, {for (final b in biblesWithStrongs) b.abbreviation});
  });
}
