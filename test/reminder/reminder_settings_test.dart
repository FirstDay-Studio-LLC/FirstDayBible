// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/reminder/daily_reminder.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';
import '../settings/settings_page_test.dart' show openSettings;

void main() {
  Future<void> showReminder(WidgetTester tester) async {
    await openSettings(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('reminder-time')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the reminder can be turned on and off in settings', (
    tester,
  ) async {
    final store = MemorySettingsStore();
    final scheduler = MemoryReminderScheduler();
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: store,
        bibleLoader: FakeBibleLoader().call,
        reminderScheduler: scheduler,
      ),
    );
    await tester.pumpAndSettle();
    await showReminder(tester);

    expect(scheduler.scheduled, isNull);
    await tester.tap(find.byKey(const ValueKey('reminder-switch')));
    await tester.pumpAndSettle();
    expect(scheduler.scheduled, defaultReminderTime);
    expect(store.values[SettingKeys.dailyReminder], '07:00');
    expect(find.text('7:00 AM'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reminder-switch')));
    await tester.pumpAndSettle();
    expect(scheduler.scheduled, isNull);
    expect(store.values[SettingKeys.dailyReminder], 'off');
  });

  testWidgets('a refused permission leaves it off and says why', (
    tester,
  ) async {
    final scheduler = MemoryReminderScheduler(allow: false);
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        bibleLoader: FakeBibleLoader().call,
        reminderScheduler: scheduler,
      ),
    );
    await tester.pumpAndSettle();
    await showReminder(tester);

    await tester.tap(find.byKey(const ValueKey('reminder-switch')));
    await tester.pumpAndSettle();
    expect(scheduler.scheduled, isNull);
    expect(find.textContaining('Notifications are turned off'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const ValueKey('reminder-switch')))
          .value,
      isFalse,
    );
  });

  testWidgets('a saved reminder is set up again when the app starts', (
    tester,
  ) async {
    final scheduler = MemoryReminderScheduler();
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore({SettingKeys.dailyReminder: '20:30'}),
        bibleLoader: FakeBibleLoader().call,
        reminderScheduler: scheduler,
      ),
    );
    await tester.pumpAndSettle();
    expect(scheduler.scheduled, const ReminderTime(20, 30));
  });
}
