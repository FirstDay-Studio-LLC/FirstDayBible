// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/study/interlinear_format.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_interlinear.dart';

void main() {
  // Lines in TAGNT's layout; glosses are placeholders.
  String tagnt(String ref, String greek, String strong) =>
      '$ref\t$greek\tgloss-test\t$strong\tdict=gloss\tNA28+TR\t\t\tes\tx';

  group('parseTagntWord', () {
    test('reads a word found everywhere', () {
      final w = parseTagntWord(
        tagnt('Jhn.3.16#05=NKO', 'θεὸς (theos)', 'G2316=N-NSM-T'),
      )!;
      expect((w.book, w.chapter, w.verse), ('JHN', 3, 16));
      expect(w.word.source, WordSource.nestleAland);
      expect(w.word.greek, 'θεὸς');
      expect(w.word.transliteration, 'theos');
      expect(w.word.english, 'gloss-test');
      expect(w.word.strongs, ['G2316']);
      expect(w.word.grammar, ['N-NSM-T']);
    });

    test('keeps Nestle-Aland and KJV words, drops others', () {
      String type(String t) => tagnt('Mat.1.1#01=$t', 'λ (l)', 'G0001=ADV');
      expect(
        parseTagntWord(type('N(k)O'))!.word.source,
        WordSource.nestleAland,
      );
      expect(parseTagntWord(type('n'))!.word.source, WordSource.nestleAland);
      expect(
        parseTagntWord(type('NK(o)'))!.word.source,
        WordSource.nestleAland,
      );
      expect(parseTagntWord(type('KO'))!.word.source, WordSource.traditional);
      expect(parseTagntWord(type('k(o)'))!.word.source, WordSource.traditional);
      expect(parseTagntWord(type('O')), isNull);
      expect(parseTagntWord(type('o')), isNull);
    });

    test(
      'reads numbered books, alternative verse numbers and joined words',
      () {
        final w = parseTagntWord(
          tagnt(
            '1Jn.2.14[2.13]#03=NKO',
            'κἀγὼ (kagō)',
            'G2532=CONJ + G1473=P-1NS',
          ),
        )!;
        expect((w.book, w.chapter, w.verse), ('1JN', 2, 14));
        expect(w.word.strongs, ['G2532', 'G1473']);
        expect(w.word.grammar, ['CONJ', 'P-1NS']);
        final extended = parseTagntWord(
          tagnt('Act.24.12#12=N(k)O', 'ἐπίστασιν (epistasin)', 'G20447=N-ASF'),
        )!;
        expect(extended.word.strongs, ['G20447']);
      },
    );

    test('skips lines that are not words and refuses broken ones', () {
      expect(parseTagntWord('# Mat.1.1\tΒίβλος'), isNull);
      expect(parseTagntWord('#_Word=Grammar\tG0976=N-NSF'), isNull);
      expect(parseTagntWord(''), isNull);
      expect(
        () => parseTagntWord(tagnt('Xyz.1.1#01=NKO', 'λ (l)', 'G0001=ADV')),
        throwsFormatException,
      );
      expect(
        () => parseTagntWord(tagnt('Mat.1.1#01=NKO', 'λ', 'G0001=ADV')),
        throwsFormatException,
      );
      expect(
        () => parseTagntWord(tagnt('Mat.1.1#01=NKO', 'λ (l)', 'H0001=ADV')),
        throwsFormatException,
      );
    });
  });

  group('GreekInterlinear', () {
    test('reads chapters, verses and words', () {
      final i = GreekInterlinear.parse(fakeInterlinearSource);
      expect(i.chapterCount, 2);
      expect(i.meta['licence'], 'CC BY 4.0');
      final john3 = i.chapter('JHN', 3);
      expect(john3.map((v) => v.verse), [16, 17]);
      expect(john3.first.words, hasLength(4));
      expect(john3.first.wordsFor(traditional: false), hasLength(3));
      expect(john3.first.wordsFor(traditional: true), hasLength(4));
      expect(john3.last.wordsFor(traditional: false), isEmpty);
      expect(john3.first.words.last.strongs, ['G2532', 'G1473']);
      expect(i.chapter('GEN', 1), isEmpty);
    });

    test('writes what it reads', () {
      final i = GreekInterlinear.parse(fakeInterlinearSource);
      final w = i.chapter('JHN', 3).first.words.last;
      expect(
        interlinearWordLine(w),
        'N\tκἀγώ\tkagō\tand-I-test\tG2532+G1473\tCONJ+P-1NS',
      );
    });

    test('refuses files that are not interlinears or are broken', () {
      expect(() => GreekInterlinear.parse('hello'), throwsFormatException);
      expect(
        () => GreekInterlinear.parse('#FDINT1\tx\n=1\n'),
        throwsFormatException,
      );
      expect(
        () => GreekInterlinear.parse('#FDINT1\tx\n@JHN\t1\nN\ta\n'),
        throwsFormatException,
      );
      expect(
        () => GreekInterlinear.parse(
          '#FDINT1\tx\n@JHN\t1\n=1\nZ\ta\tb\tc\td\te\n',
        ),
        throwsFormatException,
      );
      expect(
        () => GreekInterlinear.parse('#FDINT1\tx\n@JHN\tzero\n'),
        throwsFormatException,
      );
    });
  });

  test('describes grammar codes in words', () {
    expect(
      describeGreekGrammar('V-AAI-3S'),
      'verb, aorist active indicative, 3rd person singular',
    );
    expect(
      describeGreekGrammar('V-2AAP-NSM'),
      'verb, aorist active participle, nominative singular masculine',
    );
    expect(
      describeGreekGrammar('N-NSM-T'),
      'noun, nominative singular masculine',
    );
    expect(
      describeGreekGrammar('T-ASM'),
      'article, accusative singular masculine',
    );
    expect(
      describeGreekGrammar('P-1GS'),
      'personal pronoun, 1st person genitive singular',
    );
    expect(
      describeGreekGrammar('P-2GP'),
      'personal pronoun, 2nd person genitive plural',
    );
    expect(describeGreekGrammar('CONJ'), 'conjunction');
    expect(describeGreekGrammar('ZZZ'), 'ZZZ');
    const word = InterlinearWord(
      source: WordSource.nestleAland,
      greek: 'κἀγώ',
      transliteration: 'kagō',
      english: 'and I',
      strongs: ['G2532', 'G1473'],
      grammar: ['CONJ', 'P-1NS'],
    );
    expect(
      word.grammarText,
      'conjunction + personal pronoun, 1st person nominative singular',
    );
  });
}
