// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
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
  }) async {
    final store = MemorySettingsStore({...settings});
    await ReadingPlace(
      BundledBible.kjv,
      bookByCode(book)!,
      chapter,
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

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('pulling past the ends changes chapter on ${platform.name}', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await start(tester);
        // Pull up past the end: the next chapter.
        await tester.drag(text, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(find.text('Genesis 2'), findsOneWidget);
        // Pull down past the top: back to the previous one.
        await tester.drag(text, const Offset(0, 300));
        await tester.pumpAndSettle();
        expect(find.text('Genesis 1'), findsOneWidget);
        // Across a book boundary, both ways.
        await start(tester, chapter: 50);
        expect(find.text('Genesis 50'), findsOneWidget);
        await tester.drag(text, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(find.text('Exodus 1'), findsOneWidget);
        await tester.drag(text, const Offset(0, 300));
        await tester.pumpAndSettle();
        expect(find.text('Genesis 50'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('a short pull does not change chapter', (tester) async {
    await start(tester);
    await tester.drag(text, const Offset(0, -30));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsOneWidget);
  });
}
