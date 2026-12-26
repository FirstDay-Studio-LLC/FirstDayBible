// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/reminder/daily_reminder.dart';
import 'package:firstday_bible/src/reminder/device_reminder_scheduler.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  group('ReminderTime', () {
    test('reads and writes HH:MM', () {
      expect(ReminderTime.parse('07:30'), const ReminderTime(7, 30));
      expect(ReminderTime.parse('23:59')!.code, '23:59');
      expect(const ReminderTime(6, 5).code, '06:05');
    });

    test('refuses anything else', () {
      for (final bad in [null, 'off', '24:00', '7:30', '07:60', 730, '']) {
        expect(ReminderTime.parse(bad), isNull, reason: '$bad');
      }
    });
  });

  group('DailyReminder', () {
    test('is off by default at 7:00', () {
      final reminder = DailyReminder(
        MemorySettingsStore(),
        MemoryReminderScheduler(),
      );
      expect(reminder.enabled, isFalse);
      expect(reminder.time, defaultReminderTime);
    });

    test('turning on asks permission, schedules and saves', () async {
      final store = MemorySettingsStore();
      final scheduler = MemoryReminderScheduler();
      final reminder = DailyReminder(store, scheduler);
      expect(await reminder.setEnabled(true), isTrue);
      expect(reminder.enabled, isTrue);
      expect(scheduler.scheduled, defaultReminderTime);
      expect(store.values[SettingKeys.dailyReminder], '07:00');

      await reminder.setTime(const ReminderTime(21, 15));
      expect(scheduler.scheduled, const ReminderTime(21, 15));
      expect(store.values[SettingKeys.dailyReminder], '21:15');

      await reminder.setEnabled(false);
      expect(scheduler.scheduled, isNull);
      expect(store.values[SettingKeys.dailyReminder], 'off');
    });

    test('a restored reminder is off without permission', () async {
      final store = MemorySettingsStore();
      final scheduler = MemoryReminderScheduler(allow: false);
      final reminder = DailyReminder(store, scheduler);
      await store.setString(SettingKeys.dailyReminder, '06:30');
      await reminder.reload();
      expect(reminder.enabled, isFalse);
      expect(scheduler.scheduled, isNull);
      expect(store.values[SettingKeys.dailyReminder], 'off');

      scheduler.allow = true;
      await store.setString(SettingKeys.dailyReminder, '06:30');
      await reminder.reload();
      expect(reminder.enabled, isTrue);
      expect(scheduler.scheduled, const ReminderTime(6, 30));
    });

    test('stays off when permission is refused', () async {
      final store = MemorySettingsStore();
      final scheduler = MemoryReminderScheduler(allow: false);
      final reminder = DailyReminder(store, scheduler);
      expect(await reminder.setEnabled(true), isFalse);
      expect(reminder.enabled, isFalse);
      expect(scheduler.scheduled, isNull);
      expect(store.values.containsKey(SettingKeys.dailyReminder), isFalse);
    });

    test('changing the time while off does not schedule', () async {
      final scheduler = MemoryReminderScheduler();
      final reminder = DailyReminder(MemorySettingsStore(), scheduler);
      await reminder.setTime(const ReminderTime(6, 0));
      expect(reminder.time, const ReminderTime(6, 0));
      expect(scheduler.scheduleCount, 0);
    });

    test('a saved reminder is set up again on sync', () async {
      final store = MemorySettingsStore({SettingKeys.dailyReminder: '05:45'});
      final scheduler = MemoryReminderScheduler();
      final reminder = DailyReminder(store, scheduler);
      expect(reminder.enabled, isTrue);
      await reminder.sync();
      expect(scheduler.scheduled, const ReminderTime(5, 45));
    });

    test('a damaged saved value means off', () {
      final store = MemorySettingsStore({SettingKeys.dailyReminder: '99:99'});
      final reminder = DailyReminder(store, MemoryReminderScheduler());
      expect(reminder.enabled, isFalse);
      expect(reminder.time, defaultReminderTime);
    });

    test('scheduler errors do not escape', () async {
      final reminder = DailyReminder(
        MemorySettingsStore({SettingKeys.dailyReminder: '08:00'}),
        _BrokenScheduler(),
      );
      await reminder.sync();
      expect(await reminder.setEnabled(false), isTrue);
    });
  });

  group('nextOccurrence', () {
    setUpAll(tz_data.initializeTimeZones);

    test('later today or tomorrow', () {
      final chicago = tz.getLocation('America/Chicago');
      final now = tz.TZDateTime(chicago, 2026, 12, 8, 6, 30);
      expect(
        nextOccurrence(now, const ReminderTime(7, 0)),
        tz.TZDateTime(chicago, 2026, 12, 8, 7, 0),
      );
      expect(
        nextOccurrence(now, const ReminderTime(6, 30)),
        tz.TZDateTime(chicago, 2026, 12, 9, 6, 30),
      );
    });

    test('rolls over the end of a month and a year', () {
      final utc = tz.getLocation('UTC');
      final now = tz.TZDateTime(utc, 2026, 12, 31, 22, 0);
      expect(
        nextOccurrence(now, const ReminderTime(7, 0)),
        tz.TZDateTime(utc, 2027, 1, 1, 7, 0),
      );
    });
  });
}

class _BrokenScheduler implements ReminderScheduler {
  @override
  Future<bool> requestPermission() async => throw StateError('no');

  @override
  Future<void> scheduleDaily(ReminderTime time) async => throw StateError('no');

  @override
  Future<void> cancel() async => throw StateError('no');
}
