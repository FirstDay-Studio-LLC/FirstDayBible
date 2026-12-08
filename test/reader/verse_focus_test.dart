// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/reader/chapter_layout.dart';
import 'package:firstday_bible/src/reader/compare_layout.dart';
import 'package:firstday_bible/src/reader/reader_controller.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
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
    final view = tester.widget<ChapterView>(find.byType(ChapterView));
    expect(view.focus, (16, 16));
  });
}
