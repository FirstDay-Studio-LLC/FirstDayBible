// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../bible/books.dart';
import '../bible/reference.dart';
import '../settings/settings_store.dart';

/// The chapters the reader has marked as read, in any Bible. Saved with the
/// settings after every change.
class ChaptersRead extends ChangeNotifier {
  ChaptersRead(this._store) {
    _read();
  }

  final SettingsStore _store;
  final Map<String, Set<int>> _chapters = {};

  bool isRead(BibleBook book, int chapter) =>
      _chapters[book.code]?.contains(chapter) ?? false;

  /// How many chapters of [book] are read.
  int countIn(BibleBook book) => _chapters[book.code]?.length ?? 0;

  /// How many chapters of [books] are read.
  int count(Iterable<BibleBook> books) =>
      books.fold(0, (sum, b) => sum + countIn(b));

  void setRead(BibleBook book, int chapter, {required bool read}) {
    if (chapter < 1 || chapter > book.chapterCount) return;
    final chapters = _chapters[book.code] ??= {};
    if (read ? chapters.add(chapter) : chapters.remove(chapter)) _changed();
  }

  void setBookRead(BibleBook book, {required bool read}) {
    _chapters[book.code] = {
      if (read)
        for (var c = 1; c <= book.chapterCount; c++) c,
    };
    _changed();
  }

  /// Marks the chapters that reading-plan [passages] cover. Part of a chapter
  /// doesn't count as having read it.
  void addPassages(Iterable<Passage> passages) {
    var added = false;
    for (final p in passages) {
      if (!p.isWholeChapter) continue;
      added = (_chapters[p.book.code] ??= {}).add(p.chapter) || added;
    }
    if (added) _changed();
  }

  /// Forgets every chapter.
  void clear() {
    _chapters.clear();
    _changed();
  }

  /// Reads the saved chapters again, such as after restoring a backup.
  void reload() {
    _read();
    notifyListeners();
  }

  void _read() {
    _chapters.clear();
    final saved = _store.values[SettingKeys.chaptersRead];
    if (saved is String) _chapters.addAll(_parse(saved));
  }

  /// The chapters read in [a] or in [b], both as saved in the settings, such
  /// as when a backup is merged.
  static String merge(String a, String b) {
    final chapters = _parse(a);
    for (final MapEntry(key: code, :value) in _parse(b).entries) {
      (chapters[code] ??= {}).addAll(value);
    }
    return _format(chapters);
  }

  // Saved as `GEN:1-3.7,JHN:3`.
  static Map<String, Set<int>> _parse(String saved) {
    final out = <String, Set<int>>{};
    for (final part in saved.split(',')) {
      final [code, ...rest] = part.split(':');
      final book = bookByCode(code);
      if (book == null || rest.length != 1) continue;
      final chapters = <int>{};
      for (final run in rest.single.split('.')) {
        final ends = [for (final n in run.split('-')) int.tryParse(n)];
        final (first, last) = (ends.first, ends.last);
        if (first == null || last == null || ends.length > 2) continue;
        for (var c = first; c <= last && c <= book.chapterCount; c++) {
          if (c >= 1) chapters.add(c);
        }
      }
      if (chapters.isNotEmpty) out[book.code] = chapters;
    }
    return out;
  }

  static String _format(Map<String, Set<int>> chapters) => [
    for (final MapEntry(key: code, :value) in chapters.entries)
      if (value.isNotEmpty) '$code:${_runs(value)}',
  ].join(',');

  static String _runs(Set<int> chapters) {
    final sorted = chapters.toList()..sort();
    final runs = <String>[];
    for (var i = 0; i < sorted.length; i++) {
      final first = sorted[i];
      while (i + 1 < sorted.length && sorted[i + 1] == sorted[i] + 1) {
        i++;
      }
      runs.add(first == sorted[i] ? '$first' : '$first-${sorted[i]}');
    }
    return runs.join('.');
  }

  void _changed() {
    notifyListeners();
    unawaited(_store.setString(SettingKeys.chaptersRead, _format(_chapters)));
  }
}
