// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/home_page.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'reader/fake_bible.dart';

Widget testApp({SettingsStore? store}) => FirstDayBibleApp(
  store: store ?? MemorySettingsStore(),
  bibleLoader: FakeBibleLoader().call,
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

    for (final section in [HomeSection.today, HomeSection.study]) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(section.label),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('${section.label} is coming soon.'), findsOneWidget);
    }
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
}
