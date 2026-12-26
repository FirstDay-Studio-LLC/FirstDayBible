// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';

import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/reader/compare_layout.dart'
    show plainVerseText;
import 'package:firstday_bible/src/search/bible_search.dart';
import 'package:firstday_bible/src/search/search_page.dart' show verseTextAt;
import 'package:flutter_test/flutter_test.dart';

/// Made-up verses for tests; not Bible text.
final BibleText sample = BibleText.parse(
  [
    '$bibleFileMagic\tTST\tTest',
    'B\tGEN',
    'C\t1',
    'V\t1\tThe green Lamp shines.',
    'V\t2\tA lamp, a candle and a green door.',
    'V\t3-4\tThe Shepherd\'s lamp${paragraphBreak}went out.',
    'B\tJHN',
    'C\t1',
    'V\t1\tA good shepherd keeps the lamps lit.',
    'V\t2\tÉlan and blessing; blessed are the lamps.',
  ].join('\n'),
);

List<String> labels(SearchResults r) => [for (final h in r.hits) h.label];

void main() {
  test('finds what a word-by-word reading of every verse finds', () async {
    final kjv = decodeBundledBible(
      File(BundledBible.kjv.assetPath).readAsBytesSync(),
    );
    for (final input in [
      'the',
      'bless*',
      '"in the beginning"',
      '"the lord thy"',
      '"lov* the lord"',
      '"the lor*"',
      "god's",
      'grace truth',
      '150',
      'zzz',
    ]) {
      final query = SearchQuery.parse(input);
      final expected = [
        for (final b in kjv.books)
          for (var c = 1; c <= b.chapterCount; c++)
            for (final v in kjv.verses(b, c))
              if (matchVerse(plainVerseText(v.text), query) != null)
                '${b.name} $c:${v.number}',
      ];
      final found = searchBible(kjv, query, limit: 50);
      expect(found.total, expected.length, reason: input);
      expect(labels(found), expected.take(50), reason: input);
      final inSteps = await searchBibleInSteps(kjv, query, limit: 50);
      expect(inSteps!.total, expected.length, reason: input);
    }
  });

  test('wordsOf folds each word and drops the punctuation', () {
    expect(
      wordsOf('For God—so “loved” us, 3 times!'),
      ' for god so loved us 3 times ',
    );
    expect(wordsOf('Élan d’Œuvre'), ' elan d oeuvre ');
    expect(wordsOf(''), ' ');
  });

  test('a search that was replaced gives nothing', () async {
    final kjv = decodeBundledBible(
      File(BundledBible.kjv.assetPath).readAsBytesSync(),
    );
    final found = await searchBibleInSteps(
      kjv,
      SearchQuery.parse('the'),
      cancelled: () => true,
    );
    expect(found, isNull);
  });

  test('verseTextAt says nothing for a verse left out', () {
    final gen = bookByCode('GEN')!;
    expect(verseTextAt(sample, gen, 1, 4), "The Shepherd's lamp went out.");
    expect(verseTextAt(sample, gen, 1, 5), isEmpty);
  });

  group('SearchQuery.parse', () {
    test('splits words, phrases and prefixes and folds case', () {
      final q = SearchQuery.parse('Lamp "good  Shepherd" bless*');
      expect(q.terms, [
        [const SearchWord('lamp')],
        [const SearchWord('good'), const SearchWord('shepherd')],
        [const SearchWord('bless', isPrefix: true)],
      ]);
    });

    test('ignores punctuation, repeats and empty input', () {
      expect(SearchQuery.parse('  ,.; ').isEmpty, isTrue);
      expect(SearchQuery.parse('""').isEmpty, isTrue);
      expect(SearchQuery.parse('lamp lamp LAMP').terms, hasLength(1));
      expect(SearchQuery.parse("shepherd's").terms, [
        [const SearchWord('shepherd')],
        [const SearchWord('s')],
      ]);
    });

    test('an unclosed quote still makes a phrase', () {
      expect(SearchQuery.parse('"green door').terms, [
        [const SearchWord('green'), const SearchWord('door')],
      ]);
    });

    test('limits the length and number of terms', () {
      final many = List.generate(50, (i) => 'w$i').join(' ');
      expect(SearchQuery.parse(many).terms, hasLength(maxQueryTerms));
      final long = 'a' * (maxQueryLength * 3);
      expect(
        SearchQuery.parse(long).terms.single.single.text,
        hasLength(maxQueryLength),
      );
    });
  });

  group('searchBible', () {
    SearchResults run(
      String q, {
      SearchScope scope = SearchScope.wholeBible,
      BibleBook? book,
    }) => searchBible(sample, SearchQuery.parse(q), scope: scope, book: book);

    test('matches whole words in any case', () {
      expect(labels(run('lamp')), [
        'Genesis 1:1',
        'Genesis 1:2',
        'Genesis 1:3-4',
      ]);
      expect(labels(run('LAMPS')), ['John 1:1', 'John 1:2']);
    });

    test('needs every word', () {
      expect(labels(run('green lamp')), ['Genesis 1:1', 'Genesis 1:2']);
      expect(labels(run('green shepherd')), isEmpty);
    });

    test('prefix words match word starts only', () {
      expect(labels(run('lamp*')), hasLength(5));
      expect(labels(run('amp*')), isEmpty);
      expect(labels(run('bless*')), ['John 1:2']);
    });

    test('phrases need the words together and in order', () {
      expect(labels(run('"good shepherd"')), ['John 1:1']);
      expect(labels(run('"shepherd good"')), isEmpty);
      expect(labels(run('"lamp went"')), [
        'Genesis 1:3-4',
      ], reason: 'paragraph marks do not break a phrase');
    });

    test('ignores accents and apostrophes split words', () {
      expect(labels(run('elan')), ['John 1:2']);
      expect(labels(run('shepherd')), ['Genesis 1:3-4', 'John 1:1']);
      expect(labels(run("shepherd's")), ['Genesis 1:3-4']);
    });

    test('limits the scope', () {
      expect(labels(run('lamps', scope: SearchScope.oldTestament)), isEmpty);
      expect(labels(run('lamp*', scope: SearchScope.newTestament)), [
        'John 1:1',
        'John 1:2',
      ]);
      expect(
        labels(run('lamp*', scope: SearchScope.book, book: bookByCode('GEN'))),
        hasLength(3),
      );
      expect(labels(run('lamp', scope: SearchScope.book)), isEmpty);
    });

    test('gives match ranges in plain text and joined verse refs', () {
      final hit = run('"lamp went" shepherd').hits.single;
      expect(hit.text, "The Shepherd's lamp went out.");
      expect(hit.ref.verse, 3);
      expect(hit.verseNumber, '3-4');
      expect(
        [for (final (s, e) in hit.matches) hit.text.substring(s, e)],
        ['Shepherd', 'lamp went'],
      );
    });

    test('counts every match but returns at most the limit', () {
      final r = searchBible(sample, SearchQuery.parse('the'), limit: 2);
      expect(r.hits, hasLength(2));
      expect(r.total, 4);
      expect(r.isTruncated, isTrue);
    });
  });

  test('searches a whole bundled Bible quickly', () {
    final bsb = decodeBundledBible(
      File(BundledBible.bsb.assetPath).readAsBytesSync(),
    );
    final watch = Stopwatch()..start();
    final r = searchBible(bsb, SearchQuery.parse('"in the beginning"'));
    watch.stop();
    expect(r.hits.first.label, 'Genesis 1:1');
    expect(r.hits.map((h) => h.ref.book.code), contains('JHN'));
    expect(searchBible(bsb, SearchQuery.parse('love')).total, greaterThan(300));
    // ignore: avoid_print
    print('BSB phrase search: ${watch.elapsedMilliseconds} ms');
  });
}
