// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import '../annotations/annotations.dart';
import '../memorize/memory_verses.dart';
import '../plans/plan_progress.dart';
import '../reminder/daily_reminder.dart';
import '../settings/app_settings.dart';
import '../settings/settings_store.dart';
import 'backup.dart';

/// Reads the reader's current data into a [Backup] and restores an incoming
/// [Backup] by merging or replacing.
class BackupService {
  BackupService({
    required this.store,
    required this.settings,
    required this.annotations,
    required this.memory,
    required this.plans,
    required this.reminder,
    this.onSettingsRestored,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final SettingsStore store;
  final AppSettings settings;
  final Annotations annotations;
  final MemoryVerses memory;
  final PlanProgressStore plans;
  final DailyReminder reminder;

  /// Called after restored settings are reloaded, so open screens (such as the
  /// reader's place) can follow them.
  final void Function()? onSettingsRestored;
  final DateTime Function() _clock;

  /// Captures everything currently saved on this device.
  Backup exportSnapshot() => Backup(
    created: _clock().toUtc(),
    marks: {for (final m in annotations.all) m.ref: m},
    labels: annotations.labels,
    pads: annotations.pads,
    memory: memory.all.reversed,
    plans: plans.active,
    readingDates: plans.readingDates,
    settings: {for (final key in backupSettingKeys) key: ?store.values[key]},
  );

  /// Default file name for a backup made today, such as
  /// `firstday-bible-backup-2026-12-10.fdbak.json`.
  String suggestedFileName([DateTime? when]) =>
      'firstday-bible-backup-${dateCode((when ?? _clock()).toLocal())}.fdbak.json';

  /// Applies [incoming] to every store on this device.
  ///
  /// When [replace] is true, existing data and backed-up settings are replaced
  /// by [incoming]. When false, [incoming] is joined into the current data
  /// with [mergeBackup].
  Future<void> applyBackup(Backup incoming, {required bool replace}) async {
    final target = replace ? incoming : mergeBackup(exportSnapshot(), incoming);
    await annotations.replaceAll(
      marks: target.marks,
      labels: target.labels,
      pads: target.pads,
    );
    await memory.replaceAll(target.memory);
    await plans.replaceAll(
      plans: target.plans,
      readingDates: target.readingDates,
    );
    for (final key in backupSettingKeys) {
      final value = target.settings[key];
      if (value is String) {
        await store.setString(key, value);
      } else if (value is int) {
        await store.setInt(key, value);
      } else if (replace) {
        await store.remove(key);
      }
    }
    settings.reload();
    await reminder.reload();
    onSettingsRestored?.call();
  }
}
