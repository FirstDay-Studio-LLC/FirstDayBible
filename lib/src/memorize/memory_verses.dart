// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../bible/reference.dart';
import '../settings/settings_store.dart';
import 'memory_text.dart';

/// Most verses kept in the memory list.
const int maxMemoryVerses = 1000;

/// Longest saved memory list read, in characters. A bigger value is
/// treated as damaged and ignored.
const int maxMemoryListLength = 256 * 1024;

/// A verse the reader is learning by heart, and how far they have got.
@immutable
class MemoryVerse {
  const MemoryVerse(
    this.ref, {
    this.level = MemoryLevel.read,
    this.practiceCount = 0,
    this.lastPracticed,
  });

  final VerseRef ref;

  /// The step reached the last time it was practiced.
  final MemoryLevel level;

  /// How many times it has been practiced.
  final int practiceCount;

  /// The day it was last practiced (local date, no time), or null.
  final DateTime? lastPracticed;

  Map<String, Object> toJson() => {
    'ref': ref.code,
    'level': level.index,
    'count': practiceCount,
    if (lastPracticed case final d?) 'last': _dateCode(d),
  };

  /// Reads a saved entry, or returns null if [json] isn't a valid one.
  static MemoryVerse? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final code = json['ref'];
    if (code is! String) return null;
    final passage = Passage.tryParse(code);
    final ref = passage?.start;
    if (passage == null || ref == null || passage.end != null) return null;
    final count = json['count'];
    final last = json['last'];
    return MemoryVerse(
      ref,
      level: MemoryLevel.fromIndex(json['level']),
      practiceCount: count is int && count >= 0 ? count : 0,
      lastPracticed: last is String ? _parseDate(last) : null,
    );
  }
}

String _dateCode(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

final RegExp _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

DateTime? _parseDate(String text) {
  final m = _date.firstMatch(text);
  if (m == null) return null;
  final date = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  return _dateCode(date) == text ? date : null;
}

/// The reader's memory verses, newest first. Saved with the settings after
/// every change.
class MemoryVerses extends ChangeNotifier {
  /// Reads the saved list from [store]. A damaged list starts empty, and
  /// damaged entries are skipped.
  MemoryVerses(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    final saved = _store.values[SettingKeys.memoryVerses];
    if (saved is! String || saved.length > maxMemoryListLength) return;
    try {
      final json = jsonDecode(saved);
      if (json is! Map<String, Object?>) return;
      final list = json['verses'];
      if (list is! List<Object?>) return;
      for (final item in list) {
        if (_verses.length >= maxMemoryVerses) break;
        final verse = MemoryVerse.fromJson(item);
        if (verse != null) _verses.putIfAbsent(verse.ref, () => verse);
      }
    } on FormatException {
      // Starts empty.
    }
  }

  final SettingsStore _store;
  final DateTime Function() _clock;
  final Map<VerseRef, MemoryVerse> _verses = {};

  /// Every memory verse, newest first.
  List<MemoryVerse> get all => _verses.values.toList().reversed.toList();

  /// The entry for [ref], or null if it isn't in the list.
  MemoryVerse? operator [](VerseRef ref) => _verses[ref];

  bool contains(VerseRef ref) => _verses.containsKey(ref);

  /// Adds [ref] to the list. Returns false when the list is full.
  bool add(VerseRef ref) {
    if (_verses.containsKey(ref)) return true;
    if (_verses.length >= maxMemoryVerses) return false;
    _verses[ref] = MemoryVerse(ref);
    _changed();
    return true;
  }

  void remove(VerseRef ref) {
    if (_verses.remove(ref) != null) _changed();
  }

  /// Puts back an entry that was removed, such as after "Undo".
  void restore(MemoryVerse verse) {
    if (_verses.containsKey(verse.ref) || _verses.length >= maxMemoryVerses) {
      return;
    }
    _verses[verse.ref] = verse;
    _changed();
  }

  /// Notes that [ref] was practiced up to [level] today. Adds it to the
  /// list if it isn't there yet and there is room.
  void recordPractice(VerseRef ref, MemoryLevel level) {
    final old = _verses[ref];
    if (old == null && _verses.length >= maxMemoryVerses) return;
    final now = _clock();
    final entry = MemoryVerse(
      ref,
      level: level,
      practiceCount: (old?.practiceCount ?? 0) + 1,
      lastPracticed: DateTime(now.year, now.month, now.day),
    );
    // Keeps the verse in its place in the list.
    _verses[ref] = entry;
    _changed();
  }

  /// Replaces every saved memory verse (such as when restoring a backup).
  Future<void> replaceAll(Iterable<MemoryVerse> verses) {
    _verses.clear();
    for (final verse in verses) {
      if (_verses.length >= maxMemoryVerses) break;
      _verses.putIfAbsent(verse.ref, () => verse);
    }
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
      'verses': [for (final v in _verses.values) v.toJson()],
    });
    return _store.setString(SettingKeys.memoryVerses, text);
  }
}
