// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/annotations/verse_actions.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/study/tagged_text.dart';
import 'package:firstday_bible/src/study/verse_words_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';
import 'fake_lexicon.dart';

/// Made-up tagged words that match the fake Bible's Genesis 1:2 text.
final TaggedText _tagged = TaggedText.parse(
  [
    '$taggedTextMagic\tKJV',
    '#licence\tPublic domain',
    'GEN.1.2\tBeta\tH0001\ttwo\tH0430a',
  ].join('\n'),
);

void main() {
  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        bibleLoader: FakeBibleLoader().call,
        lexiconLoader: fakeLexiconLoader,
        strongsLoader: (_) => Future.value(_tagged),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapWord(WidgetTester tester, String text) async {
    final rich = find.textContaining(text, findRichText: true).first;
    final paragraph = tester.renderObject<RenderParagraph>(rich);
    final plain = paragraph.text.toPlainText(includeSemanticsLabels: false);
    final offset = plain.indexOf(text) + 1;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: offset, extentOffset: offset + 1),
    );
    await tester.tapAt(
      paragraph.localToGlobal(Offset.zero) + boxes.first.toRect().center,
    );
    // A second tap could still come, so a single tap waits for it.
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
  }

  Future<void> openWord(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const ValueKey('verse-word')));
    await tester.tap(find.byKey(const ValueKey('verse-word')));
    await tester.pumpAndSettle();
  }

  testWidgets('tapping a KJV word shows only its Hebrew word', (tester) async {
    await start(tester);
    await tapWord(tester, 'Beta');
    expect(find.text('Original word for "Beta"'), findsOneWidget);
    await openWord(tester);
    expect(find.byKey(const ValueKey('word-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('word-1-0')), findsNothing);
    expect(find.textContaining('H0001'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('words-all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('word-1-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('words-all')), findsNothing);
  });

  testWidgets('a word without a number lists the words that have one', (
    tester,
  ) async {
    await start(tester);
    await tapWord(tester, 'Gamma');
    await openWord(tester);
    expect(find.byKey(const ValueKey('word-untagged')), findsOneWidget);
    expect(find.byKey(const ValueKey('word-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('word-1-0')), findsOneWidget);
  });

  testWidgets('the verse menu still opens from a tapped word', (tester) async {
    await start(tester);
    await tapWord(tester, 'Gamma');
    expect(find.byKey(const ValueKey('verse-words')), findsOneWidget);
  });

  test('splitWords keeps every character', () {
    expect(splitWords(' In the  beginning, God'), [
      ' In ',
      'the  ',
      'beginning, ',
      'God',
    ]);
    expect(splitWords('   '), ['   ']);
    expect(splitWords(' In the  beginning').join(), ' In the  beginning');
  });

  test('plainWord drops punctuation around a word', () {
    expect(plainWord(' God, '), 'God');
    expect(plainWord('“Lord’s”'), 'Lord’s');
    expect(plainWord('...'), '');
  });

  test('matchTaggedWords ignores case and punctuation', () {
    final words = _tagged.forVerse(VerseRef(bookByCode('GEN')!, 1, 2));
    expect(matchTaggedWords(words, 'beta.').map((w) => w.text), ['Beta']);
    expect(matchTaggedWords(words, 'Gamma'), isEmpty);
    expect(matchTaggedWords(words, ','), isEmpty);
  });
}
