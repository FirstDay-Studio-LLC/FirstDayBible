// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:shared_preferences/shared_preferences.dart';

/// Keeps small values (settings and the last place read) on the phone.
///
/// Values are strings or whole numbers. Nothing leaves the device.
abstract class SettingsStore {
  /// Every saved value, read once when the app starts.
  Map<String, Object> get values;

  /// Saves [value] under [key]. Failures are ignored: a setting that can't be
  /// saved only means it is forgotten on the next start.
  Future<void> setString(String key, String value);

  /// Saves [value] under [key].
  Future<void> setInt(String key, int value);

  /// Removes any saved value under [key].
  Future<void> remove(String key);
}

/// A store that keeps values in memory only. Used by tests.
class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([Map<String, Object>? initial]) : values = {...?initial};

  @override
  final Map<String, Object> values;

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> setInt(String key, int value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}

/// Saves values with the phone's own preference storage
/// (SharedPreferences on Android, NSUserDefaults on iPhone).
class DeviceSettingsStore implements SettingsStore {
  DeviceSettingsStore._(this._prefs, this.values);

  /// Opens the store and reads every saved value. If the phone's storage
  /// can't be read, the app starts with default settings.
  static Future<SettingsStore> open() async {
    try {
      final ready = await SharedPreferencesWithCache.create(
        cacheOptions: const SharedPreferencesWithCacheOptions(
          allowList: settingKeys,
        ),
      );
      final values = <String, Object>{};
      for (final key in ready.keys) {
        final value = ready.get(key);
        if (value is String || value is int) values[key] = value!;
      }
      return DeviceSettingsStore._(ready, values);
    } on Object {
      return MemorySettingsStore();
    }
  }

  final SharedPreferencesWithCache _prefs;

  @override
  final Map<String, Object> values;

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
    try {
      await _prefs.setString(key, value);
    } on Object {
      // Kept in memory for this session.
    }
  }

  @override
  Future<void> setInt(String key, int value) async {
    values[key] = value;
    try {
      await _prefs.setInt(key, value);
    } on Object {
      // Kept in memory for this session.
    }
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
    try {
      await _prefs.remove(key);
    } on Object {
      // Removed in memory for this session.
    }
  }
}

/// Keys of every saved value. Only these are read back.
const Set<String> settingKeys = {
  SettingKeys.windows,
  SettingKeys.aiProvider,
  SettingKeys.aiModels,
  SettingKeys.aiHidden,
  SettingKeys.themeMode,
  SettingKeys.blackBackground,
  SettingKeys.accent,
  SettingKeys.textSize,
  SettingKeys.translation,
  SettingKeys.book,
  SettingKeys.chapter,
  SettingKeys.compareWith,
  SettingKeys.readAloudSpeed,
  SettingKeys.memoryVerses,
  SettingKeys.planProgress,
  SettingKeys.dailyReminder,
  SettingKeys.recentBibles,
  SettingKeys.history,
  SettingKeys.pickVerse,
  SettingKeys.booksDownColumns,
  SettingKeys.swipeChapters,
  SettingKeys.strongsDictionary,
  SettingKeys.strongsDisplay,
  ...oldDriveBackupKeys,
  SettingKeys.churchConnection,
  SettingKeys.churchReadingPlan,
  SettingKeys.sermonNotes,
  SettingKeys.readingStyle,
  SettingKeys.workspaces,
  SettingKeys.chaptersRead,
  SettingKeys.installedBible,
  SettingKeys.installedCompare,
};

/// Names of the saved values.
abstract final class SettingKeys {
  /// The windows open in the reader, when there are several.
  static const String windows = 'reader_windows';

  /// The AI company chosen, the model chosen for each, and whether AI is
  /// left out of the menus. The keys to them are never kept here.
  static const String aiProvider = 'ai_provider';
  static const String aiModels = 'ai_models';
  static const String aiHidden = 'ai_hidden';
  static const String themeMode = 'theme_mode';
  static const String blackBackground = 'black_background';
  static const String accent = 'accent';
  static const String textSize = 'text_size';
  static const String translation = 'last_translation';
  static const String book = 'last_book';
  static const String chapter = 'last_chapter';
  static const String compareWith = 'compare_translation';
  static const String readAloudSpeed = 'read_aloud_speed';
  static const String memoryVerses = 'memory_verses';
  static const String planProgress = 'plan_progress';
  static const String dailyReminder = 'daily_reminder';
  static const String recentBibles = 'recent_bibles';
  static const String history = 'history';
  static const String pickVerse = 'pick_verse';
  static const String booksDownColumns = 'books_down_columns';
  static const String swipeChapters = 'swipe_chapters';
  static const String strongsDictionary = 'strongs_dictionary';
  static const String strongsDisplay = 'strongs_display';
  static const String churchConnection = 'church_connection';
  static const String churchReadingPlan = 'church_reading_plan';
  static const String sermonNotes = 'sermon_notes';
  static const String readingStyle = 'reading_style';
  static const String workspaces = 'workspaces';
  static const String chaptersRead = 'chapters_read';
  static const String installedBible = 'last_installed_bible';
  static const String installedCompare = 'compare_installed_bible';
}

/// Saved by Google Drive backup, which was removed in 1.1.1. They stay
/// readable only so [removeOldDriveBackupSettings] can delete them.
const Set<String> oldDriveBackupKeys = {
  'drive_backup_enabled',
  'drive_backup_file_id',
  'drive_backup_last_time',
};

/// Deletes what Google Drive backup left in [store] on earlier versions.
Future<void> removeOldDriveBackupSettings(SettingsStore store) async {
  for (final key in oldDriveBackupKeys) {
    if (store.values.containsKey(key)) await store.remove(key);
  }
}
