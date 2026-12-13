// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../bible/books.dart';
import '../bible/reference.dart';
import '../plans/reading_plan.dart';
import '../settings/settings_store.dart';

final RegExp _slugPattern = RegExp(
  r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$',
);

/// Normalizes a church slug (`grace`) or website URL (`gracechurch.org`)
/// to an HTTPS base URL (`https://grace.firstdaysites.com`).
String? normalizeChurchBaseUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.length > 256) return null;
  final lower = trimmed.toLowerCase();
  if (_slugPattern.hasMatch(lower) && !lower.contains('.')) {
    return 'https://$lower.firstdaysites.com';
  }
  final candidate = lower.contains('://') ? trimmed : 'https://$trimmed';
  final uri = Uri.tryParse(candidate);
  if (uri == null ||
      uri.scheme.toLowerCase() != 'https' ||
      uri.host.isEmpty ||
      !uri.host.contains('.') ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      uri.hasQuery) {
    return null;
  }
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  final port = uri.hasPort && uri.port != 443 ? ':${uri.port}' : '';
  return 'https://${uri.host.toLowerCase()}$port$path';
}

/// Parses either USFM (`JHN.3.16-18`) or human scripture references
/// (`John 3:16-18`, `Psalm 23`, `1 John 4:7`) into a [Passage], else null.
Passage? parseChurchScripture(String raw) {
  final clean = raw.trim();
  if (clean.isEmpty || clean.length > 80) return null;
  final usfm = Passage.tryParse(clean);
  if (usfm != null) return usfm;

  final match = RegExp(
    r'^(.+?)\s+(\d{1,3})(?::(\d{1,3})(?:\s*[-–]\s*(\d{1,3}))?)?$',
  ).firstMatch(clean);
  if (match == null) return null;
  final bookName = match.group(1)!.trim().toLowerCase();
  final chapter = int.tryParse(match.group(2)!);
  if (chapter == null || chapter < 1) return null;

  BibleBook? book;
  for (final b in bibleBooks) {
    final lowerName = b.name.toLowerCase();
    if (lowerName == bookName ||
        (b.code == 'PSA' && bookName == 'psalm') ||
        (b.code == 'SNG' && bookName == 'song of songs')) {
      book = b;
      break;
    }
  }
  if (book == null || chapter > book.chapterCount) return null;
  final v1Str = match.group(3);
  if (v1Str == null) return Passage.chapter(book, chapter);
  final v1 = int.tryParse(v1Str);
  if (v1 == null || v1 < 1 || v1 > maxVerseNumber) return null;
  final start = VerseRef(book, chapter, v1);
  final v2Str = match.group(4);
  if (v2Str == null) return Passage.verses(start);
  final v2 = int.tryParse(v2Str);
  if (v2 == null || v2 < v1 || v2 > maxVerseNumber) {
    return Passage.verses(start);
  }
  return Passage.verses(start, VerseRef(book, chapter, v2));
}

/// One sermon item from a FirstDay Sites church (`/app/api/v1/sermons`).
class ChurchSermon {
  const ChurchSermon({
    required this.id,
    required this.title,
    this.speaker = '',
    this.date = '',
    this.dateLabel = '',
    this.scripture = '',
    this.description = '',
    this.videoId = '',
    this.audioUrl,
    this.webPath = '',
  });

  factory ChurchSermon.fromJson(Map<String, Object?> json) {
    String str(String key) {
      final v = json[key];
      return v is String ? v : (v == null ? '' : '$v');
    }

    final audio = json['audio'];
    return ChurchSermon(
      id: str('id'),
      title: str('title'),
      speaker: str('speaker'),
      date: str('date'),
      dateLabel: str('date_label'),
      scripture: str('scripture'),
      description: str('description'),
      videoId: str('video_id'),
      audioUrl: audio is String && audio.isNotEmpty ? audio : null,
      webPath: str('path'),
    );
  }

  final String id;
  final String title;
  final String speaker;
  final String date;
  final String dateLabel;
  final String scripture;
  final String description;
  final String videoId;
  final String? audioUrl;
  final String webPath;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'speaker': speaker,
    'date': date,
    'date_label': dateLabel,
    'scripture': scripture,
    'description': description,
    'video_id': videoId,
    if (audioUrl != null) 'audio': audioUrl,
    'path': webPath,
  };
}

/// Cached connection and synced data for a single FirstDay Sites church.
class ChurchConnection {
  ChurchConnection({
    required this.input,
    required this.baseUrl,
    required this.name,
    this.themeColorHex = '',
    this.membersOnly = false,
    this.sermonsEnabled = true,
    this.readingPlanUrl = '',
    Iterable<ChurchSermon> sermons = const [],
    this.lastSyncedUtc,
  }) : sermons = List<ChurchSermon>.unmodifiable(sermons);

  factory ChurchConnection.fromJson(Map<String, Object?> json) {
    final baseUrl = json['baseUrl'];
    final name = json['name'];
    if (baseUrl is! String || name is! String || baseUrl.isEmpty) {
      throw const FormatException('Invalid stored church connection');
    }
    final rawSermons = json['sermons'];
    final parsedSermons = <ChurchSermon>[];
    if (rawSermons is List<Object?>) {
      for (final item in rawSermons) {
        if (item is Map<String, Object?>) {
          parsedSermons.add(ChurchSermon.fromJson(item));
        }
      }
    }
    final syncRaw = json['lastSyncedUtc'];
    return ChurchConnection(
      input: json['input'] is String ? json['input']! as String : baseUrl,
      baseUrl: baseUrl,
      name: name,
      themeColorHex: json['themeColorHex'] is String
          ? json['themeColorHex']! as String
          : '',
      membersOnly: json['membersOnly'] == true,
      sermonsEnabled: json['sermonsEnabled'] != false,
      readingPlanUrl: json['readingPlanUrl'] is String
          ? json['readingPlanUrl']! as String
          : '',
      sermons: parsedSermons,
      lastSyncedUtc: syncRaw is String ? DateTime.tryParse(syncRaw) : null,
    );
  }

  final String input;
  final String baseUrl;
  final String name;
  final String themeColorHex;
  final bool membersOnly;
  final bool sermonsEnabled;
  final String readingPlanUrl;
  final List<ChurchSermon> sermons;
  final DateTime? lastSyncedUtc;

  Map<String, Object?> toJson() => {
    'input': input,
    'baseUrl': baseUrl,
    'name': name,
    'themeColorHex': themeColorHex,
    'membersOnly': membersOnly,
    'sermonsEnabled': sermonsEnabled,
    'readingPlanUrl': readingPlanUrl,
    'sermons': [for (final s in sermons) s.toJson()],
    if (lastSyncedUtc != null)
      'lastSyncedUtc': lastSyncedUtc!.toUtc().toIso8601String(),
  };
}

/// Persists the reader's connected church and optional church reading plan
/// inside [SettingsStore].
class ChurchStore extends ChangeNotifier {
  ChurchStore(this._store) {
    reload();
  }

  final SettingsStore _store;
  ChurchConnection? _connection;
  ReadingPlan? _readingPlan;
  String? _readingPlanSource;

  ChurchConnection? get connection => _connection;

  ReadingPlan? get readingPlan => _readingPlan;

  String? get readingPlanSource => _readingPlanSource;

  /// Re-reads connection and church plan safely from [_store].
  void reload() {
    _connection = _readConnection(_store.values[SettingKeys.churchConnection]);
    final rawPlan = _store.values[SettingKeys.churchReadingPlan];
    if (rawPlan is String && rawPlan.isNotEmpty) {
      try {
        _readingPlan = ReadingPlan.parse(rawPlan);
        _readingPlanSource = rawPlan;
      } on FormatException {
        _readingPlan = null;
        _readingPlanSource = null;
      }
    } else {
      _readingPlan = null;
      _readingPlanSource = null;
    }
    notifyListeners();
  }

  /// Saves or clears the active [ChurchConnection].
  Future<void> saveConnection(ChurchConnection? value) async {
    _connection = value;
    notifyListeners();
    if (value == null) {
      await _store.remove(SettingKeys.churchConnection);
    } else {
      await _store.setString(
        SettingKeys.churchConnection,
        jsonEncode(value.toJson()),
      );
    }
  }

  /// Validates and saves a church `#FDPLAN1` reading plan, or clears it
  /// when [source] is null/empty.
  Future<ReadingPlan?> saveReadingPlan(String? source) async {
    if (source == null || source.trim().isEmpty) {
      _readingPlan = null;
      _readingPlanSource = null;
      notifyListeners();
      await _store.remove(SettingKeys.churchReadingPlan);
      return null;
    }
    final parsed = ReadingPlan.parse(source);
    _readingPlan = parsed;
    _readingPlanSource = source;
    notifyListeners();
    await _store.setString(SettingKeys.churchReadingPlan, source);
    return parsed;
  }

  /// Disconnects the church and removes any saved church reading plan.
  Future<void> disconnect() async {
    _connection = null;
    _readingPlan = null;
    _readingPlanSource = null;
    notifyListeners();
    await _store.remove(SettingKeys.churchConnection);
    await _store.remove(SettingKeys.churchReadingPlan);
  }

  static ChurchConnection? _readConnection(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return null;
      return ChurchConnection.fromJson(decoded);
    } on Object {
      return null;
    }
  }
}
