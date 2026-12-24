// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/home_page.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'plans/fake_plans.dart';
import 'reader/fake_bible.dart';
import 'study/fake_interlinear.dart';
import 'study/fake_lexicon.dart';

Widget testApp({SettingsStore? store}) => FirstDayBibleApp(
  store: store ?? MemorySettingsStore(),
  bibleLoader: FakeBibleLoader().call,
  planLoader: fakePlanLoader,
  lexiconLoader: fakeLexiconLoader,
  interlinearLoader: fakeInterlinearLoader,
);

/// Opens the split view choices from the reader's overflow menu.
Future<void> openCompare(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('reader-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('compare-menu')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('app starts on the Read section at Genesis 1', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    expect(find.byType(ReaderPage), findsOneWidget);
    expect(find.text('Genesis 1'), findsOneWidget);
    expect(find.text('First heading'), findsOneWidget);
    expect(find.textContaining('KJV alpha one.'), findsOneWidget);
    expect(find.text('King James Version'), findsWidgets);
    // Read, Search, Today and Study along the bottom.
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('the side menu opens daily reading and study tools', (
    tester,
  ) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('menu-button')));
    await tester.pumpAndSettle();
    expect(find.text('FirstDay Bible'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('menu-today')));
    await tester.pumpAndSettle();
    expect(find.text('Reading plans'), findsOneWidget);
    expect(find.text('Test plan'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('study-button')));
    await tester.pumpAndSettle();
    expect(find.text('Greek and Hebrew words'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsOneWidget);
  });

  testWidgets('history lists chapters read and opens one', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.fling(
      find.byKey(const ValueKey('chapter-scroll')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('menu-history')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-history')));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2'), findsOneWidget);
    await tester.tap(find.text('Genesis 2'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(find.text('Genesis 2'), findsOneWidget);
  });

  testWidgets('every book fits on a phone screen without scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('passage-button')));
    await tester.pumpAndSettle();
    final screen = tester.getRect(find.byType(ReaderPage));
    for (final code in ['GEN', 'MAL', 'REV']) {
      final tile = tester.getRect(find.byKey(ValueKey('book-$code')));
      expect(
        screen.contains(tile.bottomRight - const Offset(1, 1)),
        isTrue,
        reason: '$code is on screen',
      );
    }
  });

  testWidgets('picker opens a book and chapter', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('passage-button')));
    await tester.pumpAndSettle();
    expect(find.text('Choose a book'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('book-JHN')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();

    expect(find.text('John 3'), findsOneWidget);
    expect(find.textContaining('John three sixteen.'), findsOneWidget);
  });

  testWidgets('with the setting on, the picker also asks for a verse', (
    tester,
  ) async {
    final store = MemorySettingsStore({SettingKeys.pickVerse: 1});
    await tester.pumpWidget(testApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('passage-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('book-GEN')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsWidgets);
    expect(find.byKey(const ValueKey('verse-grid')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('verse-2')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('verse-grid')), findsNothing);
    final reader = tester.widget<ReaderPage>(find.byType(ReaderPage));
    expect(reader.controller.focusStart, 2);
  });

  testWidgets('a one-chapter book opens straight away', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('passage-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('book-JUD')));
    await tester.pumpAndSettle();

    expect(find.text('Jude 1'), findsOneWidget);
    expect(find.textContaining('Jude one.'), findsOneWidget);
  });

  testWidgets('next chapter and translation menu work', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tester.fling(
      find.byKey(const ValueKey('chapter-scroll')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2'), findsOneWidget);
    expect(find.textContaining('Genesis two one.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('translation-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bibles-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bible-ASV')));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2'), findsOneWidget);
    expect(find.text('American Standard Version (1901)'), findsWidgets);

    // The Recent tab lists the last one read first.
    await tester.tap(find.byKey(const ValueKey('translation-menu')));
    await tester.pumpAndSettle();
    final web = tester.getTopLeft(find.byKey(const ValueKey('bible-ASV')));
    final kjv = tester.getTopLeft(find.byKey(const ValueKey('bible-KJV')));
    expect(web.dy, lessThan(kjv.dy));
  });

  testWidgets('split view shows two translations verse by verse', (
    tester,
  ) async {
    final store = MemorySettingsStore();
    await tester.pumpWidget(testApp(store: store));
    await tester.pumpAndSettle();

    await openCompare(tester);
    expect(find.text('Compare with KJV'), findsNothing);
    await tester.tap(find.text('Compare with ASV'));
    await tester.pumpAndSettle();

    expect(find.byType(CompareView), findsOneWidget);
    expect(find.text('KJV alpha one. '), findsOneWidget);
    expect(find.text('ASV alpha one. '), findsOneWidget);
    expect(find.text('Beta two. Gamma two. '), findsNWidgets(2));
    expect(find.text('First heading'), findsNothing);
    expect(store.values[SettingKeys.compareWith], 'ASV');

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2'), findsOneWidget);
    expect(find.text('Genesis two one. '), findsNWidgets(2));

    await openCompare(tester);
    await tester.tap(find.text('One translation'));
    await tester.pumpAndSettle();
    expect(find.byType(CompareView), findsNothing);
    expect(find.byType(ChapterView), findsWidgets);
    expect(store.values[SettingKeys.compareWith], '');
  });

  testWidgets('the interlinear button opens Hebrew or Greek', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reader-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('original-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('· Hebrew'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      testApp(
        store: MemorySettingsStore({
          SettingKeys.book: 'JHN',
          SettingKeys.chapter: 3,
        }),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('John 3'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reader-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('original-button')));
    await tester.pumpAndSettle();
    expect(find.text('John 3 · Greek'), findsOneWidget);
    expect(find.text('God-test'), findsOneWidget);
  });

  testWidgets('dark theme mode uses a dark colour scheme', (tester) async {
    await tester.pumpWidget(
      testApp(store: MemorySettingsStore({SettingKeys.themeMode: 'dark'})),
    );

    final context = tester.element(find.byType(HomePage));
    expect(Theme.of(context).colorScheme.brightness, Brightness.dark);
  });

  test('buildTheme follows brightness and accent', () {
    final light = buildTheme(brightness: Brightness.light);
    final dark = buildTheme(
      brightness: Brightness.dark,
      accent: const Color(0xFF8C2E2E),
    );

    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(light.colorScheme.primary, isNot(dark.colorScheme.primary));
  });

  testWidgets('a dictionary word lists its verses and opens one', (
    tester,
  ) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('lexicon-query')),
      'G2316',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('lexicon-G2316')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('find-verses')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('strong-results')), findsOneWidget);
    expect(find.text('John 3:16'), findsOneWidget);

    await tester.tap(find.text('John 3:16'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(find.text('John 3'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });
}
