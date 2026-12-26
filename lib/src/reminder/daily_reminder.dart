// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../settings/settings_store.dart';

/// Title of the daily reminder notification.
const String reminderTitle = 'Daily Bible reading';

/// Text of the daily reminder notification.
const String reminderBody = "Time for today's reading in FirstDay Bible.";

/// Time of day the reminder is set to when it is first turned on.
const ReminderTime defaultReminderTime = ReminderTime(7, 0);

/// A time of day, in the phone's own time zone.
@immutable
class ReminderTime {
  const ReminderTime(this.hour, this.minute)
    : assert(hour >= 0 && hour < 24),
      assert(minute >= 0 && minute < 60);

  final int hour;
  final int minute;

  /// Saved form, such as "07:30".
  String get code =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// Reads a saved time; anything that isn't a valid "HH:MM" gives null.
  static ReminderTime? parse(Object? text) {
    if (text is! String) return null;
    final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(text);
    if (m == null) return null;
    return ReminderTime(int.parse(m[1]!), int.parse(m[2]!));
  }

  @override
  bool operator ==(Object other) =>
      other is ReminderTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => code;
}

/// Shows the reminder notification on the phone. The app's version uses the
/// phone's own local notifications; tests use a fake. Nothing is sent from a
/// server: the phone shows the reminder by itself.
abstract class ReminderScheduler {
  /// Asks the person to allow notifications if the phone needs that.
  /// Returns false if they said no.
  Future<bool> requestPermission();

  /// Shows the reminder every day at [time], replacing any earlier one.
  Future<void> scheduleDaily(ReminderTime time);

  /// Removes the reminder.
  Future<void> cancel();
}

/// A scheduler that only remembers what it was asked. Used by tests and when
/// the phone's notifications can't be reached.
class MemoryReminderScheduler implements ReminderScheduler {
  MemoryReminderScheduler({this.allow = true});

  /// What [requestPermission] answers.
  bool allow;

  /// The time the reminder is set for, or null when there is none.
  ReminderTime? scheduled;

  /// How many times the reminder was scheduled.
  int scheduleCount = 0;

  @override
  Future<bool> requestPermission() async => allow;

  @override
  Future<void> scheduleDaily(ReminderTime time) async {
    scheduled = time;
    scheduleCount++;
  }

  @override
  Future<void> cancel() async => scheduled = null;
}

/// The daily reading reminder: whether it is on and at what time.
///
/// Saved as "off" or "HH:MM" under [SettingKeys.dailyReminder].
class DailyReminder extends ChangeNotifier {
  DailyReminder(this._store, this._scheduler) {
    final saved = _store.values[SettingKeys.dailyReminder];
    _time = ReminderTime.parse(saved) ?? defaultReminderTime;
    _enabled = ReminderTime.parse(saved) != null;
  }

  final SettingsStore _store;
  final ReminderScheduler _scheduler;
  late bool _enabled;
  late ReminderTime _time;

  /// Whether the reminder is on.
  bool get enabled => _enabled;

  /// When the reminder shows (kept while it is off, for turning it back on).
  ReminderTime get time => _time;

  /// Re-reads the saved reminder from the store (such as after restoring a
  /// backup) and updates the phone's scheduled notification.
  Future<void> reload() async {
    final saved = _store.values[SettingKeys.dailyReminder];
    final parsed = ReminderTime.parse(saved);
    final turnsOn = parsed != null && !_enabled;
    _time = parsed ?? defaultReminderTime;
    _enabled = parsed != null;
    // A reminder that comes on needs the phone's permission, as when it is
    // turned on in the settings; without it, it would only seem to be on.
    if (turnsOn && !await _askPermission()) {
      _enabled = false;
      await _save();
      return;
    }
    notifyListeners();
    await sync();
  }

  /// Sets the reminder up again with the phone, for example after the app
  /// starts. Errors are ignored: the reminder is simply missing until the
  /// next change.
  Future<void> sync() async {
    try {
      if (_enabled) {
        await _scheduler.scheduleDaily(_time);
      } else {
        await _scheduler.cancel();
      }
    } on Object catch (e) {
      debugPrint('Daily reminder could not be set: $e');
    }
  }

  /// Turns the reminder on or off. Turning it on asks for permission to show
  /// notifications; returns false if that was refused (the reminder stays
  /// off).
  Future<bool> setEnabled(bool value) async {
    if (value == _enabled) return true;
    if (value && !await _askPermission()) return false;
    _enabled = value;
    await _save();
    return true;
  }

  Future<bool> _askPermission() async {
    try {
      return await _scheduler.requestPermission();
    } on Object catch (e) {
      debugPrint('Notification permission request failed: $e');
      return false;
    }
  }

  /// Changes the time of the reminder.
  Future<void> setTime(ReminderTime value) async {
    if (value == _time) return;
    _time = value;
    if (_enabled) {
      await _save();
    } else {
      notifyListeners();
    }
  }

  Future<void> _save() async {
    notifyListeners();
    unawaited(
      _store.setString(
        SettingKeys.dailyReminder,
        _enabled ? _time.code : 'off',
      ),
    );
    await sync();
  }
}
