// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/foundation.dart';

import '../bible/reference.dart';
import 'label.dart' show isLabelId;
import 'verse_mark.dart' show maxNoteLength, parseVerseCode;

/// Longest study pad title kept, in characters.
const int maxPadTitleLength = 100;

/// Most study pads kept. Extra pads in a saved file are ignored.
const int maxPadCount = 500;

/// Most entries in one study pad.
const int maxPadEntries = 1000;

/// Whether [id] has the form of a study pad or entry id. Same form as a
/// label id: lower-case letters and digits, at most 24.
bool isPadId(Object? id) => isLabelId(id);

/// Trims a pad title, folds runs of white space and cuts it to
/// [maxPadTitleLength].
String cleanPadTitle(String title) {
  final clean = title.trim().replaceAll(RegExp(r'\s+'), ' ');
  return clean.length > maxPadTitleLength
      ? clean.substring(0, maxPadTitleLength).trimRight()
      : clean;
}

/// One entry of a study pad: either verses or the reader's own text.
@immutable
sealed class PadEntry {
  const PadEntry(this.id);

  /// Stable id, so entries can be moved and edited.
  final String id;

  Map<String, Object> toJson();

  /// Reads a saved entry, or returns null if [json] isn't a valid one.
  static PadEntry? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    if (!isPadId(id)) return null;
    id as String;
    final text = json['text'];
    if (text is String) {
      final entry = PadText(id, text);
      return entry.text.trim().isEmpty ? null : entry;
    }
    final start = parseVerseCode(json['ref']);
    if (start == null) return null;
    final endCode = json['end'];
    final end = endCode == null ? null : parseVerseCode(endCode);
    if (endCode != null && end == null) return null;
    return PadVerses(id, start, end);
  }
}

/// A verse, or a range of verses, linked from a study pad.
final class PadVerses extends PadEntry {
  /// A range that ends before it starts, or ends at [start], is kept as
  /// the single verse [start].
  PadVerses(super.id, this.start, [VerseRef? end])
    : end = end == null || end.compareTo(start) <= 0 ? null : end;

  final VerseRef start;

  /// Last verse of a range, or null for one verse.
  final VerseRef? end;

  /// The verses as a [Passage].
  Passage get passage => Passage.verses(start, end);

  @override
  Map<String, Object> toJson() => {
    'id': id,
    'ref': start.code,
    if (end != null) 'end': end!.code,
  };

  @override
  bool operator ==(Object other) =>
      other is PadVerses &&
      other.id == id &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(id, start, end);
}

/// Text the reader wrote in a study pad.
final class PadText extends PadEntry {
  PadText(super.id, String text)
    : text = text.length > maxNoteLength
          ? text.substring(0, maxNoteLength)
          : text;

  final String text;

  @override
  Map<String, Object> toJson() => {'id': id, 'text': text};

  @override
  bool operator ==(Object other) =>
      other is PadText && other.id == id && other.text == text;

  @override
  int get hashCode => Object.hash(id, text);
}

/// A study pad: a titled page of the reader's own text with linked
/// verses, in the order the reader chose.
@immutable
class StudyPad {
  StudyPad({
    required this.id,
    required String title,
    Iterable<PadEntry> entries = const [],
    required this.created,
    DateTime? updated,
  }) : assert(isPadId(id)),
       title = cleanPadTitle(title),
       entries = List.unmodifiable(entries.take(maxPadEntries)),
       updated = updated ?? created;

  final String id;
  final String title;
  final List<PadEntry> entries;
  final DateTime created;
  final DateTime updated;

  /// Whether more entries can be added.
  bool get isFull => entries.length >= maxPadEntries;

  /// How many verse links the pad has.
  int get verseCount => entries.whereType<PadVerses>().length;

  StudyPad copyWith({
    String? title,
    Iterable<PadEntry>? entries,
    DateTime? updated,
  }) => StudyPad(
    id: id,
    title: title ?? this.title,
    entries: entries ?? this.entries,
    created: created,
    updated: updated ?? this.updated,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'entries': [for (final e in entries) e.toJson()],
    'created': created.toUtc().toIso8601String(),
    'updated': updated.toUtc().toIso8601String(),
  };

  /// Reads a saved pad, or returns null if [json] isn't a valid one.
  /// Damaged entries and repeated entry ids are skipped.
  static StudyPad? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final title = json['title'];
    final created = _date(json['created']);
    if (!isPadId(id) || title is! String || created == null) return null;
    final entries = <PadEntry>[];
    final ids = <String>{};
    final saved = json['entries'];
    if (saved is List<Object?>) {
      for (final e in saved) {
        if (entries.length >= maxPadEntries) break;
        final entry = PadEntry.fromJson(e);
        if (entry != null && ids.add(entry.id)) entries.add(entry);
      }
    }
    final pad = StudyPad(
      id: id! as String,
      title: title,
      entries: entries,
      created: created,
      updated: _date(json['updated']) ?? created,
    );
    return pad.title.isEmpty ? null : pad;
  }

  static DateTime? _date(Object? value) =>
      value is String && value.length <= 40 ? DateTime.tryParse(value) : null;
}

/// Sorts pads with the most recently changed first.
int comparePads(StudyPad a, StudyPad b) {
  final byTime = b.updated.compareTo(a.updated);
  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}
