// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import '../annotations/annotations.dart';
import '../annotations/label.dart';
import '../annotations/study_pad.dart';
import '../annotations/verse_mark.dart';
import '../bible/reference.dart';
import '../memorize/memory_verses.dart';
import '../plans/plan_progress.dart';
import '../progress/chapters_read.dart';
import '../settings/settings_store.dart';

/// Format marker of a FirstDay Bible backup file.
const String backupFormat = 'firstday-bible-backup';

/// Current version of the backup file.
const int backupVersion = 1;

/// Largest backup file that is read, in characters.
const int maxBackupFileLength = 48 * 1024 * 1024;

/// Longest saved setting value that is restored.
const int maxBackupSettingLength = 8 * 1024;

/// Settings a backup carries. Memorized verses and plan progress are kept
/// in their own sections, and nothing else is ever restored.
const Set<String> backupSettingKeys = {
  SettingKeys.themeMode,
  SettingKeys.blackBackground,
  SettingKeys.accent,
  SettingKeys.textSize,
  SettingKeys.translation,
  SettingKeys.book,
  SettingKeys.chapter,
  SettingKeys.compareWith,
  SettingKeys.readAloudSpeed,
  SettingKeys.dailyReminder,
  SettingKeys.recentBibles,
  SettingKeys.history,
  SettingKeys.pickVerse,
  SettingKeys.booksDownColumns,
  SettingKeys.swipeChapters,
  SettingKeys.strongsDictionary,
  SettingKeys.strongsDisplay,
  SettingKeys.readingStyle,
  SettingKeys.workspaces,
  SettingKeys.chaptersRead,
};

/// Everything a backup holds: annotations, memorized verses, reading plan
/// progress with reading dates, and settings.
class Backup {
  Backup({
    required this.created,
    Map<VerseRef, VerseMark> marks = const {},
    Iterable<Label> labels = const [],
    Iterable<StudyPad> pads = const [],
    Iterable<MemoryVerse> memory = const [],
    Iterable<PlanProgress> plans = const [],
    Iterable<DateTime> readingDates = const [],
    Map<String, Object> settings = const {},
  }) : marks = Map.unmodifiable(marks),
       labels = List.unmodifiable(labels),
       pads = List.unmodifiable(pads),
       memory = List.unmodifiable(memory.take(maxMemoryVerses)),
       plans = List.unmodifiable(plans.take(maxActivePlans)),
       readingDates = List.unmodifiable(_sortedDates(readingDates)),
       settings = Map.unmodifiable(_cleanSettings(settings));

  /// When the backup was made.
  final DateTime created;
  final Map<VerseRef, VerseMark> marks;
  final List<Label> labels;
  final List<StudyPad> pads;
  final List<MemoryVerse> memory;
  final List<PlanProgress> plans;

  /// Days on which a reading was marked done (for streaks and totals).
  final List<DateTime> readingDates;
  final Map<String, Object> settings;

  /// Counts shown before a backup is imported.
  BackupSummary get summary => BackupSummary(
    created: created,
    bookmarks: marks.values.where((m) => m.bookmarked).length,
    highlights: marks.values.where((m) => m.highlight != null).length,
    notes: marks.values.where((m) => m.note.isNotEmpty).length,
    labels: labels.length,
    studyPads: pads.length,
    memoryVerses: memory.length,
    readingPlans: plans.length,
    settings: settings.length,
  );
}

/// What a backup holds, for the preview before importing it.
class BackupSummary {
  const BackupSummary({
    required this.created,
    required this.bookmarks,
    required this.highlights,
    required this.notes,
    required this.labels,
    required this.studyPads,
    required this.memoryVerses,
    required this.readingPlans,
    required this.settings,
  });

  final DateTime created;
  final int bookmarks;
  final int highlights;
  final int notes;
  final int labels;
  final int studyPads;
  final int memoryVerses;
  final int readingPlans;
  final int settings;

  /// True if the backup holds no notes, marks, pads, verses or plans.
  bool get isEmpty =>
      bookmarks +
          highlights +
          notes +
          labels +
          studyPads +
          memoryVerses +
          readingPlans ==
      0;
}

/// Writes [backup] as a backup file.
String encodeBackup(Backup backup) {
  final annotations = jsonDecode(
    encodeAnnotations(
      backup.marks.values,
      labels: backup.labels,
      pads: backup.pads,
    ),
  ) as Map<String, Object?>;
  final memory = backup.memory.toList()..sort((a, b) => a.ref.compareTo(b.ref));
  final plans = backup.plans.toList()
    ..sort((a, b) => a.planId.compareTo(b.planId));
  final keys = backup.settings.keys.toList()..sort();
  return const JsonEncoder.withIndent(' ').convert({
    'format': backupFormat,
    'version': backupVersion,
    'created': backup.created.toUtc().toIso8601String(),
    'annotations': annotations,
    'memory': [for (final v in memory) v.toJson()],
    'plans': [for (final p in plans) p.toJson()],
    'readingDates': [for (final d in backup.readingDates) dateCode(d)],
    'settings': {for (final k in keys) k: backup.settings[k]},
  });
}

/// Reads a backup file. Throws [FormatException] if it isn't one, is too
/// large, or is from a newer version of the app. Damaged entries are
/// skipped, and every limit of the app's own stores is kept.
Backup readBackup(String text) {
  if (text.length > maxBackupFileLength) {
    throw const FormatException('Backup file is too large');
  }
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const FormatException('Not a FirstDay Bible backup file');
  }
  if (json is! Map<String, Object?> || json['format'] != backupFormat) {
    throw const FormatException('Not a FirstDay Bible backup file');
  }
  final version = json['version'];
  if (version is! int || version < 1 || version > backupVersion) {
    throw const FormatException('Unsupported backup file version');
  }
  final createdText = json['created'];
  final created = createdText is String ? DateTime.tryParse(createdText) : null;
  if (created == null) {
    throw const FormatException('Backup file has no date');
  }
  final annotations = json['annotations'];
  final AnnotationsFile notes = annotations == null
      ? (marks: const {}, labels: const [], pads: const [])
      : readAnnotationsFile(jsonEncode(annotations));

  final memory = <VerseRef, MemoryVerse>{};
  final savedMemory = json['memory'];
  if (savedMemory is List<Object?>) {
    for (final entry in savedMemory) {
      if (memory.length >= maxMemoryVerses) break;
      final verse = MemoryVerse.fromJson(entry);
      if (verse != null) memory.putIfAbsent(verse.ref, () => verse);
    }
  }

  final plans = <String, PlanProgress>{};
  final savedPlans = json['plans'];
  if (savedPlans is List<Object?>) {
    for (final entry in savedPlans) {
      if (plans.length >= maxActivePlans) break;
      final progress = PlanProgress.fromJson(entry);
      if (progress != null) plans.putIfAbsent(progress.planId, () => progress);
    }
  }

  final dates = <DateTime>[];
  final savedDates = json['readingDates'];
  if (savedDates is List<Object?>) {
    for (final d in savedDates.take(maxReadingDates * 2)) {
      final date = parseDateCode(d);
      if (date != null) dates.add(date);
    }
  }

  final settings = <String, Object>{};
  final savedSettings = json['settings'];
  if (savedSettings is Map<String, Object?>) {
    for (final e in savedSettings.entries) {
      final value = e.value;
      if (value is String || value is int) settings[e.key] = value!;
    }
  }

  return Backup(
    created: created,
    marks: notes.marks,
    labels: notes.labels,
    pads: notes.pads,
    memory: memory.values,
    plans: plans.values,
    readingDates: dates,
    settings: settings,
  );
}

/// Joins [incoming] into [current], for "merge" on import.
///
/// - A verse marked in both keeps bookmarks and labels from either side,
///   and keeps the more recently changed highlight or note (falling back to
///   the other side if the newer mark left that field blank).
/// - A label whose name is already used keeps the current label, and the
///   imported verses are moved onto it. A label whose id clashes with a
///   different current label gets a fresh id so verses are never misattached.
/// - A study pad in both keeps the more recently changed one.
/// - A memorized verse in both keeps the one practised more often.
/// - A reading plan in both keeps the current start date and mode, and
///   gains the readings ticked in either.
/// - Reading dates are joined, and so are the chapters marked as read.
/// - Current settings are kept; settings the
///   current data doesn't have are taken from [incoming].
Backup mergeBackup(Backup current, Backup incoming) {
  final labels = {for (final l in current.labels) l.id: l};
  final byName = {for (final l in current.labels) l.name.toLowerCase(): l.id};
  final renamed = <String, String>{};
  final droppedLabels = <String>{};
  for (final label in incoming.labels) {
    final sameName = byName[label.name.toLowerCase()];
    if (sameName != null) {
      if (sameName != label.id) renamed[label.id] = sameName;
      continue;
    }
    if (labels.length >= maxLabelCount) {
      droppedLabels.add(label.id);
      continue;
    }
    if (labels.containsKey(label.id)) {
      final freshId = _freshLabelId(label.id, labels.containsKey);
      labels[freshId] = Label(id: freshId, name: label.name);
      byName[label.name.toLowerCase()] = freshId;
      renamed[label.id] = freshId;
      continue;
    }
    labels[label.id] = label;
    byName[label.name.toLowerCase()] = label.id;
  }

  final marks = Map<VerseRef, VerseMark>.of(current.marks);
  for (final mark in incoming.marks.values) {
    final remappedLabels = <String>[];
    for (final id in mark.labels) {
      if (droppedLabels.contains(id)) continue;
      final target = renamed[id] ?? id;
      if (labels.containsKey(target)) remappedLabels.add(target);
    }
    final moved = mark.copyWith(labels: remappedLabels);
    final mine = marks[mark.ref];
    if (mine == null) {
      if (!moved.isEmpty) marks[mark.ref] = moved;
    } else {
      marks[mark.ref] = _mergeMark(mine, moved);
    }
  }

  final pads = {for (final p in current.pads) p.id: p};
  for (final pad in incoming.pads) {
    final mine = pads[pad.id];
    if (mine == null) {
      if (pads.length < maxPadCount) pads[pad.id] = pad;
    } else if (pad.updated.isAfter(mine.updated)) {
      pads[pad.id] = pad;
    }
  }

  final memory = {for (final v in current.memory) v.ref: v};
  for (final verse in incoming.memory) {
    final mine = memory[verse.ref];
    if (mine == null) {
      if (memory.length < maxMemoryVerses) memory[verse.ref] = verse;
    } else if (verse.practiceCount > mine.practiceCount) {
      memory[verse.ref] = verse;
    }
  }

  final plans = {for (final p in current.plans) p.planId: p};
  for (final plan in incoming.plans) {
    final mine = plans[plan.planId];
    if (mine == null) {
      if (plans.length < maxActivePlans) plans[plan.planId] = plan;
      continue;
    }
    final done = <int, Set<int>>{
      for (final e in mine.done.entries) e.key: {...e.value},
    };
    for (final e in plan.done.entries) {
      (done[e.key] ??= <int>{}).addAll(e.value);
    }
    plans[plan.planId] = PlanProgress(
      planId: mine.planId,
      startDate: mine.startDate,
      mode: mine.mode,
      position: mine.position,
      done: done,
    );
  }

  final settings = {...incoming.settings, ...current.settings};
  final myChapters = current.settings[SettingKeys.chaptersRead];
  final theirChapters = incoming.settings[SettingKeys.chaptersRead];
  if (myChapters is String && theirChapters is String) {
    settings[SettingKeys.chaptersRead] = ChaptersRead.merge(
      myChapters,
      theirChapters,
    );
  }

  return Backup(
    created: current.created,
    marks: marks,
    labels: labels.values,
    pads: pads.values,
    memory: memory.values,
    plans: plans.values,
    readingDates: [...current.readingDates, ...incoming.readingDates],
    settings: settings,
  );
}

List<DateTime> _sortedDates(Iterable<DateTime> dates) {
  final unique = {for (final d in dates) dateOnly(d)}.toList()..sort();
  return unique.length > maxReadingDates
      ? unique.sublist(unique.length - maxReadingDates)
      : unique;
}

Map<String, Object> _cleanSettings(Map<String, Object> settings) => {
  for (final e in settings.entries)
    if (backupSettingKeys.contains(e.key) &&
        (e.value is int ||
            (e.value is String &&
                (e.value as String).length <= maxBackupSettingLength)))
      e.key: e.value,
};

String _freshLabelId(String base, bool Function(String id) taken) {
  final stem = base.length > 16 ? base.substring(0, 16) : base;
  var n = 1;
  String candidate;
  do {
    candidate = '$stem${n.toRadixString(36)}';
    n++;
  } while (taken(candidate) || !isLabelId(candidate));
  return candidate;
}

VerseMark _mergeMark(VerseMark mine, VerseMark incoming) {
  final incomingWins = incoming.updated.isAfter(mine.updated);
  final newer = incomingWins ? incoming : mine;
  final older = incomingWins ? mine : incoming;
  return VerseMark(
    ref: mine.ref,
    bookmarked: mine.bookmarked || incoming.bookmarked,
    highlight: newer.highlight ?? older.highlight,
    note: newer.hasNote ? newer.note : older.note,
    labels: {...mine.labels, ...incoming.labels},
    created: incoming.created.isBefore(mine.created)
        ? incoming.created
        : mine.created,
    updated: incomingWins ? incoming.updated : mine.updated,
  );
}
