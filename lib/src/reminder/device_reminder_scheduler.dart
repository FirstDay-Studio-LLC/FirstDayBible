// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'daily_reminder.dart';

/// Shows the daily reminder with the phone's own local notifications.
///
/// No server or push service is involved. On Android the reminder is
/// "inexact" (the phone may show it a few minutes late to save battery), so
/// the app needs no exact-alarm permission.
class DeviceReminderScheduler implements ReminderScheduler {
  static const int _id = 1;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _init() => _ready ??= _initOnce();

  Future<void> _initOnce() async {
    try {
      await _setUp();
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  Future<void> _setUp() async {
    tz_data.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          // Permission is asked for only when the reminder is turned on.
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
    );
  }

  /// Asked each time, because the phone may have travelled since.
  Future<void> _useLocalZone() async {
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } on Object catch (e) {
      // Unknown zone: the timezone package falls back to UTC.
      debugPrint('Local time zone not found: $e');
    }
  }

  @override
  Future<bool> requestPermission() async {
    await _init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    return false;
  }

  @override
  Future<void> scheduleDaily(ReminderTime time) async {
    await _init();
    await _useLocalZone();
    await _plugin.cancel(id: _id);
    await _plugin.zonedSchedule(
      id: _id,
      title: reminderTitle,
      body: reminderBody,
      scheduledDate: nextOccurrence(tz.TZDateTime.now(tz.local), time),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_reading',
          'Daily reading reminder',
          channelDescription: 'A reminder each day to read your plan.',
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  @override
  Future<void> cancel() async {
    await _init();
    await _plugin.cancel(id: _id);
  }
}

/// The next time after [now] that the clock shows [time], on the same day
/// or the next one.
tz.TZDateTime nextOccurrence(tz.TZDateTime now, ReminderTime time) {
  var next = tz.TZDateTime(
    now.location,
    now.year,
    now.month,
    now.day,
    time.hour,
    time.minute,
  );
  if (!next.isAfter(now)) {
    next = tz.TZDateTime(
      now.location,
      now.year,
      now.month,
      now.day + 1,
      time.hour,
      time.minute,
    );
  }
  return next;
}
