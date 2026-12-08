// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../bible/books.dart';
import '../bible/reference.dart';
import 'verse_mark.dart';

/// Largest annotations file read, in characters. A bigger file is treated
/// as damaged and left alone.
const int maxAnnotationsFileLength = 32 * 1024 * 1024;

/// Where bookmarks, highlights and notes are kept.
abstract class AnnotationStore {
  /// The saved text, or null if nothing has been saved yet.
  Future<String?> read();

  /// Replaces the saved text.
  Future<void> write(String text);
}

/// Keeps annotations in memory only. Used by tests.
class MemoryAnnotationStore implements AnnotationStore {
  MemoryAnnotationStore([this.text]);

  String? text;

  @override
  Future<String?> read() async => text;

  @override
  Future<void> write(String text) async => this.text = text;
}

/// Keeps annotations in a JSON file on the phone. Writes go to a temporary
/// file first and then replace the old one, so a crash mid-write can't
/// leave a half-written file.
class FileAnnotationStore implements AnnotationStore {
  FileAnnotationStore(this.file);

  final File file;

  @override
  Future<String?> read() async {
    if (!file.existsSync()) return null;
    if (await file.length() > maxAnnotationsFileLength) {
      throw const FormatException('Annotations file is too large');
    }
    return file.readAsString();
  }

  @override
  Future<void> write(String text) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(text, flush: true);
    await temp.rename(file.path);
  }
}

/// Format marker of the annotations file.
const String annotationsFormat = 'firstday-bible-annotations';

/// Current version of the annotations file.
const int annotationsVersion = 1;

/// The reader's bookmarks, highlights and notes, one [VerseMark] per verse.
/// Loads them once, and saves after every change.
class Annotations extends ChangeNotifier {
  Annotations(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AnnotationStore _store;
  final DateTime Function() _clock;
  final Map<VerseRef, VerseMark> _marks = {};
  Future<void> _saving = Future.value();
  bool _disposed = false;

  /// Set when the saved file couldn't be read. Saving is then turned off,
  /// so the file isn't overwritten with an empty list.
  Object? get loadError => _loadError;
  Object? _loadError;

  /// Whether [load] has finished.
  bool get isLoaded => _loaded;
  bool _loaded = false;

  /// Reads the saved annotations. Damaged entries are skipped.
  Future<void> load() async {
    try {
      final text = await _store.read();
      if (text != null) {
        // Changes made while loading win over the saved copy.
        for (final e in decodeAnnotations(text).entries) {
          _marks.putIfAbsent(e.key, () => e.value);
        }
      }
    } on Object catch (e) {
      _loadError = e;
    }
    _loaded = true;
    if (_dirty) _save();
    if (!_disposed) notifyListeners();
  }

  /// The mark on [ref], or null.
  VerseMark? operator [](VerseRef ref) => _marks[ref];

  /// Marks in [chapter] of [book], by verse number.
  Map<int, VerseMark> inChapter(BibleBook book, int chapter) => {
    for (final m in _marks.values)
      if (m.ref.book == book && m.ref.chapter == chapter) m.ref.verse: m,
  };

  /// Every mark, in Bible order.
  List<VerseMark> get all =>
      _marks.values.toList()..sort((a, b) => a.ref.compareTo(b.ref));

  /// Adds or removes a bookmark.
  void setBookmarked(VerseRef ref, {required bool bookmarked}) =>
      _update(ref, (m) => m.copyWith(bookmarked: bookmarked));

  /// Highlights a verse, or removes its highlight when [color] is null.
  void setHighlight(VerseRef ref, HighlightColor? color) => _update(
    ref,
    (m) => color == null
        ? m.copyWith(clearHighlight: true)
        : m.copyWith(highlight: color),
  );

  /// Sets the note on a verse. An empty note removes it.
  void setNote(VerseRef ref, String note) =>
      _update(ref, (m) => m.copyWith(note: note.trim()));

  /// Puts back a mark that was removed, as it was.
  void restore(VerseMark mark) {
    if (mark.isEmpty) return;
    _marks[mark.ref] = mark;
    _changed();
  }

  /// Removes everything on a verse.
  void remove(VerseRef ref) {
    if (_marks.remove(ref) != null) _changed();
  }

  void _update(VerseRef ref, VerseMark Function(VerseMark) change) {
    final now = _clock();
    final old = _marks[ref] ?? VerseMark(ref: ref, created: now);
    final updated = change(old).copyWith(updated: now);
    if (updated.isEmpty) {
      if (_marks.remove(ref) == null) return;
    } else {
      _marks[ref] = updated;
    }
    _changed();
  }

  void _changed() {
    notifyListeners();
    if (!_loaded) {
      _dirty = true;
      return;
    }
    _save();
  }

  bool _dirty = false;

  void _save() {
    _dirty = false;
    if (_loadError != null) return;
    final text = encodeAnnotations(_marks.values);
    // Saves run one after another, newest last.
    _saving = _saving.then((_) => _store.write(text)).catchError((Object _) {});
  }

  /// Waits for pending saves. Used by tests.
  @visibleForTesting
  Future<void> get saved => _saving;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Writes marks as the annotations file.
String encodeAnnotations(Iterable<VerseMark> marks) {
  final sorted = marks.toList()..sort((a, b) => a.ref.compareTo(b.ref));
  return const JsonEncoder.withIndent(' ').convert({
    'format': annotationsFormat,
    'version': annotationsVersion,
    'marks': [for (final m in sorted) m.toJson()],
  });
}

/// Reads the annotations file. Throws [FormatException] if it isn't one,
/// or is from a newer version of the app; skips damaged entries.
Map<VerseRef, VerseMark> decodeAnnotations(String text) {
  if (text.length > maxAnnotationsFileLength) {
    throw const FormatException('Annotations file is too large');
  }
  final Object? json = jsonDecode(text);
  if (json is! Map<String, Object?> || json['format'] != annotationsFormat) {
    throw const FormatException('Not a FirstDay Bible annotations file');
  }
  final version = json['version'];
  if (version is! int || version < 1 || version > annotationsVersion) {
    throw const FormatException('Unsupported annotations file version');
  }
  final marks = json['marks'];
  if (marks is! List<Object?>) {
    throw const FormatException('Annotations file has no marks');
  }
  final result = <VerseRef, VerseMark>{};
  for (final entry in marks) {
    final mark = VerseMark.fromJson(entry);
    if (mark != null && !mark.isEmpty) result[mark.ref] = mark;
  }
  return result;
}
