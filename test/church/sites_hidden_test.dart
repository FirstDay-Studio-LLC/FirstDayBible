// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/church/sites_feature.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../plans/fake_plans.dart';
import '../reader/fake_bible.dart';
import '../study/fake_interlinear.dart';
import '../study/fake_lexicon.dart';

void main() {
  testWidgets('My Church is hidden until FirstDay Sites is live', (
    tester,
  ) async {
    expect(kSitesEnabled, isFalse);
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
        lexiconLoader: fakeLexiconLoader,
        interlinearLoader: fakeInterlinearLoader,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('menu-history')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-church')), findsNothing);
  });

  testWidgets('a link with a church asks nothing while Sites is off', (
    tester,
  ) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
        lexiconLoader: fakeLexiconLoader,
        interlinearLoader: fakeInterlinearLoader,
        initialLink: 'https://firstdaysites.com/bible/GEN.1.1?church=grace',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Connect to church "grace"?'), findsNothing);
  });
}
