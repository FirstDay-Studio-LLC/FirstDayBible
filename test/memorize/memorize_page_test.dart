// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';

void main() {
  Future<MemorySettingsStore> start(WidgetTester tester) async {
    final store = MemorySettingsStore();
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: store,
        annotationStore: MemoryAnnotationStore(),
        bibleLoader: FakeBibleLoader().call,
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> tapVerse(WidgetTester tester, String text) async {
    final rich = find.textContaining(text, findRichText: true).first;
    final paragraph = tester.renderObject<RenderParagraph>(rich);
    final plain = paragraph.text.toPlainText();
    final offset = plain.indexOf(text) + 1;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: offset, extentOffset: offset + 1),
    );
    final origin = paragraph.localToGlobal(Offset.zero);
    await tester.tapAt(origin + boxes.first.toRect().center);
    // A second tap could still come, so a single tap waits for it.
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
  }

  testWidgets('memorize a verse from the reader, practice and check it', (
    tester,
  ) async {
    final store = await start(tester);

    await tapVerse(tester, 'Gamma two.');
    await tester.ensureVisible(find.byKey(const ValueKey('memorize-verse')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('memorize-verse')));
    await tester.pumpAndSettle();

    expect(find.text('Genesis 1:2'), findsOneWidget);
    expect(find.text('Step 1 of 6: Read it through'), findsOneWidget);
    expect(find.text('Gamma'), findsOneWidget);
    expect(store.values[SettingKeys.memoryVerses], contains('GEN.1.2'));

    // Hide every word, then peek at one.
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const ValueKey('memory-harder')));
      await tester.pump();
    }
    expect(find.text('Step 6 of 6: Say it from memory'), findsOneWidget);
    expect(find.text('Gamma'), findsNothing);
    final harder = tester.widget<FilledButton>(
      find.byKey(const ValueKey('memory-harder')),
    );
    expect(harder.onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('memory-word-0')));
    await tester.pump();
    expect(find.text('Beta'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('memory-typed')),
      'beta two gamma',
    );
    await tester.tap(find.byKey(const ValueKey('memory-check')));
    await tester.pumpAndSettle();
    expect(find.text('You had 3 of 4 words (75%).'), findsOneWidget);
    expect(store.values[SettingKeys.memoryVerses], contains('"level":5'));

    // The list under More shows it with its progress.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('memory-tile')));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1:2'), findsOneWidget);
    expect(find.text('Say it from memory · practiced 1 time'), findsOneWidget);

    // Remove, then undo.
    await tester.tap(find.byKey(const ValueKey('memory-remove-GEN.1.2')));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1:2'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1:2'), findsOneWidget);

    // Opening it again starts at the step reached last time.
    await tester.tap(find.text('Genesis 1:2'));
    await tester.pumpAndSettle();
    expect(find.text('Step 6 of 6: Say it from memory'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('memory-toggle')));
    await tester.pump();
    expect(store.values[SettingKeys.memoryVerses], isNot(contains('GEN.1.2')));
  });

  testWidgets('empty memory list explains how to add verses', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('menu-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('memory-tile')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No memory verses yet'), findsOneWidget);
  });
}
