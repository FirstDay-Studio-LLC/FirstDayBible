// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/annotations/marks_page.dart';
import 'package:firstday_bible/src/annotations/verse_mark.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

  testWidgets('a tap beside a typed note asks before it is lost', (
    tester,
  ) async {
    await start(tester);
    await tapVerse(tester, 'Gamma two.');
    final field = find.byKey(const ValueKey('note-field'));

    // Nothing typed: it closes.
    await tester.tap(find.byKey(const ValueKey('note-edit')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(field, findsNothing);

    await tester.tap(find.byKey(const ValueKey('note-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'A long note');
    await tester.pump();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('A long note'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Don't save"));
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.text('Genesis 1:2'), findsOneWidget);
  });

  testWidgets('the list opens the chapter and can remove a mark', (
    tester,
  ) async {
    await start(tester);
    await tester.fling(
      find.byKey(const ValueKey('chapter-scroll')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    await tapVerse(tester, 'Genesis two one.');
    await tester.tap(find.byKey(const ValueKey('bookmark-toggle')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('menu-button')));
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

    await tester.tap(find.byKey(const ValueKey('menu-button')));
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

  testWidgets('the list shows the text of a verse joined with another', (
    tester,
  ) async {
    final annotations = Annotations(MemoryAnnotationStore())
      ..setBookmarked(gen12, bookmarked: true);
    addTearDown(annotations.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MarksPage(
          annotations: annotations,
          onOpen: (_) {},
          bible: BibleText.parse(
            '$bibleFileMagic\tT\tTest\nB\tGEN\nC\t1\nV\t1-2\tOne and two.\n',
          ),
        ),
      ),
    );
    expect(find.text('One and two.'), findsOneWidget);
  });

  testWidgets('labels are made on a verse, filtered, renamed and deleted', (
    tester,
  ) async {
    final store = await start(tester);
    await tapVerse(tester, 'Gamma two.');
    await tester.ensureVisible(find.byKey(const ValueKey('label-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('label-new')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('label-name-field')),
      'Prayer',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final chip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Prayer'),
    );
    expect(chip.selected, isTrue);

    await tester.pump(const Duration(milliseconds: 10));
    final saved = readAnnotationsFile(store.text!);
    expect(saved.labels.single.name, 'Prayer');
    expect(saved.marks[gen12]!.labels, {saved.labels.single.id});

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('marks-tile')));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1:2'), findsOneWidget);
    expect(find.text('Prayer'), findsNWidgets(2)); // filter chip and row

    await tester.tap(find.byKey(const ValueKey('labels-manage')));
    await tester.pumpAndSettle();
    expect(find.text('1 verse'), findsOneWidget);
    await tester.tap(find.text('Prayer'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('label-name-field')),
      'Praise',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Praise'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete label'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Praise'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    // The verse had only the label, so it is gone from the list.
    expect(find.text('Genesis 1:2'), findsNothing);
  });

  testWidgets('copy verse puts the text and reference on the clipboard', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await start(tester);
    await tapVerse(tester, 'Gamma two.');
    await tester.ensureVisible(find.byKey(const ValueKey('copy-verse')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('copy-verse')));
    await tester.pumpAndSettle();

    expect(copied, 'Beta two. Gamma two.\n— Genesis 1:2 (KJV)');
    expect(find.text('Copied Genesis 1:2'), findsOneWidget);
  });

  testWidgets('a broken annotations file shows a warning banner', (
    tester,
  ) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        annotationStore: MemoryAnnotationStore('{not valid json'),
        bibleLoader: FakeBibleLoader().call,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotations-load-error')),
      findsOneWidget,
    );
  });

  test('dark theme highlights use a softer tint than light theme', () {
    for (final c in HighlightColor.values) {
      expect(
        c.backgroundFor(Brightness.dark).a,
        lessThan(c.backgroundFor(Brightness.light).a),
      );
    }
  });
}
