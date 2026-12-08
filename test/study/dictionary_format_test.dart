// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/study/dictionary_format.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_dictionary.dart';

void main() {
  final dictionary = BibleDictionary.parse(fakeDictionary);

  test('reads the header and entries', () {
    expect(dictionary.id, 'test');
    expect(dictionary.title, 'Test Dictionary');
    expect(dictionary.credit, contains('made up'));
    expect(dictionary.entries.map((e) => e.term), [
      'Aaron',
      'Moses',
      'Bethel',
      'Abel',
      'Abel',
    ]);
  });

  test('splits paragraphs and links', () {
    final aaron = dictionary.lookup('aaron').single;
    final paragraphs = aaron.paragraphs;
    expect(paragraphs, hasLength(2));
    final first = paragraphs.first;
    expect(first[0], isA<DictionaryText>());
    expect(first[0].text, 'Test brother of ');
    final moses = first[1] as DictionaryTermLink;
    expect(moses.key, 'moses');
    expect(moses.text, 'MOSES');
    final verse = first[3] as DictionaryVerseLink;
    expect(verse.text, 'Ex. 6:20');
    expect(verse.passage?.code, 'EXO.6.20');
    final apocrypha = paragraphs[1][1] as DictionaryVerseLink;
    expect(apocrypha.passage, isNull);
    expect(
      aaron.plainText,
      'Test brother of MOSES (Ex. 6:20).\n'
      'Second paragraph about 1 Macc. 1:1.',
    );
  });

  test('parses OSIS references, including whole chapters', () {
    expect(parseDictionaryOsis('Gen.12')?.code, 'GEN.12');
    expect(parseDictionaryOsis('Exod.4.27-Exod.4.30')?.code, 'EXO.4.27-30');
    expect(parseDictionaryOsis('Ps.23.1')?.code, 'PSA.23.1');
    expect(parseDictionaryOsis('Nope.1.1'), isNull);
    expect(parseDictionaryOsis('Gen.x'), isNull);
  });

  test('looks up and searches headwords', () {
    expect(dictionary.lookup('ABEL'), hasLength(2));
    expect(dictionary.lookup('nobody'), isEmpty);
    expect(dictionary.search('abel').map((e) => e.term), ['Abel', 'Abel']);
    expect(dictionary.search('a').map((e) => e.term), [
      'Aaron',
      'Abel',
      'Abel',
    ]);
    expect(dictionary.search('thel').single.term, 'Bethel');
    expect(dictionary.search('  '), isEmpty);
    expect(dictionary.search('a', limit: 2), hasLength(2));
  });

  test('round-trips through writeDictionary', () {
    final text = writeDictionary(
      id: 'x',
      meta: {'title': 'X\tY', 'credit': 'C'},
      entries: const [
        DictionaryEntry('One', 'First {r:Gen.1.1|Gen. 1:1}.\nA \\ slash.'),
      ],
    );
    final back = BibleDictionary.parse(text);
    expect(back.id, 'x');
    expect(back.title, 'X Y');
    expect(
      back.entries.single.body,
      'First {r:Gen.1.1|Gen. 1:1}.\nA \\ slash.',
    );
  });

  test('refuses other files', () {
    expect(
      () => BibleDictionary.parse('#FDLEX1\tgreek\n'),
      throwsFormatException,
    );
    expect(
      () => BibleDictionary.parse('#FDDICT1\tx\nno tab here\n'),
      throwsFormatException,
    );
  });
}
