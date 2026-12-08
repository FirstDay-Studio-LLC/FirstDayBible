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

void main() {
  testWidgets('app starts on the Read section at Genesis 1', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    expect(find.byType(ReaderPage), findsOneWidget);
    expect(find.text('Genesis 1'), findsOneWidget);
    expect(find.text('First heading'), findsOneWidget);
    expect(find.textContaining('BSB alpha one.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('navigation bar switches sections and back to Read', (
    tester,
  ) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(HomeSection.today.label),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reading plans'), findsOneWidget);
    expect(find.text('Test plan'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(HomeSection.study.label),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Greek and Hebrew words'), findsOneWidget);
    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsOneWidget);
  });

  testWidgets('picker opens a book and chapter', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('passage-button')));
    await tester.pumpAndSettle();
    expect(find.text('Choose a book'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('John'), 300);
    await tester.tap(find.text('John'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();

    expect(find.text('John 3'), findsOneWidget);
    expect(find.textContaining('John three sixteen.'), findsOneWidget);
  });

  testWidgets('a one-chapter book opens straight away', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('passage-button')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Jude'), 300);
    await tester.tap(find.text('Jude'));
    await tester.pumpAndSettle();

    expect(find.text('Jude 1'), findsOneWidget);
    expect(find.textContaining('Jude one.'), findsOneWidget);
  });

  testWidgets('next chapter and translation menu work', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2'), findsOneWidget);
    expect(find.textContaining('Genesis two one.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('translation-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KJV: King James Version'));
    await tester.pumpAndSettle();
    expect(find.text('KJV'), findsOneWidget);
    expect(find.text('Genesis 2'), findsOneWidget);
    expect(find.text('King James Version'), findsOneWidget);
  });

  testWidgets('split view shows two translations verse by verse', (
    tester,
  ) async {
    final store = MemorySettingsStore();
    await tester.pumpWidget(testApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('compare-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Compare with BSB'), findsNothing);
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<int>, 'Compare with WEB'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CompareView), findsOneWidget);
    expect(find.text('BSB alpha one. '), findsOneWidget);
    expect(find.text('WEB alpha one. '), findsOneWidget);
    expect(find.text('Beta two. Gamma two. '), findsNWidgets(2));
    expect(find.text('First heading'), findsNothing);
    expect(store.values[SettingKeys.compareWith], 'WEB');

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 2'), findsOneWidget);
    expect(find.text('Genesis two one. '), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('compare-menu')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<int>, 'One translation'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompareView), findsNothing);
    expect(find.byType(ChapterView), findsOneWidget);
    expect(store.values[SettingKeys.compareWith], '');
  });

  testWidgets('the interlinear button opens Hebrew or Greek', (tester) async {
    await tester.pumpWidget(testApp());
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
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(HomeSection.study.label),
      ),
    );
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
