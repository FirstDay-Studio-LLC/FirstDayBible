// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/study/strong_definition_page.dart';
import 'package:firstday_bible/src/study/strongs_inline.dart';
import 'package:firstday_bible/src/study/tagged_text.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';
import 'fake_lexicon.dart';

/// Made-up tagged words for the fake Bible's Genesis 1:2, which is split
/// over two paragraphs ("Beta two." / "Gamma two.").
final TaggedText _tagged = TaggedText.parse(
  [
    '$taggedTextMagic\tKJV',
    'GEN.1.2\tBeta\tH0001\ttwo\tH0430a\tGamma\tH0002 H0003',
  ].join('\n'),
);

TaggedWord _w(String text, List<String> strongs) => TaggedWord(text, strongs);

void main() {
  group('alignTaggedWords', () {
    test('marks each tagged word in order and keeps every character', () {
      final words = [
        _w('In the beginning', ['H7225']),
        _w('God', ['H0430']),
        _w('created', ['H1254']),
      ];
      final (runs, next) = alignTaggedWords(
        'In the beginning God created the heavens.',
        words,
        0,
      );
      expect(next, 3);
      expect(
        runs.map((r) => r.text).join(),
        'In the beginning God created '
        'the heavens.',
      );
      expect(
        [
          for (final r in runs)
            if (r.word != null) r.text,
        ],
        ['In the beginning', 'God', 'created'],
      );
    });

    test('carries on into the next line of the verse', () {
      final words = [
        _w('Beta', ['H0001']),
        _w('Gamma', ['H0002']),
      ];
      final (first, i) = alignTaggedWords('Beta two.', words, 0);
      expect(i, 1);
      expect(first.first.word, words[0]);
      final (second, j) = alignTaggedWords('Gamma two.', words, i);
      expect(j, 2);
      expect(second.first.word, words[1]);
    });

    test('matches whole words only and skips a word not in the text', () {
      final words = [
        _w('he', ['H1931']),
        _w('missing', ['H9999']),
        _w('shepherd', ['H7462']),
      ];
      final (runs, next) = alignTaggedWords('The shepherd, he', words, 0);
      // "he" is not matched inside "The" or "shepherd".
      expect(runs.where((r) => r.word != null).single.text, 'he');
      expect(next, 1);
      final (skipped, after) = alignTaggedWords('my shepherd', words, 1);
      expect(skipped.where((r) => r.word != null).single.text, 'shepherd');
      expect(after, 3);
    });

    test('shortStrong drops the letter and leading zeros', () {
      expect(shortStrong('H0430'), '430');
      expect(shortStrong('G0025'), '25');
      expect(shortStrong('H0871a'), '871a');
    });
  });

  Future<void> start(WidgetTester tester, StrongsDisplay display) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore({SettingKeys.strongsDisplay: display.name}),
        bibleLoader: FakeBibleLoader().call,
        lexiconLoader: fakeLexiconLoader,
        strongsLoader: (_) => Future.value(_tagged),
      ),
    );
    await tester.pumpAndSettle();
  }

  String chapterText(WidgetTester tester) => [
    for (final e in find.byType(RichText).evaluate())
      (e.renderObject! as RenderParagraph).text.toPlainText(
        includeSemanticsLabels: false,
      ),
  ].join(' | ');

  Future<void> tapText(WidgetTester tester, String text) async {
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

  testWidgets('numbers next to words open their definition', (tester) async {
    await start(tester, StrongsDisplay.numbers);
    final text = chapterText(tester);
    expect(text, contains('Beta 1 two 430a.'));
    expect(text, contains('Gamma 2,3 two.'));

    await tapText(tester, ' 1 ');
    expect(find.byType(StrongDefinitionPage), findsOneWidget);
    expect(find.text('Test father.'), findsOneWidget);
  });

  testWidgets('underlined words open their definition', (tester) async {
    await start(tester, StrongsDisplay.words);
    expect(chapterText(tester), isNot(contains('430')));
    await tapText(tester, 'Beta');
    expect(find.byType(StrongDefinitionPage), findsOneWidget);
    expect(find.text('H0001'), findsOneWidget);
  });

  testWidgets('off shows plain text', (tester) async {
    await start(tester, StrongsDisplay.off);
    expect(chapterText(tester), isNot(contains('430')));
    await tapText(tester, 'Beta');
    expect(find.byType(StrongDefinitionPage), findsNothing);
  });

  testWidgets('the menu changes the setting', (tester) async {
    await start(tester, StrongsDisplay.off);
    await tester.tap(find.byKey(const ValueKey('reader-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('strongs-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('strongs-display-numbers')));
    await tester.pumpAndSettle();
    expect(chapterText(tester), contains('Beta 1 two 430a.'));
  });
}
