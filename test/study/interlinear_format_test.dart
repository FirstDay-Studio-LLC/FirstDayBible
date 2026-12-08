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
      expect(w.word.original, 'θεὸς');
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

  group('parseTahotWord', () {
    // Lines in TAHOT's layout; glosses are placeholders.
    String tahot(String ref, String hebrew, String strong, String grammar) =>
        '$ref\t$hebrew\tbe./re.Shit\tin/ gloss-test\t$strong\t$grammar'
        '\t\t\tx\t\t\tx';

    test('reads a word with a prefix and verse-end punctuation', () {
      final w = parseTahotWord(
        tahot(
          'Gen.1.1#01=L',
          'בְּ/רֵאשִׁ֖ית\\׃',
          'H9003/{H7225G}\\H9016',
          'HR/Ncfsa',
        ),
      )!;
      expect((w.book, w.chapter, w.verse), ('GEN', 1, 1));
      expect(w.word.source, WordSource.masoretic);
      expect(w.word.original, 'בְּרֵאשִׁ֖ית׃');
      expect(w.word.transliteration, 'be.re.Shit');
      expect(w.word.english, 'in gloss-test');
      expect(w.word.strongs, ['H9003', 'H7225G']);
      expect(w.word.grammar, ['HR', 'HNcfsa']);
      expect(w.word.isHebrew, isTrue);
      expect(
        w.word.grammarText,
        'preposition + noun, feminine singular absolute',
      );
    });

    test('uses English verse numbers and keeps psalm titles as verse 0', () {
      final w = parseTahotWord(
        tahot('Psa.3.0(3.1)#01=L', 'מִזְמ֥וֹר', '{H4210}', 'HNcmsa'),
      )!;
      expect((w.book, w.chapter, w.verse), ('PSA', 3, 0));
    });

    test('keeps Leningrad, restored and corrected words, drops others', () {
      String type(String t) => tahot('Gen.1.1#01=$t', 'א', '{H0001}', 'HNcmsa');
      expect(parseTahotWord(type('L')), isNotNull);
      expect(parseTahotWord(type('L(abh)')), isNotNull);
      expect(parseTahotWord(type('LBH(a+C)')), isNotNull);
      expect(parseTahotWord(type('R')), isNotNull);
      expect(parseTahotWord(type('Q(K)')), isNotNull);
      expect(parseTahotWord(type('X')), isNull);
      expect(parseTahotWord(type('V')), isNull);
      expect(
        parseTahotWord('Isa.44.24#16=Q(K)\t\t[ ]\t[ ]\t\t\t\t\t\t\t\t'),
        isNull,
      );
    });

    test(
      'drops maqqef and divider parts, joins names and two-word readings',
      () {
        final what = parseTahotWord(
          tahot(
            'Exo.4.2#04=Q(K)',
            'מַה/־/זֶּ֣ה',
            '{H4100}/H9014/{H2088}',
            'HPi//Tm',
          ),
        )!;
        expect(what.word.original, 'מַה־זֶּ֣ה');
        expect(what.word.strongs, ['H4100', 'H2088']);
        expect(what.word.grammar, ['HPi', 'HTm']);
        final two = parseTahotWord(
          tahot(
            'Gen.30.11#03=Q(K)',
            'בָּ֣א//גָ֑ד',
            '{H0935G}//{H1409}',
            'HVqp3ms//Ncmsa',
          ),
        )!;
        expect(two.word.original, 'בָּ֣א גָ֑ד');
        expect(two.word.strongs, ['H0935G', 'H1409']);
        final paseq = parseTahotWord(
          tahot(
            'Neh.2.13#17=Q(K)',
            'הֵ֣ם\\׀/ /פְּרוּצִ֔ים',
            '{H1992}\\H9015/ /{H6555}',
            'HPp3mp//Vqsmpa',
          ),
        )!;
        expect(paseq.word.strongs, ['H1992', 'H6555']);
        final name = parseTahotWord(
          tahot('Gen.4.22#06=L', 'תּ֣וּבַל', '{H8423}+', 'HNpm'),
        )!;
        expect(name.word.strongs, ['H8423']);
        final aramaic = parseTahotWord(
          tahot('Dan.2.4#05=L', 'מַלְכָּא', '{H4430}', 'ANcmsd'),
        )!;
        expect(aramaic.word.grammar, ['ANcmsd']);
      },
    );

    test('skips lines that are not words and refuses broken ones', () {
      expect(parseTahotWord('# Gen.1.1\tbe.re.Shit'), isNull);
      expect(parseTahotWord(''), isNull);
      expect(
        () => parseTahotWord(tahot('Xyz.1.1#01=L', 'א', '{H0001}', 'HNcmsa')),
        throwsFormatException,
      );
      expect(
        () => parseTahotWord(tahot('Gen.1.1#01=L', 'א', '{G0001}', 'HNcmsa')),
        throwsFormatException,
      );
      expect(
        () => parseTahotWord(
          tahot('Gen.1.1#01=L', 'א', 'H9003/{H0001}', 'HNcmsa'),
        ),
        throwsFormatException,
      );
      expect(
        () => parseTahotWord(tahot('Gen.1.1#01=L', 'א', '{H0001}', 'Ncmsa')),
        throwsFormatException,
      );
    });
  });

  test('describes Hebrew and Aramaic grammar codes in words', () {
    expect(
      describeHebrewGrammar('HVqp3ms'),
      'verb, qal perfect, 3rd person masculine singular',
    );
    expect(
      describeHebrewGrammar('HVhw3mp'),
      'verb, hiphil sequential imperfect, 3rd person masculine plural',
    );
    expect(
      describeHebrewGrammar('HVqrmsa'),
      'verb, qal active participle, masculine singular absolute',
    );
    expect(describeHebrewGrammar('HVqcc'), 'verb, qal infinitive construct');
    expect(describeHebrewGrammar('HNcmpa'), 'noun, masculine plural absolute');
    expect(describeHebrewGrammar('HNpm'), 'proper noun, name of a man');
    expect(describeHebrewGrammar('HTo'), 'direct object marker');
    expect(describeHebrewGrammar('HTd'), 'definite article');
    expect(
      describeHebrewGrammar('HSp3ms'),
      'pronoun suffix, 3rd person masculine singular',
    );
    expect(
      describeHebrewGrammar('HPp1bs'),
      'personal pronoun, 1st person common singular',
    );
    expect(describeHebrewGrammar('HC'), 'conjunction');
    expect(
      describeHebrewGrammar('AVap3ms'),
      'verb, aphel perfect, 3rd person masculine singular (Aramaic)',
    );
    expect(describeHebrewGrammar('HZ'), 'HZ');
    expect(describeHebrewGrammar('X'), 'X');
  });

  group('Interlinear', () {
    test('reads chapters, verses and words', () {
      final i = Interlinear.parse(fakeInterlinearSource);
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

    test('reads Hebrew words and psalm titles', () {
      final i = Interlinear.parse(fakeHebrewInterlinearSource);
      expect(i.chapterCount, 2);
      expect(i.chapter('PSA', 3).map((v) => v.verse), [0, 1]);
      final first = i.chapter('GEN', 1).single.wordsFor(traditional: false);
      expect(first, hasLength(2));
      expect(first.first.source, WordSource.masoretic);
      expect(
        interlinearWordLine(first.first),
        'M\tבְּרֵאשִׁ֖ית\tbe.re.Shit\tin-beginning-test\tH9003+H7225G'
        '\tHR+HNcfsa',
      );
    });

    test('writes what it reads', () {
      final i = Interlinear.parse(fakeInterlinearSource);
      final w = i.chapter('JHN', 3).first.words.last;
      expect(
        interlinearWordLine(w),
        'N\tκἀγώ\tkagō\tand-I-test\tG2532+G1473\tCONJ+P-1NS',
      );
    });

    test('refuses files that are not interlinears or are broken', () {
      expect(() => Interlinear.parse('hello'), throwsFormatException);
      expect(
        () => Interlinear.parse('#FDINT1\tx\n=1\n'),
        throwsFormatException,
      );
      expect(
        () => Interlinear.parse('#FDINT1\tx\n@JHN\t1\nN\ta\n'),
        throwsFormatException,
      );
      expect(
        () => Interlinear.parse('#FDINT1\tx\n@JHN\t1\n=1\nZ\ta\tb\tc\td\te\n'),
        throwsFormatException,
      );
      expect(
        () => Interlinear.parse('#FDINT1\tx\n@JHN\tzero\n'),
        throwsFormatException,
      );
      expect(
        () => Interlinear.parse('#FDINT1\tx\n@JHN\t1\n=-1\n'),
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
      original: 'κἀγώ',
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
