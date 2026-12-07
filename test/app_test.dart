// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/home_page.dart';
import 'package:firstday_bible/src/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('app starts on the Read section', (tester) async {
    await tester.pumpWidget(const FirstDayBibleApp());

    expect(find.text(appTitle), findsOneWidget);
    expect(find.text('Read is coming soon.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('navigation bar switches sections', (tester) async {
    await tester.pumpWidget(const FirstDayBibleApp());

    for (final section in HomeSection.values) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(section.label),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('${section.label} is coming soon.'), findsOneWidget);
    }
  });

  testWidgets('dark theme mode uses a dark colour scheme', (tester) async {
    await tester.pumpWidget(const FirstDayBibleApp(themeMode: ThemeMode.dark));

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
