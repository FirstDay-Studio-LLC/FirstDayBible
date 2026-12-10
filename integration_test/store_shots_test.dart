// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

// App Store screenshots: runs the real app (bundled Bibles, plans and
// original-language data) on an iOS simulator and saves a screenshot of each
// screen. Run by tool/ios/store_shots.sh through `flutter drive`, which writes
// the pictures (test_driver/integration_test.dart). Not part of `flutter test`.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App Store screenshots', (tester) async {
    // John 3 in the KJV, kept in memory so nothing on the simulator matters.
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore({
          SettingKeys.translation: 'KJV',
          SettingKeys.book: 'JHN',
          SettingKeys.chapter: 3,
        }),
      ),
    );
    debugPrint('STORE_SHOTS app started');
    await settle(tester);

    Future<void> shot(String name) async {
      await settle(tester);
      debugPrint('STORE_SHOTS taking $name');
      await binding.takeScreenshot(name);
      debugPrint('STORE_SHOTS took $name');
    }

    await shot('1-reader');

    await tester.tap(find.byKey(const ValueKey('passage-button')));
    await shot('2-books');
    await tester.pageBack();
    await settle(tester);

    await tester.tap(find.byKey(const ValueKey('original-button')));
    await shot('3-original');
    await tester.pageBack();
    await settle(tester);

    final menu = find.byKey(const ValueKey('menu-button'));
    if (menu.evaluate().isNotEmpty) {
      await tester.tap(menu);
      await settle(tester);
    }
    await tester.tap(find.byKey(const ValueKey('menu-today')));
    await shot('4-today');
  });
}

/// Waits for loading and animations, without hanging on a spinner.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 20),
  );
}
