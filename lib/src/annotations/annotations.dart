// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../bible/books.dart';
import '../bible/reference.dart';
import 'label.dart';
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
const int annotationsVersion = 2;

/// The reader's bookmarks, highlights, notes and labels, one [VerseMark]
/// per verse.
/// Loads them once, and saves after every change.
class Annotations extends ChangeNotifier {
  Annotations(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AnnotationStore _store;
  final DateTime Function() _clock;
  final Map<VerseRef, VerseMark> _marks = {};
  final Map<String, Label> _labels = {};
  int _idCounter = 0;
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
        final file = readAnnotationsFile(text);
        for (final l in file.labels) {
          _labels.putIfAbsent(l.id, () => l);
        }
        for (final e in file.marks.entries) {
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

  /// Every label, sorted by name.
  List<Label> get labels => _labels.values.toList()..sort(compareLabels);

  /// The label with [id], or null.
  Label? label(String id) => _labels[id];

  /// How many verses carry the label [id].
  int labelUseCount(String id) =>
      _marks.values.where((m) => m.labels.contains(id)).length;

  /// Makes a new label and returns it. Returns the existing label when one
  /// has the same name (ignoring case), and null when [name] is empty or
  /// there are already [maxLabelCount] labels.
  Label? createLabel(String name) {
    final clean = cleanLabelName(name);
    if (clean.isEmpty) return null;
    final existing = _labelNamed(clean);
    if (existing != null) return existing;
    if (_labels.length >= maxLabelCount) return null;
    final label = Label(id: _newLabelId(), name: clean);
    _labels[label.id] = label;
    _changed();
    return label;
  }

  /// Renames a label. Returns false when the name is empty or another
  /// label already has it.
  bool renameLabel(String id, String name) {
    final label = _labels[id];
    final clean = cleanLabelName(name);
    if (label == null || clean.isEmpty) return false;
    final other = _labelNamed(clean);
    if (other != null && other.id != id) return false;
    if (label.name == clean) return true;
    _labels[id] = label.renamed(clean);
    _changed();
    return true;
  }

  /// Deletes a label and takes it off every verse. Verses left with
  /// nothing on them are dropped.
  void deleteLabel(String id) {
    if (_labels.remove(id) == null) return;
    for (final m in _marks.values.toList()) {
      if (!m.labels.contains(id)) continue;
      final updated = m.copyWith(labels: m.labels.where((l) => l != id));
      if (updated.isEmpty) {
        _marks.remove(m.ref);
      } else {
        _marks[m.ref] = updated;
      }
    }
    _changed();
  }

  /// Puts a label on a verse, or takes it off.
  void setLabel(VerseRef ref, String id, {required bool on}) {
    if (!_labels.containsKey(id)) return;
    _update(ref, (m) {
      final labels = {...m.labels};
      if (on && labels.length >= maxLabelsPerVerse) return m;
      on ? labels.add(id) : labels.remove(id);
      return m.copyWith(labels: labels);
    });
  }

  Label? _labelNamed(String name) {
    final lower = name.toLowerCase();
    for (final l in _labels.values) {
      if (l.name.toLowerCase() == lower) return l;
    }
    return null;
  }

  String _newLabelId() {
    final time = _clock().microsecondsSinceEpoch.toRadixString(36);
    String id;
    do {
      id = '$time${(_idCounter++).toRadixString(36)}';
    } while (_labels.containsKey(id));
    return id;
  }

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
    // Labels deleted since the mark was removed don't come back.
    final kept = mark.copyWith(labels: mark.labels.where(_labels.containsKey));
    if (kept.isEmpty) return;
    _marks[mark.ref] = kept;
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
    final text = encodeAnnotations(_marks.values, labels: _labels.values);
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

/// What an annotations file holds.
typedef AnnotationsFile = ({
  Map<VerseRef, VerseMark> marks,
  List<Label> labels,
});

/// Writes marks and labels as the annotations file.
String encodeAnnotations(
  Iterable<VerseMark> marks, {
  Iterable<Label> labels = const [],
}) {
  final sorted = marks.toList()..sort((a, b) => a.ref.compareTo(b.ref));
  final sortedLabels = labels.toList()..sort((a, b) => a.id.compareTo(b.id));
  return const JsonEncoder.withIndent(' ').convert({
    'format': annotationsFormat,
    'version': annotationsVersion,
    'labels': [for (final l in sortedLabels) l.toJson()],
    'marks': [for (final m in sorted) m.toJson()],
  });
}

/// Reads the marks of an annotations file. See [readAnnotationsFile].
Map<VerseRef, VerseMark> decodeAnnotations(String text) =>
    readAnnotationsFile(text).marks;

/// Reads the annotations file. Throws [FormatException] if it isn't one,
/// or is from a newer version of the app; skips damaged entries. Label ids
/// on verses that name no saved label are dropped.
AnnotationsFile readAnnotationsFile(String text) {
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
  final labels = <String, Label>{};
  final savedLabels = json['labels'];
  if (savedLabels is List<Object?>) {
    final names = <String>{};
    for (final entry in savedLabels) {
      if (labels.length >= maxLabelCount) break;
      final label = Label.fromJson(entry);
      if (label == null || labels.containsKey(label.id)) continue;
      if (!names.add(label.name.toLowerCase())) continue;
      labels[label.id] = label;
    }
  }
  final result = <VerseRef, VerseMark>{};
  for (final entry in marks) {
    var mark = VerseMark.fromJson(entry);
    if (mark == null) continue;
    if (mark.labels.any((id) => !labels.containsKey(id))) {
      mark = mark.copyWith(labels: mark.labels.where(labels.containsKey));
    }
    if (!mark.isEmpty) result[mark.ref] = mark;
  }
  return (marks: result, labels: labels.values.toList());
}
