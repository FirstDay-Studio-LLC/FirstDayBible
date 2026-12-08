// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';

import 'package:firstday_bible/src/study/dictionary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("Easton's dictionary is complete, linked and credited", () {
    final easton = decodeBundledDictionary(
      File(dictionaryAsset('easton')).readAsBytesSync(),
    );
    expect(easton.id, 'easton');
    expect(easton.entries, hasLength(3964));
    expect(easton.meta['licence'], startsWith('Public domain'));
    expect(easton.credit, contains('Easton'));
    expect(
      easton.meta['source'],
      startsWith(
        'https://raw.githubusercontent.com/neuu-org/bible-dictionary-dataset/',
      ),
    );

    final aaron = easton.lookup('Aaron').single;
    expect(aaron.body, isNot(contains('<')));
    final first = aaron.paragraphs.first;
    final exodus = first.whereType<DictionaryVerseLink>().first;
    expect(exodus.text, 'Ex. 6:20');
    expect(exodus.passage?.code, 'EXO.6.20');
    expect(aaron.plainText, startsWith('The eldest son of Amram and Jochebed'));

    // Every link to another entry points at an entry that exists.
    var termLinks = 0;
    var verseLinks = 0;
    for (final entry in easton.entries) {
      for (final p in entry.paragraphs) {
        for (final s in p) {
          if (s is DictionaryTermLink) {
            termLinks++;
            expect(easton.lookup(s.key), isNotEmpty, reason: s.key);
          } else if (s is DictionaryVerseLink) {
            verseLinks++;
          }
        }
      }
    }
    expect(termLinks, greaterThan(500));
    expect(verseLinks, 23630);
    expect(easton.search('bethel').first.term, 'Bethel');
  });
}
