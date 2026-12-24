// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show TextStyle;

/// How wide the empty space beside the Bible text is.
enum TextMargin {
  narrow('Narrow', 8),
  normal('Normal', 20),
  wide('Wide', 40);

  const TextMargin(this.label, this.size);

  final String label;

  /// Logical pixels on each side.
  final double size;
}

/// How the Bible text is set, apart from its size and Strong's numbers.
@immutable
class ReadingStyle {
  const ReadingStyle({
    this.spacing = defaultSpacing,
    this.serif = false,
    this.justify = false,
    this.margin = TextMargin.normal,
    this.verseNumbers = true,
    this.headings = true,
    this.versePerLine = false,
    this.notes = true,
  });

  static const double minSpacing = 1.2;
  static const double defaultSpacing = 1.6;
  static const double maxSpacing = 2.4;

  /// Line height, as a multiple of the text size.
  final double spacing;

  /// A book-style typeface instead of the phone's own.
  final bool serif;

  /// Both edges of a paragraph straight.
  final bool justify;

  final TextMargin margin;
  final bool verseNumbers;

  /// Section headings. Psalm titles always show: they are Bible text.
  final bool headings;

  /// Every verse starts on a new line.
  final bool versePerLine;

  /// Footnote and cross-reference marks, in Bibles that have them.
  final bool notes;

  /// [base] with this typeface and line spacing.
  TextStyle apply(TextStyle base) => serif
      ? base.copyWith(
          height: spacing,
          // iPhone has Georgia; Android calls its serif face "serif".
          fontFamily: 'Georgia',
          fontFamilyFallback: const ['serif'],
        )
      : base.copyWith(height: spacing);

  ReadingStyle copyWith({
    double? spacing,
    bool? serif,
    bool? justify,
    TextMargin? margin,
    bool? verseNumbers,
    bool? headings,
    bool? versePerLine,
    bool? notes,
  }) => ReadingStyle(
    spacing: spacing ?? this.spacing,
    serif: serif ?? this.serif,
    justify: justify ?? this.justify,
    margin: margin ?? this.margin,
    verseNumbers: verseNumbers ?? this.verseNumbers,
    headings: headings ?? this.headings,
    versePerLine: versePerLine ?? this.versePerLine,
    notes: notes ?? this.notes,
  );

  /// The form kept in the settings.
  String encode() => jsonEncode({
    'spacing': (spacing * 10).round(),
    'serif': serif,
    'justify': justify,
    'margin': margin.name,
    'numbers': verseNumbers,
    'headings': headings,
    'lines': versePerLine,
    'notes': notes,
  });

  /// Reads [encode]'s form. Anything missing or damaged is the default.
  static ReadingStyle decode(Object? saved) {
    const standard = ReadingStyle();
    if (saved is! String) return standard;
    final Object? json;
    try {
      json = jsonDecode(saved);
    } on FormatException {
      return standard;
    }
    if (json is! Map<String, Object?>) return standard;
    final values = json;
    bool flag(String key, bool otherwise) {
      final value = values[key];
      return value is bool ? value : otherwise;
    }

    final spacing = json['spacing'];
    return ReadingStyle(
      spacing: spacing is int
          ? (spacing / 10).clamp(minSpacing, maxSpacing)
          : defaultSpacing,
      serif: flag('serif', false),
      justify: flag('justify', false),
      margin:
          TextMargin.values.asNameMap()[json['margin']] ?? TextMargin.normal,
      verseNumbers: flag('numbers', true),
      headings: flag('headings', true),
      versePerLine: flag('lines', false),
      notes: flag('notes', true),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReadingStyle && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}
