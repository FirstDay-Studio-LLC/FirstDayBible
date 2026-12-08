// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';

import 'package:firstday_bible/src/study/lexicon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Lexicon load(LexiconLanguage language) =>
      decodeBundledLexicon(File(language.assetPath).readAsBytesSync());

  test('the Greek lexicon is complete and credited', () {
    final greek = load(LexiconLanguage.greek);
    expect(greek.language, LexiconLanguage.greek);
    expect(greek.entries, hasLength(9550));
    expect(greek.meta['licence'], startsWith('CC BY 4.0'));
    expect(greek.meta['credit'], contains('STEP Bible'));
    expect(
      greek.meta['source'],
      startsWith('https://raw.githubusercontent.com/STEPBible/'),
    );
    final love = greek.lookup('G26').single;
    expect(foldForSearch(love.lemma), foldForSearch('ἀγάπη'));
    expect(love.gloss, 'love');
    expect(love.definition, isNot(contains('<')));
    expect(greek.lookup('G2316').first.gloss, contains('God'));
    expect(greek.search('love').map((e) => e.key), contains('G0026'));
  });

  test('the Hebrew lexicon is complete and credited', () {
    final hebrew = load(LexiconLanguage.hebrew);
    expect(hebrew.entries, hasLength(11682));
    expect(hebrew.meta['credit'], contains('STEP Bible'));
    expect(hebrew.lookup('H1').first.gloss, 'father');
    expect(hebrew.lookup('H430'), isNotEmpty);
    for (final entry in hebrew.entries) {
      expect(entry.lemma, isNotEmpty, reason: entry.key);
    }
  });
}
