// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('the absolute black background is only for dark mode', () {
    final black = buildTheme(brightness: Brightness.dark, black: true);
    expect(black.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(black.appBarTheme.backgroundColor, const Color(0xFF000000));
    expect(black.navigationBarTheme.backgroundColor, const Color(0xFF000000));
    // Menus and sheets still stand out from the page.
    expect(black.colorScheme.surfaceContainerLow, isNot(Colors.black));

    expect(
      buildTheme(brightness: Brightness.dark).scaffoldBackgroundColor,
      isNot(Colors.black),
    );
    expect(
      buildTheme(
        brightness: Brightness.light,
        black: true,
      ).scaffoldBackgroundColor,
      buildTheme(brightness: Brightness.light).scaffoldBackgroundColor,
    );
  });

  testWidgets('the top bar keeps its colour when text scrolls under it', (
    tester,
  ) async {
    final theme = buildTheme(brightness: Brightness.dark);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          appBar: AppBar(title: const Text('Genesis 1')),
          body: ListView(
            children: [
              for (var i = 0; i < 100; i++) ListTile(title: Text('Verse $i')),
            ],
          ),
        ),
      ),
    );
    Color barColour() => tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(AppBar),
                matching: find.byType(Material),
              )
              .first,
        )
        .color!;
    final before = barColour();
    final elevationBefore = tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(AppBar),
                matching: find.byType(Material),
              )
              .first,
        )
        .elevation;
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(barColour(), before);
    expect(before, theme.colorScheme.surface);
    final after = tester.widget<Material>(
      find
          .descendant(of: find.byType(AppBar), matching: find.byType(Material))
          .first,
    );
    expect(after.elevation, elevationBefore);
    expect(after.surfaceTintColor, Colors.transparent);
  });
}
