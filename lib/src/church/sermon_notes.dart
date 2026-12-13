// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../settings/settings_store.dart';

/// Personal note saved offline against a church sermon.
class SermonNote {
  const SermonNote({
    required this.id,
    required this.churchUrl,
    required this.sermonId,
    required this.sermonTitle,
    this.speaker = '',
    this.date = '',
    this.scripture = '',
    required this.body,
    required this.updatedAtUtc,
  });

  factory SermonNote.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final churchUrl = json['churchUrl'];
    final sermonId = json['sermonId'];
    final title = json['sermonTitle'];
    final body = json['body'];
    final updated = json['updatedAtUtc'];
    if (id is! String ||
        churchUrl is! String ||
        sermonId is! String ||
        title is! String ||
        body is! String) {
      throw const FormatException('Invalid sermon note record');
    }
    return SermonNote(
      id: id,
      churchUrl: churchUrl,
      sermonId: sermonId,
      sermonTitle: title,
      speaker: json['speaker'] is String ? json['speaker']! as String : '',
      date: json['date'] is String ? json['date']! as String : '',
      scripture: json['scripture'] is String
          ? json['scripture']! as String
          : '',
      body: body,
      updatedAtUtc:
          (updated is String ? DateTime.tryParse(updated) : null) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  final String id;
  final String churchUrl;
  final String sermonId;
  final String sermonTitle;
  final String speaker;
  final String date;
  final String scripture;
  final String body;
  final DateTime updatedAtUtc;

  Map<String, Object?> toJson() => {
    'id': id,
    'churchUrl': churchUrl,
    'sermonId': sermonId,
    'sermonTitle': sermonTitle,
    'speaker': speaker,
    'date': date,
    'scripture': scripture,
    'body': body,
    'updatedAtUtc': updatedAtUtc.toUtc().toIso8601String(),
  };
}

/// Offline persistence for personal sermon notes inside [SettingsStore].
class SermonNotesStore extends ChangeNotifier {
  SermonNotesStore(this._store) {
    reload();
  }

  final SettingsStore _store;
  final Map<String, SermonNote> _notes = {};

  /// Saved notes, newest updated first.
  List<SermonNote> get allNotes {
    final list = _notes.values.toList()
      ..sort((a, b) => b.updatedAtUtc.compareTo(a.updatedAtUtc));
    return List<SermonNote>.unmodifiable(list);
  }

  /// Stable composite key for one church sermon's note.
  static String keyFor(String churchUrl, String sermonId) =>
      '$churchUrl|$sermonId';

  /// Returns the saved note for [churchUrl] + [sermonId], if any.
  SermonNote? noteFor(String churchUrl, String sermonId) =>
      _notes[keyFor(churchUrl, sermonId)];

  /// Re-reads all saved notes from [_store].
  void reload() {
    _notes.clear();
    final raw = _store.values[SettingKeys.sermonNotes];
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List<Object?>) {
          for (final item in decoded) {
            if (item is Map<String, Object?>) {
              try {
                final note = SermonNote.fromJson(item);
                _notes[note.id] = note;
              } on FormatException {
                // Skip damaged entries rather than discarding valid notes.
              }
            }
          }
        }
      } on FormatException {
        // Ignore corrupt JSON.
      }
    }
    notifyListeners();
  }

  /// Saves or removes (when [body] is blank) a note for [sermonId].
  Future<void> saveNote({
    required String churchUrl,
    required String sermonId,
    required String sermonTitle,
    String speaker = '',
    String date = '',
    String scripture = '',
    required String body,
    DateTime? now,
  }) async {
    final id = keyFor(churchUrl, sermonId);
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      _notes.remove(id);
    } else {
      _notes[id] = SermonNote(
        id: id,
        churchUrl: churchUrl,
        sermonId: sermonId,
        sermonTitle: sermonTitle,
        speaker: speaker,
        date: date,
        scripture: scripture,
        body: trimmed,
        updatedAtUtc: (now ?? DateTime.now()).toUtc(),
      );
    }
    await _persist();
  }

  /// Deletes a saved note by its [id].
  Future<void> deleteNote(String id) async {
    if (_notes.remove(id) == null) return;
    await _persist();
  }

  Future<void> _persist() async {
    notifyListeners();
    final encoded = jsonEncode([for (final n in allNotes) n.toJson()]);
    await _store.setString(SettingKeys.sermonNotes, encoded);
  }
}
