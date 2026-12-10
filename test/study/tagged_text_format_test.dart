// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/study/tagged_text_format.dart';
import 'package:flutter_test/flutter_test.dart';

VerseRef ref(String book, int c, int v) => VerseRef(bookByCode(book)!, c, v);

void main() {
  group('taggedWordsInUsfm', () {
    test('reads words and their Strong\'s numbers', () {
      expect(
        taggedWordsInUsfm(
          r'\w Alpha|strong="H0871a"\w* \w the beta|strong="H7225"\w* '
          r'plain words \w gamma|lemma="x" strong="G25"\w*.',
        ),
        const [
          TaggedWord('Alpha', ['H0871a']),
          TaggedWord('the beta', ['H7225']),
          TaggedWord('gamma', ['G0025']),
        ],
      );
    });

    test('keeps several numbers, nested words and inner markers', () {
      expect(
        taggedWordsInUsfm(
          r'\wj \+w delta|strong="G1161,G2532"\+w*\wj* '
          r'\add \+w epsilon|strong="H0001 H0002"\+w*\add* '
          r'\w the \+nd zeta\+nd*|strong="H3068"\w*',
        ),
        const [
          TaggedWord('delta', ['G1161', 'G2532']),
          TaggedWord('epsilon', ['H0001', 'H0002']),
          TaggedWord('the zeta', ['H3068']),
        ],
      );
    });

    test('skips words without a usable number', () {
      expect(
        taggedWordsInUsfm(
          r'\w eta|lemma="x"\w* \w theta|strong="X12"\w* \w iota\w* '
          r'\w kappa|strong="G0"\w*',
        ),
        isEmpty,
      );
    });

    test('cuts very long phrases and caps the number list', () {
      final long = 'word ' * 40;
      final numbers = [for (var i = 1; i <= 10; i++) 'G$i'].join(',');
      final words = taggedWordsInUsfm('\\w $long|strong="$numbers"\\w*');
      expect(words.single.text.length, maxTaggedPhraseLength);
      expect(words.single.strongs, hasLength(maxStrongsPerWord));
    });
  });

  group('taggedWordsInUsfmBook', () {
    const book = r'''
\id GEN Test
\h Genesis
\mt1 Genesis
\c 1
\s1 Heading \w not|strong="H9999"\w*
\p
\v 1 \w Alpha|strong="H0001"\w* \w beta|strong="H0002"\w*\f + \fr 1:1 \ft \w note|strong="H9998"\w*\f*
\v 2 \w gamma|strong="H0003"\w*
\q1 \w delta|strong="H0004"\w*
\p \v 3 untagged \v 4-5 \w epsilon|strong="H0005"\w*
\c 2
\v 1 \w zeta|strong="H0006"\w* \x - \xt \w xref|strong="H9997"\w*\x*
''';

    test('splits a book into verses, skipping headings and notes', () {
      final verses = taggedWordsInUsfmBook(book)!;
      expect(verses.keys, [
        ref('GEN', 1, 1),
        ref('GEN', 1, 2),
        ref('GEN', 1, 4),
        ref('GEN', 2, 1),
      ]);
      expect(verses[ref('GEN', 1, 1)]!.map((w) => w.text), ['Alpha', 'beta']);
      expect(verses[ref('GEN', 1, 2)]!.map((w) => w.text), ['gamma', 'delta']);
      expect(verses[ref('GEN', 1, 4)]!.single.strongs, ['H0005']);
      expect(verses[ref('GEN', 2, 1)]!.single.text, 'zeta');
    });

    test('keeps a psalm title that starts verse 1', () {
      const psalm = r'''
\id PSA Test
\c 23
\s1 The LORD Is My Shepherd
\d \v 1 \w A Psalm|strong="H4210"\w* \w of David|strong="H1732"\w*.
\q1 \w The LORD|strong="H3068"\w* \w is my shepherd|strong="H7462"\w*;
\d \w not a verse|strong="H9999"\w*
\q1 \v 2 \w He makes me lie down|strong="H7257"\w*
''';
      final verses = taggedWordsInUsfmBook(psalm)!;
      expect(verses[ref('PSA', 23, 1)]!.map((w) => w.strongs.single), [
        'H4210',
        'H1732',
        'H3068',
        'H7462',
      ]);
      expect(verses[ref('PSA', 23, 2)]!.single.strongs, ['H7257']);
    });

    test('ignores books outside the 66', () {
      expect(taggedWordsInUsfmBook('\\id FRT\n\\c 1\n\\v 1 x'), isNull);
    });

    test('rejects a chapter the book does not have', () {
      expect(
        () => taggedWordsInUsfmBook('\\id JUD\n\\c 2\n\\v 1 x'),
        throwsFormatException,
      );
    });
  });

  group('TaggedText', () {
    test('writes and reads back', () {
      final words = {
        ref('GEN', 1, 1): const [
          TaggedWord('In', ['H0871a']),
          TaggedWord('the\tbeginning', ['H7225']),
        ],
        ref('JHN', 3, 16): const [
          TaggedWord('loved', ['G0025', 'G5368']),
        ],
      };
      final file = [
        '$taggedTextMagic\tKJV',
        '#licence\tPublic domain',
        for (final e in words.entries) taggedTextLine(e.key, e.value),
      ].join('\n');
      final tagged = TaggedText.parse(file);
      expect(tagged.abbreviation, 'KJV');
      expect(tagged.meta['licence'], 'Public domain');
      expect(tagged.verseCount, 2);
      expect(tagged.forVerse(ref('GEN', 1, 1))[1].text, 'the beginning');
      expect(tagged.forVerse(ref('JHN', 3, 16)).single.strongs, [
        'G0025',
        'G5368',
      ]);
      expect(tagged.forVerse(ref('JUD', 1, 1)), isEmpty);
    });

    test('rejects broken files', () {
      expect(() => TaggedText.parse('#FDXREF1\n'), throwsFormatException);
      expect(
        () => TaggedText.parse('$taggedTextMagic\tKJV\nGEN.1.1\tIn'),
        throwsFormatException,
      );
      expect(
        () => TaggedText.parse('$taggedTextMagic\tKJV\nXYZ.1.1\tIn\tH1'),
        throwsFormatException,
      );
      expect(
        () => TaggedText.parse('$taggedTextMagic\tKJV\nJUD.2.1\tIn\tH1'),
        throwsFormatException,
      );
      expect(
        () => TaggedText.parse('$taggedTextMagic\tKJV\nGEN.1.1\tIn\tnone'),
        throwsFormatException,
      );
    });
  });
}
