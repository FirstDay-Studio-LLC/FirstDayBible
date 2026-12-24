// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/reader/reading_style.dart';
import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/settings/text_options.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('is read back as saved, and damage is ignored', () {
    const style = ReadingStyle(
      spacing: 2.1,
      serif: true,
      justify: true,
      margin: TextMargin.wide,
      verseNumbers: false,
      headings: false,
      versePerLine: true,
      notes: false,
    );
    expect(ReadingStyle.decode(style.encode()), style);
    for (final bad in [null, 3, '{', '[]', '{"margin":4,"spacing":"x"}']) {
      expect(ReadingStyle.decode(bad), const ReadingStyle());
    }
    expect(
      ReadingStyle.decode('{"spacing":900}').spacing,
      ReadingStyle.maxSpacing,
    );
  });

  testWidgets('the sheet changes the settings and can go back', (tester) async {
    final settings = AppSettings(MemorySettingsStore());
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TextOptions(settings: settings)),
      ),
    );
    Future<void> tap(String key) async {
      final finder = find.byKey(ValueKey(key));
      await tester.scrollUntilVisible(
        finder,
        key.endsWith('reset') ? -120 : 120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap('options-lines');
    expect(settings.readingStyle.versePerLine, isTrue);
    await tap('text-options-reset');
    expect(settings.readingStyle, const ReadingStyle());
  });
}
