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

  test("Smith's dictionary is complete, linked and credited", () {
    final smith = decodeBundledDictionary(
      File(dictionaryAsset('smith')).readAsBytesSync(),
    );
    expect(smith.id, 'smith');
    expect(smith.entries, hasLength(4561));
    expect(smith.meta['licence'], startsWith('Public domain'));
    expect(smith.credit, contains('Smith'));
    expect(
      smith.meta['source'],
      startsWith(
        'https://raw.githubusercontent.com/neuu-org/bible-dictionary-dataset/',
      ),
    );

    // Smith's lists the people who share a name; each stays its own
    // paragraph, marked with a bullet.
    final abda = smith.lookup('Abda').single;
    expect(abda.body, isNot(contains('<')));
    expect(abda.paragraphs, hasLength(2));
    expect(abda.plainText, startsWith('• Father of Adoniram.'));
    final kings = abda.paragraphs.first.whereType<DictionaryVerseLink>().single;
    expect(kings.text, '1 Kings 4:6');
    expect(kings.passage?.code, '1KI.4.6');

    var termLinks = 0;
    var verseLinks = 0;
    for (final entry in smith.entries) {
      for (final p in entry.paragraphs) {
        for (final s in p) {
          if (s is DictionaryTermLink) {
            termLinks++;
            expect(smith.lookup(s.key), isNotEmpty, reason: s.key);
          } else if (s is DictionaryVerseLink) {
            verseLinks++;
          }
        }
      }
    }
    expect(termLinks, greaterThan(1000));
    expect(verseLinks, 17392);
    expect(smith.search('bethel').first.term, 'Bethel');
  });

  test('every bundled dictionary is in the assets', () {
    expect(bundledDictionaryIds, ['easton', 'smith']);
    for (final id in bundledDictionaryIds) {
      expect(File(dictionaryAsset(id)).existsSync(), isTrue, reason: id);
    }
  });
}
