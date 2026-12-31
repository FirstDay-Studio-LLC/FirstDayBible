// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:firstday_bible/src/plans/plan_progress.dart';
import 'package:firstday_bible/src/plans/reading_plan.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_plans.dart';

void main() {
  final plan = ReadingPlan.parse(fakePlanSource);
  late DateTime now;
  late MemorySettingsStore store;
  late PlanProgressStore progress;

  setUp(() {
    now = DateTime(2026, 12, 8, 21, 30);
    store = MemorySettingsStore();
    progress = PlanProgressStore(store, clock: () => now);
  });

  test('calendar mode counts days from the start date', () {
    progress.start(plan, startDate: DateTime(2026, 12, 10));
    final p = progress['test-plan']!;
    expect(p.todayIndex(plan, now), -1);
    expect(p.todayIndex(plan, DateTime(2026, 12, 11)), 1);
    expect(p.todayIndex(plan, DateTime(2027, 3, 1)), 2);
    expect(p.behindDays(plan, DateTime(2026, 12, 12)), [0, 1]);
    expect(p.dateOfDay(2), DateTime.utc(2026, 12, 12));
  });

  test('days between dates ignore daylight saving', () {
    expect(daysBetween(DateTime(2027, 3, 13, 23), DateTime(2027, 3, 15)), 2);
    expect(daysBetween(DateTime(2026, 12, 31), DateTime(2027, 1, 1)), 1);
  });

  test('dates are not tied to the time zone they were made in', () {
    // A local midnight reads as another date once the phone is further west.
    expect(parseDateCode('2026-12-08'), DateTime.utc(2026, 12, 8));
    expect(dateOnly(DateTime(2026, 12, 8, 23, 59)), DateTime.utc(2026, 12, 8));
    progress.start(plan);
    expect(progress[plan.id]!.startDate.isUtc, isTrue);
    progress.jumpTo(plan, 1);
    expect(progress[plan.id]!.startDate, DateTime.utc(2026, 12, 7));
    expect(progress[plan.id]!.dateOfDay(1), DateTime.utc(2026, 12, 8));
  });

  test('catch-up mode picks the first unread day from the position', () {
    progress.start(plan, mode: PlanMode.catchUp);
    progress.setDayDone(plan, 0, true);
    expect(progress['test-plan']!.todayIndex(plan, now), 1);
    progress.jumpTo(plan, 2);
    expect(progress['test-plan']!.todayIndex(plan, now), 2);
    progress.setDayDone(plan, 2, true);
    // Wraps round to the unread day 2.
    expect(progress['test-plan']!.todayIndex(plan, now), 1);
    expect(progress['test-plan']!.behindDays(plan, now), isEmpty);
  });

  test('jump in calendar mode moves the start date', () {
    progress.start(plan);
    progress.jumpTo(plan, 2);
    final p = progress['test-plan']!;
    expect(p.startDate, DateTime.utc(2026, 12, 6));
    expect(p.todayIndex(plan, now), 2);
  });

  test('passages and days are marked, totalled and finished', () {
    progress.start(plan);
    progress.setPassageDone(plan, 0, 0, true);
    var p = progress['test-plan']!;
    expect(p.isDayDone(plan, 0), isFalse);
    expect(p.passagesDone(plan), 1);
    progress.setPassageDone(plan, 0, 1, true);
    progress.setDayDone(plan, 1, true);
    progress.setDayDone(plan, 2, true);
    p = progress['test-plan']!;
    expect(p.daysDone(plan), 3);
    expect(p.isFinished(plan), isTrue);
    progress.setPassageDone(plan, 1, 0, false);
    expect(progress['test-plan']!.daysDone(plan), 2);
    // Out-of-range marks are ignored.
    progress.setPassageDone(plan, 5, 0, true);
    progress.setPassageDone(plan, 0, 9, true);
    expect(progress['test-plan']!.passagesDone(plan), 4);
  });

  test('streak counts days in a row up to today or yesterday', () {
    progress.start(plan);
    expect(progress.streak, 0);
    now = DateTime(2026, 12, 6);
    progress.setPassageDone(plan, 0, 0, true);
    now = DateTime(2026, 12, 7);
    progress.setPassageDone(plan, 0, 1, true);
    expect(progress.streak, 2);
    now = DateTime(2026, 12, 8);
    expect(progress.streak, 2);
    progress.setDayDone(plan, 1, true);
    expect(progress.streak, 3);
    now = DateTime(2026, 12, 10);
    expect(progress.streak, 0);
  });

  test('progress is saved and read back', () {
    progress.start(plan, mode: PlanMode.catchUp);
    progress.setPassageDone(plan, 1, 1, true);
    progress.jumpTo(plan, 1);
    final again = PlanProgressStore(store, clock: () => now);
    final p = again['test-plan']!;
    expect(p.mode, PlanMode.catchUp);
    expect(p.position, 1);
    expect(p.startDate, DateTime.utc(2026, 12, 8));
    expect(p.isPassageDone(1, 1), isTrue);
    expect(again.readingDates, {DateTime.utc(2026, 12, 8)});
  });

  test('reset clears progress, stop and restore', () {
    progress.start(plan, startDate: DateTime(2026, 11, 1));
    progress.setDayDone(plan, 0, true);
    progress.reset('test-plan');
    final p = progress['test-plan']!;
    expect(p.done, isEmpty);
    expect(p.startDate, DateTime.utc(2026, 12, 8));
    progress.stop('test-plan');
    expect(progress.active, isEmpty);
    progress.restore(p);
    expect(progress.isFollowing('test-plan'), isTrue);
  });

  test('no more than the limit of plans can be followed', () {
    for (var i = 0; i < maxActivePlans; i++) {
      final other = ReadingPlan(
        id: 'p$i',
        name: 'P $i',
        description: '',
        days: plan.days,
      );
      expect(progress.start(other), isTrue);
    }
    expect(progress.start(plan), isFalse);
  });

  test('damaged saved values are ignored safely', () {
    for (final bad in [
      'not json',
      '[]',
      jsonEncode({'plans': 'x', 'dates': 3}),
      'x' * (maxProgressLength + 1),
    ]) {
      final s = MemorySettingsStore({SettingKeys.planProgress: bad});
      expect(PlanProgressStore(s).active, isEmpty);
    }
    final s = MemorySettingsStore({
      SettingKeys.planProgress: jsonEncode({
        'plans': [
          {'id': '../evil', 'start': '2026-12-08'},
          {'id': 'ok', 'start': '2026-02-30'},
          {
            'id': 'test-plan',
            'start': '2026-12-01',
            'mode': 'weird',
            'pos': -4,
            'done': {
              '0': [0, 1, 'x', -1, 99],
              'x': [0],
              '5000': [0],
              '1': 'no',
            },
          },
        ],
        'dates': ['2026-12-07', 'bad', 7],
      }),
    });
    final loaded = PlanProgressStore(s, clock: () => now);
    expect(loaded.active.map((p) => p.planId), ['test-plan']);
    final p = loaded['test-plan']!;
    expect(p.mode, PlanMode.calendar);
    expect(p.position, 0);
    expect(p.done, {
      0: {0, 1},
    });
    expect(loaded.streak, 1);
  });
}
