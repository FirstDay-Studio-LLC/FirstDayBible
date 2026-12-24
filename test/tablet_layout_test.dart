// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/layout.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'plans/fake_plans.dart';
import 'reader/fake_bible.dart';
import 'study/cross_references_page_test.dart' show fakeCrossReferences;

/// Sets the test screen to [width] x [height] logical pixels.
void setScreen(WidgetTester tester, double width, double height) {
  tester.view
    ..physicalSize = Size(width, height)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget testApp() => FirstDayBibleApp(
  store: MemorySettingsStore(),
  bibleLoader: FakeBibleLoader().call,
  planLoader: fakePlanLoader,
  crossReferenceLoader: () => Future.value(fakeCrossReferences),
);

/// Taps the verse text [text] in the reader.
Future<void> tapVerse(WidgetTester tester, String text) async {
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
}

void main() {
  testWidgets('a phone keeps the menu in a drawer', (tester) async {
    setScreen(tester, 400, 800);
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('menu-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-menu-panel')), findsNothing);
  });

  testWidgets('a tablet keeps the menu open beside the reader', (tester) async {
    setScreen(tester, 1280, 800);
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('menu-button')), findsNothing);
    expect(find.byKey(const ValueKey('app-menu-panel')), findsOneWidget);

    // Choices open their pages, and the menu stays.
    await tester.tap(find.byKey(const ValueKey('menu-today')));
    await tester.pumpAndSettle();
    expect(find.text('Reading plans'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-menu-panel')), findsOneWidget);
  });

  testWidgets('Bible text stays a readable width on a tablet', (tester) async {
    setScreen(tester, 1280, 800);
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    final text = find.textContaining('KJV alpha one.', findRichText: true);
    expect(tester.getSize(text.first).width, lessThanOrEqualTo(readingWidth));
  });

  testWidgets('turning a tablet keeps the chapter being read', (tester) async {
    setScreen(tester, 1280, 800);
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-menu-panel')), findsOneWidget);

    setScreen(tester, 800, 1280);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-menu-panel')), findsNothing);
    expect(find.byKey(const ValueKey('menu-button')), findsOneWidget);
    expect(find.text('Genesis 1'), findsOneWidget);
  });

  testWidgets('cross references open beside the text in landscape', (
    tester,
  ) async {
    setScreen(tester, 1280, 800);
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tapVerse(tester, 'Gamma two.');
    await tester.tap(find.byKey(const ValueKey('cross-references')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-pane')), findsOneWidget);
    expect(find.text('Cross references: Genesis 1:2'), findsOneWidget);
    // The reader is still showing beside the pane.
    expect(find.text('Genesis 1'), findsOneWidget);

    // Opening a reference moves the reader and keeps the list open.
    await tester.tap(find.text('John 3:16'));
    await tester.pumpAndSettle();
    expect(find.text('John 3'), findsOneWidget);
    expect(find.text('Cross references: Genesis 1:2'), findsOneWidget);

    // The pane's close button closes it.
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('study-pane')),
        matching: find.byType(CloseButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-pane')), findsNothing);
    expect(find.text('Cross references: Genesis 1:2'), findsNothing);
  });

  testWidgets('cross references still open full screen on a phone', (
    tester,
  ) async {
    setScreen(tester, 400, 800);
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tapVerse(tester, 'Gamma two.');
    await tester.tap(find.byKey(const ValueKey('cross-references')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-pane')), findsNothing);
    expect(find.text('Cross references: Genesis 1:2'), findsOneWidget);
  });
}
