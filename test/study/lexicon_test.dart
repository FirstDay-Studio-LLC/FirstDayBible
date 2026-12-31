// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/study/lexicon.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_lexicon.dart';

void main() {
  final greek = Lexicon.parse(fakeGreekLexicon);
  final hebrew = Lexicon.parse(fakeHebrewLexicon);

  group('normalizeStrong', () {
    test('pads, capitalises the prefix and keeps the letter', () {
      expect(normalizeStrong('G26'), 'G0026');
      expect(normalizeStrong(' g0026 '), 'G0026');
      expect(normalizeStrong('h430G'), 'H0430G');
      expect(normalizeStrong('H1a'), 'H0001a');
      expect(normalizeStrong('G00026'), 'G0026');
    });

    test('rejects other text', () {
      for (final bad in ['', 'G', 'love', 'X26', 'G12345', 'G0', 'G26AB']) {
        expect(normalizeStrong(bad), isNull, reason: bad);
      }
    });
  });

  group('Lexicon', () {
    test('parses entries and meta', () {
      expect(greek.language, LexiconLanguage.greek);
      expect(greek.meta['licence'], 'CC BY 4.0');
      expect(greek.entries, hasLength(3));
      final love = greek.entries.first;
      expect(love.lemma, 'ἀγάπη');
      expect(
        love.definition,
        'Test definition of love.\nSecond line, see '
        'G5368.',
      );
      expect(love.wordKind, 'Greek noun (feminine)');
    });

    test('looks up plain and extended numbers', () {
      expect(greek.lookup('g26').single.gloss, 'love');
      expect(hebrew.lookup('H1').map((e) => e.key), ['H0001G', 'H0001H']);
      expect(hebrew.lookup('H0001H').single.gloss, '(Huram)-abi');
      expect(hebrew.lookup('h1h').single.key, 'H0001H');
      expect(hebrew.lookup('H430').single.gloss, 'God');
      expect(greek.lookup('H430'), isEmpty);
      expect(greek.lookup('G9999'), isEmpty);
      expect(greek.lookup('love'), isEmpty);
    });

    test('searches meanings, transliterations and words', () {
      expect(greek.search('love').map((e) => e.key), ['G0026', 'G5368']);
      expect(greek.search('to love').single.key, 'G5368');
      expect(greek.search('THEOS').single.key, 'G2316');
      expect(greek.search('agape').single.key, 'G0026');
      // Accents are ignored.
      expect(greek.search('αγαπη').single.key, 'G0026');
      expect(hebrew.search('god').single.key, 'H0430G');
      expect(hebrew.search('elohim').single.key, 'H0430G');
      expect(hebrew.search('e.lo.him').single.key, 'H0430G');
      expect(greek.search('   '), isEmpty);
      expect(greek.search('love', limit: 1), hasLength(1));
    });

    test('rejects malformed files', () {
      for (final bad in [
        '',
        'not a lexicon',
        '#FDLEX1\tlatin\n',
        '#FDLEX1\tgreek\nG0001\tG0001\ta\n',
        '#FDLEX1\tgreek\nH0001\tH0001\ta\tb\tc\td\te\n',
        '#FDLEX1\tgreek\nG0001\tG1\ta\tb\tc\td\te\n',
        '#FDLEX1\tgreek\nG0001\tG0001\ta\tb\tc\td\te\n'
            'G0001\tG0001\ta\tb\tc\td\te\n',
      ]) {
        expect(() => Lexicon.parse(bad), throwsFormatException, reason: bad);
      }
    });
  });

  test('escapeField and unescapeField round trip', () {
    const text = 'one\ntwo \\ three\tfour';
    final escaped = escapeField(text);
    expect(escaped.contains('\n'), isFalse);
    expect(escaped.contains('\t'), isFalse);
    expect(unescapeField(escaped), 'one\ntwo \\ three four');
  });

  test('lexiconHtmlToText keeps text and line breaks only', () {
    expect(
      lexiconHtmlToText(
        ' <b>love</b>, -ης <BR /> __1. <b>Of men</b>: '
        "<ref='Jhn.13.35'>Jhn.13:35;</ref><br>a &amp; b &lt;c&gt;"
        '<script>x</script>',
      ),
      'love, -ης\n1. Of men: Jhn.13:35;\na & b <c>x',
    );
  });

  test('describeMorph', () {
    expect(describeMorph('G:V'), 'Greek verb');
    expect(describeMorph('H:N-M'), 'Hebrew noun (masculine)');
    expect(describeMorph('A:Adv'), 'Aramaic adverb');
    expect(describeMorph('N:N-M-P'), 'Name of a person');
    expect(describeMorph('N:N--L'), 'Name of a place');
    expect(describeMorph('N:N--T'), 'Name');
    expect(describeMorph('G:A / G:ADV'), 'Greek adjective or Greek adverb');
    expect(
      describeMorph('G:PRT-N+G:CONJ'),
      'Greek particle + Greek conjunction',
    );
    expect(describeMorph('Ps1c'), 'Ps1c');
    expect(describeMorph(''), '');
  });

  test('foldForSearch', () {
    expect(foldForSearch('Ἀγάπη, LOVE!'), 'αγαπη love');
    expect(foldForSearch('λόγος'), 'λογοσ');
    // The same accent as a modern tonos (U+03AC) and as an oxia (U+1F71).
    expect(foldForSearch('\u03AC \u1F71'), 'α α');
    expect(foldForSearch('אֱלֹהִים'), 'אלהים');
  });
}
