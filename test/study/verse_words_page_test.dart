// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/study/lexicon.dart';
import 'package:firstday_bible/src/study/strong_definition_page.dart';
import 'package:firstday_bible/src/study/tagged_text.dart';
import 'package:firstday_bible/src/study/verse_words_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';
import 'fake_lexicon.dart';

/// Made-up tagged words for Genesis 1:2 and John 3:16.
final TaggedText fakeTaggedText = TaggedText.parse(
  [
    '$taggedTextMagic\tKJV',
    '#licence\tPublic domain',
    'GEN.1.2\tFather word\tH0001\tthe God word\tH0430a',
    'JHN.3.16\tlove word\tG0026 G5368\tunknown\tG9999',
  ].join('\n'),
);

void main() {
  Future<void> start(WidgetTester tester, {TaggedText? tagged}) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        bibleLoader: FakeBibleLoader().call,
        lexiconLoader: fakeLexiconLoader,
        strongsLoader: (_) => Future.value(tagged),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openFor(WidgetTester tester, String text) async {
    final rich = find.textContaining(text, findRichText: true).first;
    final paragraph = tester.renderObject<RenderParagraph>(rich);
    final offset = paragraph.text.toPlainText().indexOf(text) + 1;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: offset, extentOffset: offset + 1),
    );
    await tester.tapAt(
      paragraph.localToGlobal(Offset.zero) + boxes.first.toRect().center,
    );
    // A second tap could still come, so a single tap waits for it.
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('verse-words')));
    await tester.tap(find.byKey(const ValueKey('verse-words')));
    await tester.pumpAndSettle();
  }

  testWidgets("lists a verse's words with their Strong's numbers", (
    tester,
  ) async {
    await start(tester, tagged: fakeTaggedText);
    await openFor(tester, 'Gamma two.');

    expect(find.text('Words: Genesis 1:2'), findsOneWidget);
    expect(find.text('Father word'), findsOneWidget);
    expect(find.text('H0001'), findsOneWidget);
    expect(find.textContaining('אָב  av'), findsOneWidget);
    // H0430a is not in the lexicon, so it falls back to H0430.
    expect(find.text('H0430a'), findsOneWidget);
    expect(find.textContaining('אֱלֹהִים  elohim'), findsOneWidget);
    expect(find.byKey(const ValueKey('words-credit')), findsOneWidget);

    await tester.tap(find.text('Father word'));
    await tester.pumpAndSettle();
    expect(find.byType(StrongDefinitionPage), findsOneWidget);
    expect(find.text('Test father.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Tapping the number itself opens its definition too.
    await tester.tap(find.byKey(const ValueKey('strong-H0430a')));
    await tester.pumpAndSettle();
    expect(find.byType(StrongDefinitionPage), findsOneWidget);
    expect(find.text('H0430a'), findsOneWidget);
    expect(find.textContaining('elohim'), findsOneWidget);
  });

  testWidgets('shows one row per number and plain unknown numbers', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: VerseWordsPage(
          verse: VerseRef(bookByCode('JHN')!, 3, 16),
          loader: (_) => Future.value(fakeTaggedText),
          lexiconLoader: fakeLexiconLoader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('love word'), findsNWidgets(2));
    expect(find.text('G5368'), findsOneWidget);
    expect(find.textContaining('φιλέω'), findsOneWidget);
    expect(find.text('G9999'), findsOneWidget);
    expect(find.text('Not in the brief lexicon'), findsOneWidget);
  });

  testWidgets('loads and credits the translation being read', (tester) async {
    final asked = <BundledBible>[];
    await tester.pumpWidget(
      MaterialApp(
        home: VerseWordsPage(
          verse: VerseRef(bookByCode('JHN')!, 3, 16),
          bible: BundledBible.bsb,
          loader: (bible) {
            asked.add(bible);
            return Future.value(fakeTaggedText);
          },
          lexiconLoader: fakeLexiconLoader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(asked, [BundledBible.bsb]);
    expect(find.textContaining('Berean translation tables'), findsOneWidget);
  });

  testWidgets('says when a verse has no numbers', (tester) async {
    await start(tester, tagged: fakeTaggedText);
    await openFor(tester, 'alpha one.');
    expect(find.byKey(const ValueKey('words-none')), findsOneWidget);
  });

  testWidgets('says when the numbers are not in this build', (tester) async {
    await start(tester);
    await openFor(tester, 'Gamma two.');
    expect(find.byKey(const ValueKey('words-missing')), findsOneWidget);
  });

  test('lookupTaggedStrong falls back to the plain number', () async {
    final lexicons = [
      for (final l in LexiconLanguage.values) await fakeLexiconLoader(l),
    ];
    expect(lookupTaggedStrong(lexicons, 'G0026').single.gloss, 'love');
    expect(lookupTaggedStrong(lexicons, 'H0430a').single.gloss, 'God');
    expect(lookupTaggedStrong(lexicons, 'G9999'), isEmpty);
  });
}
