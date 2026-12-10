// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';

import 'package:firstday_bible/src/study/lexicon_format.dart';
import 'package:firstday_bible/src/study/strongs_dictionary_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("reads Strong's Greek XML", () {
    const xml = '''
<entries><entry strongs="00025">
 <strongs>25</strongs>   <greek BETA="A)GAPA/W" unicode="ἀγαπάω" translit="agapáō"/>   <pronunciation strongs="ag-ap-ah'-o"/>
 <strongs_derivation>perhaps from <greek BETA="A)/GAN" unicode="ἄγαν" translit="ágan"/> (much) (or compare <strongsref language="GREEK" strongs="5689"/>);</strongs_derivation><strongs_def> to love (in a social or
 moral sense)</strongs_def><kjv_def>:--(be-)love(-ed).</kjv_def> Compare <strongsref language="GREEK" strongs="5368"/>.
<see language="GREEK" strongs="5368"/>
</entry><entry strongs="02717">
 <strongs>2717</strongs>
</entry></entries>''';
    final entries = strongsGreekEntries(xml);
    expect(entries, hasLength(1)); // 2717 is an unused number
    final e = entries.single;
    expect(e.key, 'G0025');
    expect(e.lemma, 'ἀγαπάω');
    expect(e.transliteration, 'agapáō');
    expect(e.gloss, 'to love (in a social or moral sense)');
    expect(
      e.definition,
      'perhaps from ἄγαν (much) (or compare G5689); to love (in a social or '
      'moral sense)\nKJV: (be-)love(-ed). Compare G5368.',
    );
  });

  test("reads Strong's Hebrew XML", () {
    const xml = '''
<lexicon><entry id="H1">
  <w pos="n-m" pron="awb" xlit="ʼâb" xml:lang="heb">אָב</w>
  <source>a primitive word;</source>
  <meaning><def>father</def>, in a literal and immediate application</meaning>
  <usage>chief, (fore-) father(-less).</usage>
</entry><entry id="H2">
  <w pos="n-m" pron="ab" xlit="ʼab" xml:lang="arc">אַב</w>
  <source>(Aramaic) corresponding to <w src="H1">1</w></source>
  <usage>father.</usage>
</entry></lexicon>''';
    final entries = strongsHebrewEntries(xml);
    expect(entries.map((e) => e.key), ['H0001', 'H0002']);
    expect(entries[0].gloss, 'father');
    expect(
      entries[0].definition,
      'Part of speech: masculine noun\nOrigin: a primitive word;\n'
      'Meaning: father, in a literal and immediate application\n'
      'KJV: chief, (fore-) father(-less).',
    );
    expect(entries[1].definition, contains('corresponding to H0001'));
    expect(entries[1].gloss, 'father');
  });

  test('spells out Hebrew parts of speech', () {
    expect(
      hebrewPartOfSpeech('n-pr-m n-pr-loc'),
      'name of a man or name of a place',
    );
    expect(hebrewPartOfSpeech('zz'), 'zz');
  });

  for (final language in LexiconLanguage.values) {
    test("bundled Strong's ${language.label} dictionary reads", () {
      final lexicon = Lexicon.parse(
        utf8.decode(
          gzip.decode(
            File(StrongsDictionary.strongs.assetPath(language))
                .readAsBytesSync(),
          ),
        ),
      );
      expect(lexicon.language, language);
      expect(lexicon.entries.length, greaterThan(5000));
      expect(lexicon.meta['credit'], contains('James Strong'));
      final sample = language == LexiconLanguage.greek ? 'G0026' : 'H0430';
      expect(lexicon.lookup(sample).single.lemma, isNotEmpty);
    });
  }
}
