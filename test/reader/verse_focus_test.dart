// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/reader/chapter_layout.dart';
import 'package:firstday_bible/src/reader/compare_layout.dart';
import 'package:firstday_bible/src/reader/reader_controller.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_bible.dart';

/// A made-up chapter of [count] one-line paragraphs. Placeholder words,
/// not Bible text.
List<ChapterItem> longChapter(int count) => [
  for (var v = 1; v <= count; v++)
    Verse('$v', 'Placeholder words for verse $v.$paragraphBreak'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final gen = bookByCode('GEN')!;
  final jhn = bookByCode('JHN')!;

  group('verseRange and overlapsFocus', () {
    test('read plain, joined and lettered verse labels', () {
      expect(verseRange('16'), (16, 16));
      expect(verseRange('1-2'), (1, 2));
      expect(verseRange('3a'), (3, 3));
      expect(verseRange('5-4'), (5, 5));
      expect(verseRange('x'), (0, 0));
    });

    test('a label overlaps the focus when it shares any verse', () {
      expect(overlapsFocus('16', (16, 16)), isTrue);
      expect(overlapsFocus('15', (16, 18)), isFalse);
      expect(overlapsFocus('18', (16, 18)), isTrue);
      expect(overlapsFocus('19', (16, 18)), isFalse);
      expect(overlapsFocus('15-16', (16, 16)), isTrue);
      expect(overlapsFocus('x', (0, 0)), isFalse);
    });
  });

  group('ReaderController.openPassage', () {
    test('opens the chapter of the first verse and marks the verses', () {
      final c = ReaderController(loader: FakeBibleLoader().call);
      var notified = 0;
      c.addListener(() => notified++);

      c.openPassage(Passage.verses(VerseRef(jhn, 3, 16), VerseRef(jhn, 3, 18)));
      expect((c.book, c.chapter), (jhn, 3));
      expect((c.focusStart, c.focusEnd), (16, 18));
      expect(notified, 1);

      // Asking again for the same verses still asks the screen to scroll.
      final request = c.focusRequest;
      c.openPassage(Passage.verses(VerseRef(jhn, 3, 16), VerseRef(jhn, 3, 18)));
      expect(c.focusRequest, request + 1);
      expect(notified, 2);
    });

    test('a passage into the next chapter is marked to the chapter end', () {
      final c = ReaderController(
        loader: FakeBibleLoader().call,
      )..openPassage(Passage.verses(VerseRef(jhn, 3, 16), VerseRef(jhn, 4, 2)));
      expect((c.focusStart, c.focusEnd), (16, maxVerseNumber));
    });

    test('one verse is marked alone', () {
      final c = ReaderController(loader: FakeBibleLoader().call)
        ..openPassage(Passage.verses(VerseRef(gen, 1, 2)));
      expect((c.focusStart, c.focusEnd), (2, 2));
    });

    test('a whole chapter, moving on or picking a chapter clears it', () {
      final c = ReaderController(loader: FakeBibleLoader().call)
        ..openPassage(Passage.verses(VerseRef(jhn, 3, 16)))
        ..next();
      expect((c.book, c.chapter, c.focusStart), (jhn, 4, null));

      c
        ..openPassage(Passage.verses(VerseRef(jhn, 3, 16)))
        ..goTo(jhn, 3);
      expect((c.chapter, c.focusStart), (3, null));

      c
        ..openPassage(Passage.verses(VerseRef(jhn, 3, 16)))
        ..openPassage(Passage.chapter(jhn, 5));
      expect((c.chapter, c.focusStart), (5, null));
    });
  });

  group('ReaderController.clearFocus', () {
    test('removes the mark and stays on the chapter', () {
      final c = ReaderController(loader: FakeBibleLoader().call)
        ..openPassage(
          Passage.verses(VerseRef(jhn, 3, 16), VerseRef(jhn, 3, 18)),
        );
      final request = c.focusRequest;
      var notified = 0;
      c
        ..addListener(() => notified++)
        ..clearFocus();
      expect((c.book, c.chapter), (jhn, 3));
      expect((c.focusStart, c.focusEnd), (null, null));
      // Removing the mark doesn't ask the screen to scroll.
      expect(c.focusRequest, request);
      expect(notified, 1);

      // Nothing to remove: nothing changes.
      c.clearFocus();
      expect(notified, 1);
    });

    test('jumping to the same verse again marks it again', () {
      final c = ReaderController(loader: FakeBibleLoader().call)
        ..openPassage(Passage.verses(VerseRef(jhn, 3, 16)))
        ..clearFocus()
        ..openPassage(Passage.verses(VerseRef(jhn, 3, 16)));
      expect((c.focusStart, c.focusEnd), (16, 16));
    });
  });

  Future<void> pumpView(WidgetTester tester, Widget view) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
    await tester.pumpAndSettle();
  }

  bool onScreen(WidgetTester tester, Finder finder) {
    final rect = tester.getRect(finder);
    final screen =
        Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
    return screen.contains(rect.topLeft) && rect.top >= 0;
  }

  testWidgets('the chapter view scrolls to the verse asked for', (
    tester,
  ) async {
    final verse = find.textContaining('verse 90.', findRichText: true);
    await pumpView(
      tester,
      ChapterView(blocks: layoutChapter(longChapter(120)), footer: 'Test'),
    );
    expect(onScreen(tester, verse), isFalse);

    await pumpView(
      tester,
      ChapterView(
        key: const ValueKey('focused'),
        blocks: layoutChapter(longChapter(120)),
        footer: 'Test',
        focus: (90, 90),
        focusRequest: 1,
      ),
    );
    expect(onScreen(tester, verse), isTrue);
  });

  testWidgets('the split view scrolls to the verse asked for', (tester) async {
    final rows = pairVerses(longChapter(120), longChapter(120));
    final label = find.text('90');
    await pumpView(
      tester,
      CompareView(
        leftTitle: 'A',
        rightTitle: 'B',
        rows: rows,
        footer: 'Test',
        focus: (90, 91),
        focusRequest: 1,
      ),
    );
    expect(onScreen(tester, label), isTrue);
  });

  testWidgets('a search result opens the reader marking that verse', (
    tester,
  ) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        bibleLoader: FakeBibleLoader().call,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reader-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'sixteen',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('John 3:16'));
    await tester.pumpAndSettle();

    expect(find.text('John 3'), findsOneWidget);
    final view = tester.widget<ChapterView>(
      find.byKey(const ValueKey('chapter JHN 3')),
    );
    expect(view.focus, (16, 16));
  });

  testWidgets('a marked row in the split view can be tapped to unmark it', (
    tester,
  ) async {
    var cleared = 0;
    await pumpView(
      tester,
      CompareView(
        leftTitle: 'A',
        rightTitle: 'B',
        rows: pairVerses(longChapter(5), longChapter(5)),
        footer: 'Test',
        focus: (2, 3),
        focusRequest: 1,
        onClearFocus: () => cleared++,
      ),
    );
    // Only marked rows can be tapped.
    expect(find.byKey(const ValueKey('compare-marked-1')), findsNothing);
    expect(find.byKey(const ValueKey('compare-marked-4')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('compare-marked-3')));
    await tester.pump();
    expect(cleared, 1);
  });

  testWidgets('a split view without a way to unmark has no tappable rows', (
    tester,
  ) async {
    await pumpView(
      tester,
      CompareView(
        leftTitle: 'A',
        rightTitle: 'B',
        rows: pairVerses(longChapter(5), longChapter(5)),
        footer: 'Test',
        focus: (2, 2),
        focusRequest: 1,
      ),
    );
    expect(find.byKey(const ValueKey('compare-marked-2')), findsNothing);
  });

  testWidgets('tapping empty space unmarks without moving the chapter', (
    tester,
  ) async {
    (int, int)? focus = (90, 90);
    var request = 1;
    var cleared = 0;
    final verse = find.textContaining('verse 90.', findRichText: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ChapterView(
              blocks: layoutChapter(longChapter(120)),
              footer: 'Test',
              focus: focus,
              focusRequest: request,
              onClearFocus: focus == null
                  ? null
                  : () => setState(() {
                      cleared++;
                      focus = null;
                      request++;
                    }),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(onScreen(tester, verse), isTrue);
    final before = tester.getRect(verse).top;

    // The left margin holds no verse.
    final scroll = tester.getRect(find.byKey(const ValueKey('chapter-scroll')));
    await tester.tapAt(Offset(scroll.left + 4, tester.getCenter(verse).dy));
    // A second tap could still come, so a single tap waits for it.
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();

    expect(cleared, 1);
    expect(tester.widget<ChapterView>(find.byType(ChapterView)).focus, isNull);
    // The chapter stays where it was.
    expect(tester.getRect(verse).top, before);

    // With nothing marked, another tap does nothing.
    await tester.tapAt(Offset(scroll.left + 4, tester.getCenter(verse).dy));
    // A second tap could still come, so a single tap waits for it.
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    expect(cleared, 1);
  });

  testWidgets('tapping a verse does not count as empty space', (tester) async {
    var cleared = 0;
    final tapped = <String>[];
    await pumpView(
      tester,
      ChapterView(
        blocks: layoutChapter(longChapter(5)),
        footer: 'Test',
        focus: (2, 2),
        focusRequest: 1,
        onClearFocus: () => cleared++,
        onVerseTap: tapped.add,
      ),
    );
    final rich = find.textContaining('verse 3.', findRichText: true).first;
    final paragraph = tester.renderObject<RenderParagraph>(rich);
    final boxes = paragraph.getBoxesForSelection(
      const TextSelection(baseOffset: 3, extentOffset: 4),
    );
    await tester.tapAt(
      paragraph.localToGlobal(Offset.zero) + boxes.first.toRect().center,
    );
    // A second tap could still come, so a single tap waits for it.
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    expect(tapped, ['3']);
    expect(cleared, 0);
  });

  testWidgets('tapping empty space in the split view unmarks too', (
    tester,
  ) async {
    var cleared = 0;
    await pumpView(
      tester,
      CompareView(
        leftTitle: 'A',
        rightTitle: 'B',
        rows: pairVerses(longChapter(5), longChapter(5)),
        footer: 'Test',
        focus: (2, 2),
        focusRequest: 1,
        onClearFocus: () => cleared++,
      ),
    );
    final scroll = tester.getRect(find.byKey(const ValueKey('compare-scroll')));
    // Below the chapter's end there is nothing to tap.
    await tester.tapAt(Offset(scroll.center.dx, scroll.bottom - 4));
    // A second tap could still come, so a single tap waits for it.
    await tester.pump(kDoubleTapTimeout);
    await tester.pump();
    expect(cleared, 1);
  });

  group('removing the mark from a verse jumped to', () {
    final gen12 = VerseRef(gen, 1, 2);

    Future<(ReaderController, MemoryAnnotationStore)> start(
      WidgetTester tester,
    ) async {
      final store = MemoryAnnotationStore();
      await tester.pumpWidget(
        FirstDayBibleApp(
          store: MemorySettingsStore(),
          annotationStore: store,
          bibleLoader: FakeBibleLoader().call,
        ),
      );
      await tester.pumpAndSettle();
      final reader = tester.widget<ReaderPage>(find.byType(ReaderPage));
      return (reader.controller, store);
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

    IconButton noHighlight(WidgetTester tester) =>
        tester.widget<IconButton>(find.byKey(const ValueKey('highlight-none')));

    testWidgets('"No highlight" removes the mark', (tester) async {
      final (controller, store) = await start(tester);
      controller.openPassage(Passage.verses(gen12));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChapterView>(find.byKey(const ValueKey('chapter GEN 1')))
            .focus,
        (2, 2),
      );

      await tapVerse(tester, 'Gamma two.');
      expect(find.text('Genesis 1:2'), findsOneWidget);
      expect(noHighlight(tester).onPressed, isNotNull);

      await tester.tap(find.byKey(const ValueKey('highlight-none')));
      await tester.pumpAndSettle();
      expect(controller.focusStart, isNull);
      expect(
        tester
            .widget<ChapterView>(find.byKey(const ValueKey('chapter GEN 1')))
            .focus,
        isNull,
      );
      // Nothing is left to remove, and still on the same chapter.
      expect(noHighlight(tester).onPressed, isNull);
      expect((controller.book, controller.chapter), (gen, 1));
      // Nothing saved was touched.
      expect(store.text, isNull);
    });

    testWidgets('it removes a saved highlight and the mark together', (
      tester,
    ) async {
      final (controller, store) = await start(tester);
      controller.openPassage(Passage.verses(gen12));
      await tester.pumpAndSettle();
      await tapVerse(tester, 'Gamma two.');

      await tester.tap(find.byKey(const ValueKey('highlight-green')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('highlight-none')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 10));

      expect(controller.focusStart, isNull);
      expect(decodeAnnotations(store.text!)[gen12]?.highlight, isNull);
    });

    testWidgets('a verse outside the mark leaves the mark alone', (
      tester,
    ) async {
      final (controller, _) = await start(tester);
      controller.openPassage(Passage.verses(gen12));
      await tester.pumpAndSettle();

      await tapVerse(tester, 'alpha one.');
      expect(find.text('Genesis 1:1'), findsOneWidget);
      expect(noHighlight(tester).onPressed, isNull);
      expect(controller.focusStart, 2);
    });

    testWidgets('tapping empty space removes the mark', (tester) async {
      final (controller, store) = await start(tester);
      controller.openPassage(Passage.verses(gen12));
      await tester.pumpAndSettle();
      expect(controller.focusStart, 2);

      final scroll = tester.getRect(
        find.byKey(const ValueKey('chapter-scroll')),
      );
      await tester.tapAt(Offset(scroll.left + 4, scroll.top + 40));
      // A second tap could still come, so a single tap waits for it.
      await tester.pump(kDoubleTapTimeout);
      await tester.pumpAndSettle();

      expect(controller.focusStart, isNull);
      // No verse actions opened, still on the same chapter, nothing saved.
      expect(find.text('Genesis 1:2'), findsNothing);
      expect((controller.book, controller.chapter), (gen, 1));
      expect(store.text, isNull);
    });

    testWidgets('a saved highlight alone is removed as before', (tester) async {
      final (controller, store) = await start(tester);
      await tapVerse(tester, 'Gamma two.');
      await tester.tap(find.byKey(const ValueKey('highlight-blue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('highlight-none')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 10));
      expect(decodeAnnotations(store.text!)[gen12]?.highlight, isNull);
      expect(controller.focusStart, isNull);
    });
  });
}
