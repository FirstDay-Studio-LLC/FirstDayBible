// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_bible.dart';

void main() {
  Future<void> start(
    WidgetTester tester, {
    String book = 'GEN',
    int chapter = 1,
    Map<String, Object> settings = const {},
    BundledBible? compareWith,
  }) async {
    final store = MemorySettingsStore({...settings});
    await ReadingPlace(
      BundledBible.kjv,
      bookByCode(book)!,
      chapter,
      compareWith: compareWith,
    ).save(store);
    await tester.pumpWidget(const SizedBox()); // a fresh app each time
    await tester.pumpWidget(
      FirstDayBibleApp(store: store, bibleLoader: FakeBibleLoader().call),
    );
    await tester.pumpAndSettle();
  }

  final Finder text = find.byKey(const ValueKey('chapter-scroll'));

  testWidgets('swiping left and right changes chapter', (tester) async {
    await start(tester);
    await tester.fling(text, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2'), findsOneWidget);
    await tester.fling(text, const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsOneWidget);
    final reader = tester.widget<ReaderPage>(find.byType(ReaderPage));
    expect(reader.controller.openAtEnd, isFalse);
  });

  testWidgets('swiping can be turned off', (tester) async {
    await start(tester, settings: {SettingKeys.swipeChapters: 0});
    await tester.fling(text, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsOneWidget);
  });

  /// A Bible with chapters long enough to scroll through.
  String longBible(String abbreviation) => [
    '$bibleFileMagic\t$abbreviation\tLong $abbreviation',
    for (final (book, chapters) in [
      ('GEN', [for (var c = 1; c <= 50; c++) c]),
      ('EXO', [1]),
    ]) ...[
      'B\t$book',
      for (final c in chapters) ...[
        'C\t$c',
        for (var v = 1; v <= 40; v++) 'V\t$v\t$book $c:$v words.',
      ],
    ],
  ].join('\n');

  Future<MemorySettingsStore> startLong(
    WidgetTester tester, {
    String book = 'GEN',
    int chapter = 1,
    Map<String, Object> settings = const {},
  }) async {
    final store = MemorySettingsStore({...settings});
    await ReadingPlace(
      BundledBible.kjv,
      bookByCode(book)!,
      chapter,
    ).save(store);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: store,
        bibleLoader: (bible) =>
            Future.value(BibleText.parse(longBible(bible.abbreviation))),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  /// Scrolls the text in short drags, as a reader would, until [title]
  /// shows in the top bar; fails if it never does.
  Future<void> scrollTo(
    WidgetTester tester,
    String title, {
    bool up = false,
  }) async {
    for (var i = 0; i < 20 && find.text(title).evaluate().isEmpty; i++) {
      await tester.drag(text, Offset(0, up ? 150 : -150));
      await tester.pumpAndSettle();
    }
    expect(find.text(title), findsOneWidget);
  }

  testWidgets('the text runs on into the next and previous chapters', (
    tester,
  ) async {
    final store = await startLong(tester);
    expect(find.text('Genesis 1'), findsOneWidget);
    // Down past the end of chapter 1: still scrolling, now in chapter 2.
    await scrollTo(tester, 'Genesis 2');
    expect(find.textContaining('GEN 2:'), findsWidgets);
    expect(store.values[SettingKeys.chapter], 2);
    // Back up into chapter 1.
    await scrollTo(tester, 'Genesis 1', up: true);
    expect(find.textContaining('GEN 1:40'), findsOneWidget);
    // Above the chapter it opened at, the one before is there too.
    await startLong(tester, chapter: 2);
    expect(find.textContaining('GEN 1:'), findsNothing);
    await scrollTo(tester, 'Genesis 1', up: true);
    expect(find.textContaining('GEN 1:40'), findsOneWidget);
  });

  testWidgets('the text runs on into the next book', (tester) async {
    await startLong(tester, chapter: 50);
    expect(find.text('Genesis 50'), findsOneWidget);
    await scrollTo(tester, 'Exodus 1');
    expect(find.text('Exodus'), findsOneWidget); // the book's heading
    await scrollTo(tester, 'Genesis 50', up: true);
  });

  testWidgets('swiping still changes chapter in the long text', (tester) async {
    await startLong(tester);
    await tester.fling(text, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2'), findsOneWidget);
    // It opens at the top of chapter 2.
    expect(find.textContaining('GEN 2:1 '), findsOneWidget);
    expect(find.textContaining('GEN 1:'), findsNothing);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('pulling past the ends of split view changes chapter on '
        '${platform.name}', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      final split = find.byKey(const ValueKey('compare-scroll'));
      try {
        await start(tester, compareWith: BundledBible.asv);
        // Pull up past the end: the next chapter.
        await tester.drag(split, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(find.text('Genesis 2'), findsOneWidget);
        // Pull down past the top: back to the previous one.
        await tester.drag(split, const Offset(0, 300));
        await tester.pumpAndSettle();
        expect(find.text('Genesis 1'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('a short pull does not change chapter', (tester) async {
    await start(tester, compareWith: BundledBible.asv);
    await tester.drag(
      find.byKey(const ValueKey('compare-scroll')),
      const Offset(0, -30),
    );
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsOneWidget);
  });
}
