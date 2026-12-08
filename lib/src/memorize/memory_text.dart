// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:math';

import 'package:flutter/foundation.dart';

/// How much of a verse is hidden while practicing it. Each step hides the
/// words of the step before and more, so the verse fades out gradually.
enum MemoryLevel {
  read('Read it through', 0),
  some('A few words hidden', 0.25),
  half('Half the words hidden', 0.5),
  most('Most words hidden', 0.75),
  firstLetters('First letters only', 1),
  blank('Say it from memory', 1);

  const MemoryLevel(this.label, this.hiddenShare);

  final String label;

  /// Share of the words hidden, from 0 to 1.
  final double hiddenShare;

  /// Whether a hidden word still shows its first letter.
  bool get showsFirstLetter => this == firstLetters;

  /// The next harder or easier step, or null at either end.
  MemoryLevel? get harder =>
      index + 1 < values.length ? values[index + 1] : null;
  MemoryLevel? get easier => index > 0 ? values[index - 1] : null;

  /// The level saved as [index], or [read] for anything else.
  static MemoryLevel fromIndex(Object? index) =>
      index is int && index >= 0 && index < values.length
      ? values[index]
      : read;
}

/// One word of a verse as shown while practicing: [lead] and [trail] are
/// punctuation around the word, which is never hidden.
@immutable
class MemoryWord {
  const MemoryWord(this.lead, this.word, this.trail, {required this.hidden});

  final String lead;
  final String word;
  final String trail;

  /// Whether the word is hidden at the current level.
  final bool hidden;

  /// The word as shown: itself, or a blank of about the same length
  /// (keeping the first letter when [firstLetter] is true).
  String shown({required bool firstLetter}) {
    if (!hidden) return '$lead$word$trail';
    final runes = word.runes;
    final length = runes.length.clamp(2, 12);
    final blank = firstLetter
        ? '${String.fromCharCode(runes.first)}${'_' * (length - 1)}'
        : '_' * length;
    return '$lead$blank$trail';
  }
}

final RegExp _wordParts = RegExp(
  r'^([^\p{L}\p{N}]*)(.*?)([^\p{L}\p{N}]*)$',
  unicode: true,
);
final RegExp _hasLetter = RegExp(r'[\p{L}\p{N}]', unicode: true);
final RegExp _space = RegExp(r'\s+');

/// Splits plain verse text into words with their punctuation.
List<(String, String, String)> splitWords(String text) => [
  for (final piece in text.split(_space))
    if (piece.isNotEmpty) _parts(piece),
];

(String, String, String) _parts(String piece) {
  if (!_hasLetter.hasMatch(piece)) return (piece, '', '');
  final m = _wordParts.firstMatch(piece)!;
  return (m[1]!, m[2]!, m[3]!);
}

/// A number from [key] that is the same on every phone and every run, so a
/// verse hides the same words each time it is practiced.
int stableSeed(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

/// The words of [text] with the ones hidden at [level] marked. Which words
/// are hidden depends only on [seed], and each level hides every word that
/// the level before it hid.
List<MemoryWord> hideWords(String text, MemoryLevel level, {int seed = 0}) {
  final parts = splitWords(text);
  final wordIndexes = [
    for (var i = 0; i < parts.length; i++)
      if (parts[i].$2.isNotEmpty) i,
  ]..shuffle(Random(seed));
  final hideCount = (wordIndexes.length * level.hiddenShare).ceil();
  final hidden = wordIndexes.take(hideCount).toSet();
  return [
    for (var i = 0; i < parts.length; i++)
      MemoryWord(
        parts[i].$1,
        parts[i].$2,
        parts[i].$3,
        hidden: hidden.contains(i),
      ),
  ];
}

/// Longest typed answer checked, in characters.
const int maxRecitationLength = 4000;

/// A word compared loosely: lower case, without punctuation or
/// apostrophes.
String normalizeWord(String word) =>
    word.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// How a typed answer compares with the verse.
@immutable
class RecitationResult {
  const RecitationResult(this.words, this.matched, this.extra);

  /// Each word of the verse and whether it was typed, in order.
  final List<(MemoryWord, bool)> words;

  /// Verse words typed correctly and in order.
  final int matched;

  /// Typed words that aren't in the verse at that place.
  final int extra;

  /// Number of words in the verse.
  int get total => words.length;

  /// Share of the verse typed correctly, from 0 to 1, less a little for
  /// extra words.
  double get score {
    if (total == 0) return 0;
    return ((matched - extra * 0.5) / total).clamp(0, 1).toDouble();
  }

  /// Whole percentage of [score].
  int get percent => (score * 100).round();
}

/// Compares what was typed with [verse], word by word, in order. Case and
/// punctuation don't matter. Uses the longest run of words in common, so a
/// missed or extra word only costs that word.
RecitationResult checkRecitation(String verse, String typed) {
  final words = [
    for (final w in hideWords(verse, MemoryLevel.read))
      if (normalizeWord(w.word).isNotEmpty) w,
  ];
  final clipped = typed.length > maxRecitationLength
      ? typed.substring(0, maxRecitationLength)
      : typed;
  final said = [
    for (final w in clipped.split(_space))
      if (normalizeWord(w) case final n when n.isNotEmpty) n,
  ];
  final want = [for (final w in words) normalizeWord(w.word)];

  // Longest common subsequence table, filled from the end.
  final rows = want.length + 1;
  final cols = said.length + 1;
  final table = List.generate(rows, (_) => List<int>.filled(cols, 0));
  for (var i = want.length - 1; i >= 0; i--) {
    for (var j = said.length - 1; j >= 0; j--) {
      table[i][j] = want[i] == said[j]
          ? table[i + 1][j + 1] + 1
          : max(table[i + 1][j], table[i][j + 1]);
    }
  }
  final got = List<bool>.filled(want.length, false);
  var i = 0;
  var j = 0;
  while (i < want.length && j < said.length) {
    if (want[i] == said[j]) {
      got[i] = true;
      i++;
      j++;
    } else if (table[i + 1][j] >= table[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  final matched = table[0][0];
  return RecitationResult(
    [for (var k = 0; k < words.length; k++) (words[k], got[k])],
    matched,
    said.length - matched,
  );
}
