// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../bible/books.dart';
import '../bible/reference.dart';
import 'label.dart';
import 'study_pad.dart';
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
const int annotationsVersion = 3;

/// The reader's bookmarks, highlights, notes and labels, one [VerseMark]
/// per verse, and their study pads.
/// Loads them once, and saves after every change.
class Annotations extends ChangeNotifier {
  Annotations(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AnnotationStore _store;
  final DateTime Function() _clock;
  final Map<VerseRef, VerseMark> _marks = {};
  final Map<String, Label> _labels = {};
  final Map<String, StudyPad> _pads = {};
  int _idCounter = 0;
  Future<void> _saving = Future.value();
  bool _disposed = false;

  /// Set when the saved file couldn't be read. Saving is then turned off,
  /// so the file isn't overwritten with an empty list.
  Object? get loadError => _loadError;
  Object? _loadError;

  /// Set while the newest changes couldn't be written, for example because
  /// the device is full. They are written again with the next change.
  Object? get saveError => _saveError;
  Object? _saveError;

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
        for (final p in file.pads) {
          _pads.putIfAbsent(p.id, () => p);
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

  String _newLabelId() => _newId(_labels.containsKey);

  String _newId(bool Function(String id) taken) {
    final time = _clock().microsecondsSinceEpoch.toRadixString(36);
    String id;
    do {
      id = '$time${(_idCounter++).toRadixString(36)}';
    } while (taken(id));
    return id;
  }

  /// Every study pad, most recently changed first.
  List<StudyPad> get pads => _pads.values.toList()..sort(comparePads);

  /// The study pad with [id], or null.
  StudyPad? pad(String id) => _pads[id];

  /// Makes a new, empty study pad and returns it. Returns null when
  /// [title] is empty or there are already [maxPadCount] pads.
  StudyPad? createPad(String title) {
    final clean = cleanPadTitle(title);
    if (clean.isEmpty || _pads.length >= maxPadCount) return null;
    final pad = StudyPad(
      id: _newId(_pads.containsKey),
      title: clean,
      created: _clock(),
    );
    _pads[pad.id] = pad;
    _changed();
    return pad;
  }

  /// Renames a study pad. Returns false when the title is empty.
  bool renamePad(String id, String title) {
    final clean = cleanPadTitle(title);
    if (clean.isEmpty || !_pads.containsKey(id)) return false;
    _updatePad(id, (p) => p.title == clean ? null : p.copyWith(title: clean));
    return true;
  }

  /// Deletes a study pad and returns it, so it can be put back with
  /// [restorePad].
  StudyPad? deletePad(String id) {
    final pad = _pads.remove(id);
    if (pad != null) _changed();
    return pad;
  }

  /// Puts back a deleted study pad, as it was.
  void restorePad(StudyPad pad) {
    if (_pads.containsKey(pad.id) || _pads.length >= maxPadCount) return;
    _pads[pad.id] = pad;
    _changed();
  }

  /// Adds verses to the end of a study pad. Returns false when the pad is
  /// missing or full.
  bool addVersesToPad(String padId, VerseRef start, [VerseRef? end]) =>
      _addEntry(padId, (id) => PadVerses(id, start, end));

  /// Adds the reader's own text to the end of a study pad. Returns false
  /// when the text is empty, or the pad is missing or full.
  bool addTextToPad(String padId, String text) {
    final clean = text.trim();
    if (clean.isEmpty) return false;
    return _addEntry(padId, (id) => PadText(id, clean));
  }

  /// Changes the text of an entry. Empty text removes the entry.
  void setPadText(String padId, String entryId, String text) {
    final clean = text.trim();
    if (clean.isEmpty) return removePadEntry(padId, entryId);
    _updatePad(padId, (p) {
      final i = p.entries.indexWhere((e) => e.id == entryId);
      if (i < 0 || p.entries[i] is! PadText) return null;
      if ((p.entries[i] as PadText).text == clean) return null;
      return p.copyWith(entries: [...p.entries]..[i] = PadText(entryId, clean));
    });
  }

  /// Removes an entry from a study pad.
  void removePadEntry(String padId, String entryId) => _updatePad(padId, (p) {
    if (!p.entries.any((e) => e.id == entryId)) return null;
    return p.copyWith(entries: p.entries.where((e) => e.id != entryId));
  });

  /// Moves the entry at [from] so it ends up at [to], both counted in the
  /// list as it is before the move.
  void movePadEntry(String padId, int from, int to) => _updatePad(padId, (p) {
    final n = p.entries.length;
    if (from < 0 || from >= n || to < 0 || to >= n || from == to) return null;
    final entries = [...p.entries];
    entries.insert(to, entries.removeAt(from));
    return p.copyWith(entries: entries);
  });

  bool _addEntry(String padId, PadEntry Function(String id) make) {
    final pad = _pads[padId];
    if (pad == null || pad.isFull) return false;
    final ids = {for (final e in pad.entries) e.id};
    final entry = make(_newId(ids.contains));
    _updatePad(padId, (p) => p.copyWith(entries: [...p.entries, entry]));
    return true;
  }

  /// Changes a pad; [change] returns null when nothing changed.
  void _updatePad(String id, StudyPad? Function(StudyPad) change) {
    final pad = _pads[id];
    if (pad == null) return;
    final updated = change(pad);
    if (updated == null) return;
    _pads[id] = updated.copyWith(updated: _clock());
    _changed();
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

  /// Replaces all marks, labels and study pads (such as when restoring a
  /// backup) and saves them. Clears any earlier [loadError]. Fails if they
  /// can't be saved.
  Future<void> replaceAll({
    required Map<VerseRef, VerseMark> marks,
    required Iterable<Label> labels,
    required Iterable<StudyPad> pads,
  }) async {
    _loadError = null;
    _loaded = true;
    _dirty = false;
    _labels.clear();
    final names = <String>{};
    for (final label in labels) {
      if (_labels.length >= maxLabelCount) break;
      if (_labels.containsKey(label.id)) continue;
      if (!names.add(label.name.toLowerCase())) continue;
      _labels[label.id] = label;
    }
    _pads.clear();
    for (final pad in pads) {
      if (_pads.length >= maxPadCount) break;
      _pads.putIfAbsent(pad.id, () => pad);
    }
    _marks.clear();
    for (final entry in marks.entries) {
      var mark = entry.value;
      if (mark.labels.any((id) => !_labels.containsKey(id))) {
        mark = mark.copyWith(labels: mark.labels.where(_labels.containsKey));
      }
      if (!mark.isEmpty) _marks[mark.ref] = mark;
    }
    if (!_disposed) notifyListeners();
    _save();
    await _saving;
    if (_saveError case final error?) throw AnnotationsNotSaved(error);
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
    final text = encodeAnnotations(
      _marks.values,
      labels: _labels.values,
      pads: _pads.values,
    );
    // Saves run one after another, newest last.
    _saving = _saving.then((_) async {
      final before = _saveError;
      try {
        await _store.write(text);
        _saveError = null;
      } on Object catch (e) {
        _saveError = e;
      }
      if (_saveError != before && !_disposed) notifyListeners();
    });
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

/// Thrown when restored marks, labels and pads couldn't be written.
class AnnotationsNotSaved implements Exception {
  const AnnotationsNotSaved(this.cause);

  final Object cause;

  @override
  String toString() => 'Bookmarks and notes were not saved: $cause';
}

/// What an annotations file holds.
typedef AnnotationsFile = ({
  Map<VerseRef, VerseMark> marks,
  List<Label> labels,
  List<StudyPad> pads,
});

/// Writes marks, labels and study pads as the annotations file.
String encodeAnnotations(
  Iterable<VerseMark> marks, {
  Iterable<Label> labels = const [],
  Iterable<StudyPad> pads = const [],
}) {
  final sorted = marks.toList()..sort((a, b) => a.ref.compareTo(b.ref));
  final sortedLabels = labels.toList()..sort((a, b) => a.id.compareTo(b.id));
  final sortedPads = pads.toList()..sort((a, b) => a.id.compareTo(b.id));
  return const JsonEncoder.withIndent(' ').convert({
    'format': annotationsFormat,
    'version': annotationsVersion,
    'labels': [for (final l in sortedLabels) l.toJson()],
    'marks': [for (final m in sorted) m.toJson()],
    'pads': [for (final p in sortedPads) p.toJson()],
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
  final pads = <String, StudyPad>{};
  final savedPads = json['pads'];
  if (savedPads is List<Object?>) {
    for (final entry in savedPads) {
      if (pads.length >= maxPadCount) break;
      final pad = StudyPad.fromJson(entry);
      if (pad != null) pads.putIfAbsent(pad.id, () => pad);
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
  return (
    marks: result,
    labels: labels.values.toList(),
    pads: pads.values.toList(),
  );
}
