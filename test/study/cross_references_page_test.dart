// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/study/cross_references.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';

/// Made-up cross references: Genesis 1:2 points to John 3:16, a range
/// across chapters, and 30 verses of Jude (to test "Show all").
final CrossReferences fakeCrossReferences = CrossReferences.parse(
  [
    crossReferenceMagic,
    '#licence\tCC BY 4.0',
    [
      'GEN.1.2',
      'JHN.3.16',
      'JHN.1.1-JHN.2.1',
      for (var v = 1; v <= 30; v++) 'JUD.1.$v',
    ].join('\t'),
  ].join('\n'),
);

final Finder xrefScrollable = find.descendant(
  of: find.byKey(const ValueKey('xref-list')),
  matching: find.byType(Scrollable),
);

void main() {
  Future<void> start(WidgetTester tester, {CrossReferences? refs}) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        bibleLoader: FakeBibleLoader().call,
        crossReferenceLoader: () => Future.value(refs),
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
    await tester.tap(find.byKey(const ValueKey('cross-references')));
    await tester.pumpAndSettle();
  }

  testWidgets('lists a verse\'s cross references with their text', (
    tester,
  ) async {
    await start(tester, refs: fakeCrossReferences);
    await openFor(tester, 'Gamma two.');

    expect(find.text('Cross references: Genesis 1:2'), findsOneWidget);
    expect(find.text('John 3:16'), findsOneWidget);
    expect(find.text('John three sixteen.'), findsOneWidget);
    expect(find.text('John 1:1-2:1'), findsOneWidget);
    expect(find.text('John one one. …'), findsOneWidget);

    // Only the first ones are listed until "Show all".
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('xref-show-all')),
      200,
      scrollable: xrefScrollable,
    );
    expect(find.text('Show all 32'), findsOneWidget);
    expect(find.byKey(const ValueKey('xref-JUD.1.30')), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('xref-show-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('xref-show-all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('xref-show-all')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('xref-JUD.1.30')),
      200,
      scrollable: xrefScrollable,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('xref-credit')),
      200,
      scrollable: xrefScrollable,
    );
  });

  testWidgets('opening a cross reference shows it in the reader', (
    tester,
  ) async {
    await start(tester, refs: fakeCrossReferences);
    await openFor(tester, 'Gamma two.');
    await tester.tap(find.text('John 3:16'));
    await tester.pumpAndSettle();

    expect(find.text('John 3'), findsOneWidget);
    final view = tester.widget<ChapterView>(
      find.byKey(const ValueKey('chapter JHN 3')),
    );
    expect(view.focus, (16, 16));
  });

  testWidgets('a verse without cross references says so', (tester) async {
    await start(tester, refs: fakeCrossReferences);
    await openFor(tester, 'alpha one.');
    expect(find.byKey(const ValueKey('xref-none')), findsOneWidget);
    expect(find.byKey(const ValueKey('xref-credit')), findsOneWidget);
  });

  testWidgets('a build without the data says so', (tester) async {
    await start(tester);
    await openFor(tester, 'Gamma two.');
    expect(find.byKey(const ValueKey('xref-missing')), findsOneWidget);
  });
}
