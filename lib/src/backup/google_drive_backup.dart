// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../annotations/annotations.dart';
import '../memorize/memory_verses.dart';
import '../plans/plan_progress.dart';
import '../settings/app_settings.dart';
import '../settings/settings_store.dart';
import 'backup.dart';
import 'google_drive_client.dart';

/// Coordinates optional automatic backups to the reader's own Google Drive.
///
/// Watches local data stores, coalesces rapid edits with [debounce], and also
/// backs up on startup/resume if [minDailyInterval] has passed or local data
/// changed while offline.
class GoogleDriveBackup extends ChangeNotifier {
  GoogleDriveBackup({
    required this.client,
    required this.store,
    required this.annotations,
    required this.memory,
    required this.plans,
    required this.settings,
    required this.snapshotBuilder,
    this.debounce = const Duration(seconds: 15),
    this.minDailyInterval = const Duration(hours: 24),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _autoBackupEnabled = store.values[SettingKeys.driveBackupEnabled] == 1;
    final savedId = store.values[SettingKeys.driveBackupFileId];
    _fileId = savedId is String && savedId.isNotEmpty ? savedId : null;
    final savedTime = store.values[SettingKeys.driveBackupLastTime];
    _lastBackupTime = savedTime is String
        ? DateTime.tryParse(savedTime)?.toUtc()
        : null;
    annotations.addListener(_onDataChanged);
    memory.addListener(_onDataChanged);
    plans.addListener(_onDataChanged);
    settings.addListener(_onDataChanged);
  }

  final GoogleDriveClient client;
  final SettingsStore store;
  final Annotations annotations;
  final MemoryVerses memory;
  final PlanProgressStore plans;
  final AppSettings settings;
  final Backup Function() snapshotBuilder;
  final Duration debounce;
  final Duration minDailyInterval;
  final DateTime Function() _clock;

  bool _connected = false;
  bool _autoBackupEnabled = false;
  bool _syncing = false;
  bool _dirty = false;
  bool _disposed = false;
  String? _fileId;
  DateTime? _lastBackupTime;
  String? _lastError;
  Timer? _debounceTimer;
  Future<bool>? _inFlightSync;

  bool get isConfigured => client.isConfigured;
  bool get isConnected => _connected;
  bool get autoBackupEnabled => _autoBackupEnabled;
  bool get isSyncing => _syncing;
  DateTime? get lastBackupTime => _lastBackupTime;
  String? get lastError => _lastError;

  /// Checks whether a Google Drive session is stored on this device and kicks
  /// off a background backup if one is due.
  Future<void> init() async {
    if (!isConfigured) return;
    try {
      _connected = await client.hasStoredSession();
    } on Object {
      _connected = false;
    }
    if (_disposed) return;
    notifyListeners();
    await syncIfDue();
  }

  /// Signs in to Google Drive, turns on automatic backups and runs an initial
  /// upload. Returns true when connected, false if sign-in was cancelled.
  Future<bool> connect() async {
    _lastError = null;
    _syncing = true;
    notifyListeners();
    try {
      final ok = await client.connect();
      if (!ok) return false;
      _connected = true;
      _autoBackupEnabled = true;
      await store.setInt(SettingKeys.driveBackupEnabled, 1);
      if (_disposed) return true;
      notifyListeners();
    } on GoogleDriveAuthException catch (e) {
      _lastError = e.message;
      rethrow;
    } on Object {
      _lastError = 'Could not connect to Google Drive.';
      rethrow;
    } finally {
      _syncing = false;
      if (!_disposed) notifyListeners();
    }
    await backupNow();
    return true;
  }

  /// Turns automatic backups on or off while staying signed in.
  Future<void> setAutoBackupEnabled(bool enabled) async {
    if (_autoBackupEnabled == enabled) return;
    _autoBackupEnabled = enabled;
    await store.setInt(SettingKeys.driveBackupEnabled, enabled ? 1 : 0);
    if (!enabled) {
      _debounceTimer?.cancel();
      _debounceTimer = null;
    }
    notifyListeners();
    if (enabled && _connected) {
      await syncIfDue();
    }
  }

  /// Disconnects Google Drive, revoking and deleting the stored refresh token.
  Future<void> disconnect() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _dirty = false;
    _connected = false;
    _autoBackupEnabled = false;
    _fileId = null;
    _lastBackupTime = null;
    _lastError = null;
    await store.setInt(SettingKeys.driveBackupEnabled, 0);
    await store.remove(SettingKeys.driveBackupFileId);
    await store.remove(SettingKeys.driveBackupLastTime);
    await client.disconnect();
    if (!_disposed) notifyListeners();
  }

  /// Uploads a fresh snapshot right away. Returns true on success.
  Future<bool> backupNow() {
    final existing = _inFlightSync;
    if (existing != null) return existing;
    final run = _performBackup();
    _inFlightSync = run;
    return run.whenComplete(() {
      if (_inFlightSync == run) _inFlightSync = null;
    });
  }

  /// Runs a quiet background backup if connected, auto-backup is enabled, and
  /// either local data changed or [minDailyInterval] has elapsed.
  Future<void> syncIfDue() async {
    if (!_connected || !_autoBackupEnabled || _syncing) return;
    final now = _clock().toUtc();
    final overdue =
        _lastBackupTime == null ||
        now.difference(_lastBackupTime!) >= minDailyInterval;
    if (!_dirty && !overdue) return;
    await backupNow();
  }

  /// Downloads and parses the latest FirstDay Bible backup stored in the
  /// reader's Google Drive, or returns null if none exists yet.
  Future<Backup?> downloadBackup() async {
    if (!_connected) {
      throw const GoogleDriveAuthException(
        'Google Drive is not connected.',
        reauthRequired: true,
      );
    }
    _lastError = null;
    _syncing = true;
    notifyListeners();
    try {
      final text = await client.downloadLatestBackup(preferredFileId: _fileId);
      if (text == null) return null;
      return readBackup(text);
    } on GoogleDriveAuthException catch (e) {
      if (e.reauthRequired) _handleAuthExpired(e.message);
      rethrow;
    } finally {
      _syncing = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _onDataChanged() {
    if (_disposed || !annotations.isLoaded) return;
    _dirty = true;
    if (!_connected || !_autoBackupEnabled) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      if (_disposed) return;
      unawaited(backupNow());
    });
  }

  Future<bool> _performBackup() async {
    if (!_connected) return false;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _syncing = true;
    _lastError = null;
    if (!_disposed) notifyListeners();
    try {
      final snapshot = snapshotBuilder();
      final meta = await client.uploadBackup(
        encodeBackup(snapshot),
        existingFileId: _fileId,
      );
      _fileId = meta.fileId;
      _lastBackupTime = meta.modifiedTime;
      _dirty = false;
      await store.setString(SettingKeys.driveBackupFileId, meta.fileId);
      await store.setString(
        SettingKeys.driveBackupLastTime,
        meta.modifiedTime.toUtc().toIso8601String(),
      );
      return true;
    } on GoogleDriveAuthException catch (e) {
      if (e.reauthRequired) {
        _handleAuthExpired(e.message);
      } else {
        _lastError = e.message;
      }
      return false;
    } on Object {
      _lastError = 'Google Drive backup failed. Will retry later.';
      return false;
    } finally {
      _syncing = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _handleAuthExpired(String message) {
    _connected = false;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _lastError = message;
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    annotations.removeListener(_onDataChanged);
    memory.removeListener(_onDataChanged);
    plans.removeListener(_onDataChanged);
    settings.removeListener(_onDataChanged);
    super.dispose();
  }
}
