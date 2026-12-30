// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../bible/reference.dart';
import '../settings/settings_store.dart';
import 'reading_plan.dart';

/// Most plans that can be followed at the same time.
const int maxActivePlans = 10;

/// Longest saved progress value read, in characters. A bigger value is
/// treated as damaged and ignored.
const int maxProgressLength = 512 * 1024;

/// Most reading dates kept for the streak (a little over five years).
const int maxReadingDates = 2000;

final RegExp _planId = RegExp(r'^[a-z0-9][a-z0-9-]{0,39}$');

/// How a plan decides which day is "today".
enum PlanMode {
  /// Day 1 is the start date, day 2 the next date, and so on. Missed days
  /// are listed as behind.
  calendar('calendar', 'Follow the calendar'),

  /// Today is the first day not yet read, so nothing is ever behind.
  catchUp('catch-up', 'Pick up where I left off');

  const PlanMode(this.code, this.label);

  final String code;
  final String label;

  static PlanMode fromCode(Object? code) => PlanMode.values.firstWhere(
    (m) => m.code == code,
    orElse: () => PlanMode.calendar,
  );
}

/// The calendar date of [time] as [time] shows it, with no time of day. Kept
/// in UTC so that it stays the same date when the phone changes time zone.
DateTime dateOnly(DateTime time) =>
    DateTime.utc(time.year, time.month, time.day);

/// Whole days from [from] to [to], ignoring time of day and daylight saving.
int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// `2026-12-08` form of a date.
String dateCode(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

final RegExp _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// Reads a [dateCode], or returns null if [text] isn't a real date.
DateTime? parseDateCode(Object? text) {
  if (text is! String) return null;
  final m = _date.firstMatch(text);
  if (m == null) return null;
  final date = DateTime.utc(
    int.parse(m[1]!),
    int.parse(m[2]!),
    int.parse(m[3]!),
  );
  return dateCode(date) == text ? date : null;
}

/// How far the reader has got in one plan they follow.
@immutable
class PlanProgress {
  PlanProgress({
    required this.planId,
    required DateTime startDate,
    this.mode = PlanMode.calendar,
    this.position = 0,
    Map<int, Set<int>> done = const {},
  }) : startDate = dateOnly(startDate),
       done = Map.unmodifiable({
         for (final e in done.entries)
           if (e.value.isNotEmpty) e.key: Set<int>.unmodifiable(e.value),
       });

  final String planId;

  /// Day 1 of the plan, in calendar mode.
  final DateTime startDate;

  final PlanMode mode;

  /// In catch-up mode, the day (0-based) to start looking for the first
  /// unread day; set by "jump to day".
  final int position;

  /// For each day (0-based), the passages (0-based) marked read.
  final Map<int, Set<int>> done;

  PlanProgress copyWith({
    DateTime? startDate,
    PlanMode? mode,
    int? position,
    Map<int, Set<int>>? done,
  }) => PlanProgress(
    planId: planId,
    startDate: startDate ?? this.startDate,
    mode: mode ?? this.mode,
    position: position ?? this.position,
    done: done ?? this.done,
  );

  bool isPassageDone(int day, int passage) =>
      done[day]?.contains(passage) ?? false;

  /// Whether every passage of [day] is read.
  bool isDayDone(ReadingPlan plan, int day) {
    final marks = done[day];
    if (marks == null || day < 0 || day >= plan.length) return false;
    for (var p = 0; p < plan.days[day].length; p++) {
      if (!marks.contains(p)) return false;
    }
    return true;
  }

  /// Number of days with every passage read.
  int daysDone(ReadingPlan plan) {
    var count = 0;
    for (final day in done.keys) {
      if (isDayDone(plan, day)) count++;
    }
    return count;
  }

  /// Number of passages read, out of every passage in the plan.
  int passagesDone(ReadingPlan plan) {
    var count = 0;
    for (final e in done.entries) {
      if (e.key < 0 || e.key >= plan.length) continue;
      final length = plan.days[e.key].length;
      count += e.value.where((p) => p >= 0 && p < length).length;
    }
    return count;
  }

  bool isFinished(ReadingPlan plan) => daysDone(plan) == plan.length;

  /// The day (0-based) to read on [now]. In calendar mode it is -1 before
  /// the start date and stays on the last day after the plan's end.
  int todayIndex(ReadingPlan plan, DateTime now) {
    switch (mode) {
      case PlanMode.calendar:
        final day = daysBetween(startDate, now);
        if (day < 0) return -1;
        return day < plan.length ? day : plan.length - 1;
      case PlanMode.catchUp:
        final from = position.clamp(0, plan.length - 1);
        for (var d = from; d < plan.length; d++) {
          if (!isDayDone(plan, d)) return d;
        }
        for (var d = 0; d < from; d++) {
          if (!isDayDone(plan, d)) return d;
        }
        return plan.length - 1;
    }
  }

  /// Days before today that are not fully read (calendar mode only).
  List<int> behindDays(ReadingPlan plan, DateTime now) {
    if (mode != PlanMode.calendar) return const [];
    final today = daysBetween(startDate, now);
    final end = today < plan.length ? today : plan.length;
    return [
      for (var d = 0; d < end; d++)
        if (!isDayDone(plan, d)) d,
    ];
  }

  /// The date planned for [day] in calendar mode.
  DateTime dateOfDay(int day) =>
      DateTime.utc(startDate.year, startDate.month, startDate.day + day);

  Map<String, Object> toJson() => {
    'id': planId,
    'start': dateCode(startDate),
    'mode': mode.code,
    if (position != 0) 'pos': position,
    'done': {
      for (final e in done.entries) '${e.key}': (e.value.toList()..sort()),
    },
  };

  /// Reads a saved entry, or returns null if [json] isn't a valid one.
  /// Marks outside the largest possible plan are dropped.
  static PlanProgress? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final start = parseDateCode(json['start']);
    if (id is! String || !_planId.hasMatch(id) || start == null) return null;
    final pos = json['pos'];
    final done = <int, Set<int>>{};
    final savedDone = json['done'];
    if (savedDone is Map<String, Object?>) {
      for (final e in savedDone.entries) {
        final day = int.tryParse(e.key);
        final list = e.value;
        if (day == null || day < 0 || day >= maxPlanDays) continue;
        if (list is! List<Object?>) continue;
        final marks = {
          for (final p in list)
            if (p is int && p >= 0 && p < maxReadingsPerDay) p,
        };
        if (marks.isNotEmpty) done[day] = marks;
      }
    }
    return PlanProgress(
      planId: id,
      startDate: start,
      mode: PlanMode.fromCode(json['mode']),
      position: pos is int && pos >= 0 && pos < maxPlanDays ? pos : 0,
      done: done,
    );
  }
}

/// The plans the reader follows and the dates they read on. Saved with the
/// settings after every change.
class PlanProgressStore extends ChangeNotifier {
  /// Reads the saved progress from [store]. A damaged value starts empty,
  /// and damaged entries are skipped.
  PlanProgressStore(this._store, {DateTime Function()? clock, this.onRead})
    : _clock = clock ?? DateTime.now {
    final saved = _store.values[SettingKeys.planProgress];
    if (saved is! String || saved.length > maxProgressLength) return;
    try {
      final json = jsonDecode(saved);
      if (json is! Map<String, Object?>) return;
      final plans = json['plans'];
      if (plans is List<Object?>) {
        for (final item in plans) {
          if (_plans.length >= maxActivePlans) break;
          final progress = PlanProgress.fromJson(item);
          if (progress != null) {
            _plans.putIfAbsent(progress.planId, () => progress);
          }
        }
      }
      final dates = json['dates'];
      if (dates is List<Object?>) {
        for (final d in dates) {
          final date = parseDateCode(d);
          if (date != null) _dates.add(date);
        }
        _trimDates();
      }
    } on FormatException {
      // Starts empty.
    }
  }

  final SettingsStore _store;

  /// Told each time passages are marked read.
  final void Function(Iterable<Passage> passages)? onRead;
  final DateTime Function() _clock;
  final Map<String, PlanProgress> _plans = {};
  final Set<DateTime> _dates = {};

  DateTime get today => dateOnly(_clock());

  /// The plans being followed, in the order they were started.
  List<PlanProgress> get active => List.unmodifiable(_plans.values);

  PlanProgress? operator [](String planId) => _plans[planId];

  bool isFollowing(String planId) => _plans.containsKey(planId);

  /// Dates on which at least one passage was marked read.
  Set<DateTime> get readingDates => Set.unmodifiable(_dates);

  /// Days in a row, up to today, with some reading. A streak still counts
  /// if today has no reading yet but yesterday did.
  int get streak {
    var day = today;
    if (!_dates.contains(day)) {
      day = DateTime.utc(day.year, day.month, day.day - 1);
    }
    var count = 0;
    while (_dates.contains(day)) {
      count++;
      day = DateTime.utc(day.year, day.month, day.day - 1);
    }
    return count;
  }

  /// Starts following [plan]. Returns false when [maxActivePlans] are
  /// already followed. Starting a plan already followed changes nothing.
  bool start(
    ReadingPlan plan, {
    DateTime? startDate,
    PlanMode mode = PlanMode.calendar,
  }) {
    if (_plans.containsKey(plan.id)) return true;
    if (_plans.length >= maxActivePlans) return false;
    _plans[plan.id] = PlanProgress(
      planId: plan.id,
      startDate: startDate ?? today,
      mode: mode,
    );
    _changed();
    return true;
  }

  /// Stops following a plan and forgets its progress.
  void stop(String planId) {
    if (_plans.remove(planId) != null) _changed();
  }

  /// Puts back a plan that was stopped, such as after "Undo".
  void restore(PlanProgress progress) {
    if (_plans.containsKey(progress.planId) ||
        _plans.length >= maxActivePlans) {
      return;
    }
    _plans[progress.planId] = progress;
    _changed();
  }

  /// Clears a plan's progress and starts it again today.
  void reset(String planId) => _update(
    planId,
    (p) => PlanProgress(planId: planId, startDate: today, mode: p.mode),
  );

  void setMode(String planId, PlanMode mode) =>
      _update(planId, (p) => p.copyWith(mode: mode));

  void setStartDate(String planId, DateTime date) =>
      _update(planId, (p) => p.copyWith(startDate: date));

  /// Makes [day] (0-based) today's reading: in calendar mode by moving the
  /// start date, in catch-up mode by moving the position.
  void jumpTo(ReadingPlan plan, int day) {
    if (day < 0 || day >= plan.length) return;
    final now = today;
    _update(
      plan.id,
      (p) => switch (p.mode) {
        PlanMode.calendar => p.copyWith(
          startDate: DateTime.utc(now.year, now.month, now.day - day),
        ),
        PlanMode.catchUp => p.copyWith(position: day),
      },
    );
  }

  /// Marks one passage read or unread. Marking it read counts today
  /// toward the streak.
  void setPassageDone(ReadingPlan plan, int day, int passage, bool done) {
    if (day < 0 || day >= plan.length) return;
    if (passage < 0 || passage >= plan.days[day].length) return;
    _update(plan.id, (p) {
      final marks = {...?p.done[day]};
      if (done) {
        marks.add(passage);
      } else {
        marks.remove(passage);
      }
      return p.copyWith(done: {...p.done, day: marks});
    }, read: done);
    if (done) onRead?.call([plan.days[day][passage]]);
  }

  /// Marks every passage of [day] read or unread, such as when it was read
  /// in a paper Bible.
  void setDayDone(ReadingPlan plan, int day, bool done) {
    if (day < 0 || day >= plan.length) return;
    _update(
      plan.id,
      (p) => p.copyWith(
        done: {
          ...p.done,
          day: done
              ? {for (var i = 0; i < plan.days[day].length; i++) i}
              : <int>{},
        },
      ),
      read: done,
    );
    if (done) onRead?.call(plan.days[day]);
  }

  void _update(
    String planId,
    PlanProgress Function(PlanProgress) change, {
    bool read = false,
  }) {
    final old = _plans[planId];
    if (old == null) return;
    _plans[planId] = change(old);
    if (read) {
      _dates.add(today);
      _trimDates();
    }
    _changed();
  }

  void _trimDates() {
    if (_dates.length <= maxReadingDates) return;
    final sorted = _dates.toList()..sort();
    _dates.removeAll(sorted.take(_dates.length - maxReadingDates));
  }

  /// Replaces all active plans and reading dates (such as when restoring a
  /// backup).
  Future<void> replaceAll({
    required Iterable<PlanProgress> plans,
    required Iterable<DateTime> readingDates,
  }) {
    _plans.clear();
    for (final plan in plans) {
      if (_plans.length >= maxActivePlans) break;
      _plans.putIfAbsent(plan.planId, () => plan);
    }
    _dates
      ..clear()
      ..addAll(readingDates.map(dateOnly));
    _trimDates();
    notifyListeners();
    return _save();
  }

  void _changed() {
    notifyListeners();
    unawaited(_save());
  }

  Future<void> _save() {
    final text = jsonEncode({
      'v': 1,
      'plans': [for (final p in _plans.values) p.toJson()],
      'dates': [for (final d in (_dates.toList()..sort())) dateCode(d)],
    });
    return _store.setString(SettingKeys.planProgress, text);
  }
}
