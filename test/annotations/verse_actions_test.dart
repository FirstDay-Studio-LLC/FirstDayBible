// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/annotations/verse_mark.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';

void main() {
  final gen12 = VerseRef(bookByCode('GEN')!, 1, 2);

  Future<MemoryAnnotationStore> start(WidgetTester tester) async {
    final store = MemoryAnnotationStore();
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        annotationStore: store,
        bibleLoader: FakeBibleLoader().call,
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> tapVerse(WidgetTester tester, String text) async {
    // Tap on the verse's words inside the paragraph.
    final rich = find.textContaining(text, findRichText: true).first;
    final paragraph = tester.renderObject<RenderParagraph>(rich);
    final plain = paragraph.text.toPlainText();
    final offset = plain.indexOf(text) + 1;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: offset, extentOffset: offset + 1),
    );
    final origin = paragraph.localToGlobal(Offset.zero);
    await tester.tapAt(origin + boxes.first.toRect().center);
    await tester.pumpAndSettle();
  }

  testWidgets('tapping a verse bookmarks, highlights and notes it', (
    tester,
  ) async {
    final store = await start(tester);

    await tapVerse(tester, 'Gamma two.');
    expect(find.text('Genesis 1:2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('bookmark-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Remove bookmark'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('highlight-green')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('note-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('note-field')), 'Hello');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 10));
    final saved = decodeAnnotations(store.text!);
    final mark = saved[gen12]!;
    expect(mark.bookmarked, isTrue);
    expect(mark.highlight, HighlightColor.green);
    expect(mark.note, 'Hello');

    // Close the sheet: the highlight and bookmark show on the text.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bookmark), findsOneWidget);
    expect(find.byIcon(Icons.sticky_note_2_outlined), findsOneWidget);
  });

  testWidgets('the list opens the chapter and can remove a mark', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tapVerse(tester, 'Genesis two one.');
    await tester.tap(find.byKey(const ValueKey('bookmark-toggle')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('marks-tile')));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2:1'), findsOneWidget);
    expect(find.text('Genesis two one.'), findsOneWidget);

    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2:1'), findsNothing);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Genesis 2:1'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2'), findsOneWidget);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('marks-tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2:1'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2:1'), findsOneWidget);
  });
}
