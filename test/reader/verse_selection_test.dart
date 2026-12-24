// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/reader/passage_picker.dart';
import 'package:firstday_bible/src/reader/verse_selection.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_bible.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> tapWords(WidgetTester tester, String words) async {
    final rich = find.textContaining(words, findRichText: true).first;
    final paragraph = tester.renderObject<RenderParagraph>(rich);
    final at = paragraph.text
        .toPlainText(includeSemanticsLabels: false)
        .indexOf(words);
    final box = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: at + 1, extentOffset: at + 2),
        )
        .first;
    await tester.tapAt(
      paragraph.localToGlobal(Offset.zero) + box.toRect().center,
    );
    // A second tap could still come, so a single tap waits for it.
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
  }

  Future<MemorySettingsStore> start(
    WidgetTester tester, {
    Size size = const Size(393, 852),
    double text = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final store = MemorySettingsStore();
    await tester.pumpWidget(
      FirstDayBibleApp(store: store, bibleLoader: FakeBibleLoader().call),
    );
    await tester.pumpAndSettle();
    return store;
  }

  test('verse numbers are joined into ranges', () {
    expect(verseListLabel([3]), '3');
    expect(verseListLabel([5, 3, 4, 8]), '3-5, 8');
    expect(verseListLabel([1, 3, 4]), '1, 3-4');
  });

  test('the printed paragraph sign is left out of the text', () {
    final bible = BibleText.parse(
      '#FDB1\tKJV\tTest\nB\tGEN\nC\t1\nV\t1\t$paragraphBreak¶ Alpha ¶beta.',
    );
    expect(
      bible.verses(bookByCode('GEN')!, 1).single.text,
      '${paragraphBreak}Alpha beta.',
    );
  });

  test('book tiles use names people know, each different', () {
    final names = [for (final b in bibleBooks) bookShortName(b)];
    expect(names.toSet(), hasLength(66));
    expect(names, containsAll(['Mark', 'John', 'Phil', 'Song', 'Ezek']));
    expect(names.every((n) => n.length <= 6), isTrue);
  });

  testWidgets('several verses are copied and highlighted together', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await start(tester);
    Future<void> pick() async {
      await tapWords(tester, 'KJV alpha one.');
      await tester.tap(find.byKey(const ValueKey('select-verses')));
      await tester.pumpAndSettle();
      expect(find.text('Genesis 1:1'), findsOneWidget);
      await tapWords(tester, 'Gamma two.');
      expect(find.text('Genesis 1:1-2'), findsOneWidget);
    }

    await pick();
    await tester.tap(find.byKey(const ValueKey('selection-copy')));
    await tester.pumpAndSettle();
    expect(copied, startsWith('1 KJV alpha one.'));
    expect(copied, endsWith('— Genesis 1:1-2 (KJV)'));
    expect(find.byKey(const ValueKey('verse-selection-bar')), findsNothing);

    await pick();
    await tester.tap(find.byKey(const ValueKey('selection-bookmark')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bookmark), findsNWidgets(2));

    // Tapping a picked verse drops it; back stops picking.
    await pick();
    await tapWords(tester, 'Gamma two.');
    expect(find.text('Genesis 1:1'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('verse-selection-bar')), findsNothing);
  });

  testWidgets('the bottom bar opens search and daily reading', (tester) async {
    await start(tester);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Reading plans'), findsOneWidget);
  });

  for (final (size, text) in [
    (const Size(320, 568), 2.0),
    (const Size(393, 852), 3.0),
    (const Size(852, 393), 1.0),
  ]) {
    testWidgets('fits ${size.width}x${size.height} at ${text}x text', (
      tester,
    ) async {
      await start(tester, size: size, text: text);
      expect(tester.takeException(), isNull);
      await tapWords(tester, 'KJV alpha one.');
      await tester.ensureVisible(find.byKey(const ValueKey('select-verses')));
      await tester.tap(find.byKey(const ValueKey('select-verses')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('verse-selection-bar')), findsOneWidget);
    });
  }
}
