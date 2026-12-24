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

  testWidgets('add a verse to a new study pad, write in it, open the verse', (
    tester,
  ) async {
    final store = await start(tester);

    await tapVerse(tester, 'Gamma two.');
    await tester.ensureVisible(find.byKey(const ValueKey('pad-add-verse')));
    await tester.tap(find.byKey(const ValueKey('pad-add-verse')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-pad-new')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('pad-title-field')),
      'Creation',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Added Genesis 1:2 to "Creation".'), findsOneWidget);

    // Close the verse sheet and open the pad from More.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pads-tile')));
    await tester.pumpAndSettle();
    expect(find.text('1 entry'), findsOneWidget);
    await tester.tap(find.text('Creation'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1:2'), findsOneWidget);
    expect(find.text('Beta two. Gamma two.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pad-add-text')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('note-field')),
      'In the beginning, light.',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('In the beginning, light.'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 10));
    final file = readAnnotationsFile(store.text!);
    expect(file.pads.single.entries, hasLength(2));

    // Tapping the verse goes back to the reader at that chapter.
    await tester.tap(find.text('Genesis 1:2'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pads-tile')), findsNothing);
    expect(find.textContaining('Gamma two.', findRichText: true), findsWidgets);
  });

  testWidgets('delete a study pad and undo', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const ValueKey('menu-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pads-tile')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No study pads yet'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pad-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('pad-title-field')),
      'Prayer',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // A new pad opens straight away.
    expect(find.textContaining('This study pad is empty'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete study pad'));
    await tester.pumpAndSettle();
    expect(find.text('Prayer'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Prayer'), findsOneWidget);
  });
}
