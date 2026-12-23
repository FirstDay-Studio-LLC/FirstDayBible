// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

// App Store screenshots: runs the real app (bundled Bibles, plans and
// original-language data) on an iOS simulator and opens each screen in turn.
// tool/ios/store_shots.sh builds this file as the app, launches it on each
// simulator, and takes the picture (`simctl io screenshot`) whenever a
// "STORE_SHOTS ready <name>" line appears in the simulator's log, then tells
// the app to go on by writing <app tmp>/<name>.taken; "STORE_SHOTS done" ends it. No
// `flutter drive`: it never found the app's VM service on the iOS 26.5
// simulators of GitHub's Macs. Not part of `flutter test`.

import 'dart:io';

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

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
    // ignore: avoid_print
    print('STORE_SHOTS started');
    await settle(tester);

    // Holds the screen still until the script has taken its picture: it
    // writes <app tmp>/<name>.taken (at most 2 minutes per screen).
    Future<void> shot(String name) async {
      await settle(tester);
      // ignore: avoid_print
      print('STORE_SHOTS ready $name');
      final taken = File('${Directory.systemTemp.path}/$name.taken');
      await tester.runAsync(() async {
        for (var i = 0; i < 240 && !taken.existsSync(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      });
    }

    await shot('1-reader');

    await tester.tap(find.byKey(const ValueKey('passage-button')));
    await shot('2-books');
    // the book chooser is a sheet, not a page with a back button
    Navigator.of(tester.element(find.byKey(const ValueKey('book-grid')))).pop();
    await settle(tester);

    // a button of its own on iPad, in the menu on iPhone
    final original = find.byKey(const ValueKey('original-button'));
    if (original.evaluate().isEmpty) {
      await tester.tap(find.byKey(const ValueKey('reader-more')));
      await settle(tester);
    }
    await tester.tap(original);
    await settle(tester);
    // the words are a free download: a picture of the Download button says nothing about the feature
    final download = find.byKey(const ValueKey('download-study-data'));
    for (var tries = 0; tries < 3 && download.evaluate().isNotEmpty; tries++) {
      await tester.tap(download);
      await tester.pump();
      for (var i = 0; i < 120 && download.evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
        if (find.textContaining('Could not download').evaluate().isNotEmpty) {
          break;
        }
      }
    }
    // never take a picture of a failed download
    expect(download, findsNothing);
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
    // ignore: avoid_print
    print('STORE_SHOTS done');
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
