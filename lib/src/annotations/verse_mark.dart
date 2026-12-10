// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/books.dart';
import '../bible/reference.dart';
import 'label.dart';

/// Colors a verse can be highlighted with. Saved by [name], so the order
/// can change but names must stay.
enum HighlightColor {
  yellow('Yellow', Color(0xFFFFE066)),
  green('Green', Color(0xFF8CE99A)),
  blue('Blue', Color(0xFF74C0FC)),
  pink('Pink', Color(0xFFFFA8C5)),
  orange('Orange', Color(0xFFFFC078));

  const HighlightColor(this.label, this.color);

  /// Name shown to people.
  final String label;

  /// The color itself. Drawn see-through behind text so it works in light
  /// and dark themes.
  final Color color;

  /// The color as drawn behind verse text in light themes.
  Color get background => backgroundFor(Brightness.light);

  /// The color as drawn behind verse text for [brightness]. Dark mode uses a
  /// softer tint so light text keeps readable contrast.
  Color backgroundFor(Brightness brightness) =>
      color.withValues(alpha: brightness == Brightness.dark ? 0.25 : 0.45);

  /// Looks up a color by its saved [name], or null if unknown.
  static HighlightColor? byName(String? name) {
    for (final c in values) {
      if (c.name == name) return c;
    }
    return null;
  }
}

/// Longest note kept, in characters. Longer notes are cut when saved or
/// read.
const int maxNoteLength = 20000;

/// What the reader has added to one verse: a bookmark, a highlight and a
/// note, in any combination. Verses are identified by book, chapter and
/// verse, so a mark shows in every translation.
@immutable
class VerseMark {
  VerseMark({
    required this.ref,
    this.bookmarked = false,
    this.highlight,
    String note = '',
    Iterable<String> labels = const [],
    required this.created,
    DateTime? updated,
  }) : labels = Set.unmodifiable(
         labels.where(isLabelId).take(maxLabelsPerVerse),
       ),
       note = note.length > maxNoteLength
           ? note.substring(0, maxNoteLength)
           : note,
       updated = updated ?? created;

  final VerseRef ref;

  /// Whether the verse is in the bookmarks list.
  final bool bookmarked;

  /// The highlight color, or null for none.
  final HighlightColor? highlight;

  /// The reader's note, or empty for none.
  final String note;

  /// Ids of the labels on this verse.
  final Set<String> labels;

  /// When the mark was first made and last changed.
  final DateTime created;
  final DateTime updated;

  /// Whether the note has any text.
  bool get hasNote => note.trim().isNotEmpty;

  /// Whether nothing is set, so the mark can be dropped.
  bool get isEmpty =>
      !bookmarked && highlight == null && !hasNote && labels.isEmpty;

  /// A copy with some fields changed. Pass `clearHighlight: true` to remove
  /// the highlight.
  VerseMark copyWith({
    bool? bookmarked,
    HighlightColor? highlight,
    bool clearHighlight = false,
    String? note,
    Iterable<String>? labels,
    DateTime? updated,
  }) => VerseMark(
    ref: ref,
    bookmarked: bookmarked ?? this.bookmarked,
    highlight: clearHighlight ? null : highlight ?? this.highlight,
    note: note ?? this.note,
    labels: labels ?? this.labels,
    created: created,
    updated: updated ?? this.updated,
  );

  /// The saved form.
  Map<String, Object> toJson() => {
    'ref': ref.code,
    if (bookmarked) 'bookmark': true,
    if (highlight != null) 'highlight': highlight!.name,
    if (note.isNotEmpty) 'note': note,
    if (labels.isNotEmpty) 'labels': labels.toList()..sort(),
    'created': created.toUtc().toIso8601String(),
    'updated': updated.toUtc().toIso8601String(),
  };

  /// Reads a saved mark. Returns null if [json] isn't a valid mark, so one
  /// damaged entry doesn't lose the rest.
  static VerseMark? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final ref = parseVerseCode(json['ref']);
    final created = _date(json['created']);
    if (ref == null || created == null) return null;
    final note = json['note'];
    final bookmark = json['bookmark'];
    final highlight = json['highlight'];
    final labels = json['labels'];
    return VerseMark(
      ref: ref,
      bookmarked: bookmark == true,
      highlight: highlight is String ? HighlightColor.byName(highlight) : null,
      note: note is String ? note : '',
      labels: labels is List<Object?> ? labels.whereType<String>() : const [],
      created: created,
      updated: _date(json['updated']) ?? created,
    );
  }

  static DateTime? _date(Object? value) =>
      value is String && value.length <= 40 ? DateTime.tryParse(value) : null;
}

final RegExp _verseCode = RegExp(r'^([1-4A-Z]{3})\.(\d{1,3})\.(\d{1,3})$');

/// Reads a verse code such as `JHN.3.16`. Returns null if it isn't a real
/// book, or the chapter or verse is out of range.
VerseRef? parseVerseCode(Object? code) {
  if (code is! String) return null;
  final m = _verseCode.firstMatch(code);
  if (m == null) return null;
  final book = bookByCode(m[1]!);
  final chapter = int.parse(m[2]!);
  final verse = int.parse(m[3]!);
  if (book == null ||
      chapter < 1 ||
      chapter > book.chapterCount ||
      verse < 1 ||
      verse > maxVerseNumber) {
    return null;
  }
  return VerseRef(book, chapter, verse);
}
