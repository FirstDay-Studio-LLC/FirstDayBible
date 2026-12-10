// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Finding a verse's Strong's-tagged words in the text the reader shows, so
// the numbers can be shown next to the words or the words underlined. No
// Flutter imports.

import 'tagged_text_format.dart';

/// How Strong's numbers are shown in the reading view.
enum StrongsDisplay {
  off('Off', 'Plain text'),
  words('Underlined words', 'Tap a word to see its Strong\'s number'),
  numbers('Numbers next to words', 'Tap a number to see its definition');

  const StrongsDisplay(this.label, this.description);

  final String label;
  final String description;
}

/// A stretch of verse text: either plain, or one tagged word.
class StrongsRun {
  const StrongsRun(this.text, [this.word]);

  final String text;

  /// The tagged word this text is, or null for plain text.
  final TaggedWord? word;

  @override
  bool operator ==(Object other) =>
      other is StrongsRun && other.text == text && other.word == word;

  @override
  int get hashCode => Object.hash(text, word);

  @override
  String toString() => word == null ? 'StrongsRun($text)' : 'StrongsRun($word)';
}

/// How many words ahead to look when a tagged word is not in the text (the
/// tagged edition and the bundled text can differ slightly).
const int _lookAhead = 3;

/// Splits [text], one piece of a verse, into plain and tagged runs, using
/// [words] (the verse's tagged words) from index [from]. A verse can be
/// split over several pieces (lines of poetry): pass the returned index as
/// [from] for the next piece. Joined, the runs' text is [text].
(List<StrongsRun>, int) alignTaggedWords(
  String text,
  List<TaggedWord> words,
  int from,
) {
  final lower = text.toLowerCase();
  final runs = <StrongsRun>[];
  var pos = 0;
  var i = from;
  while (i < words.length) {
    var found = -1;
    var index = i;
    for (var j = i; j < words.length && j <= i + _lookAhead; j++) {
      // Only skip ahead to a word that is long enough not to match by chance.
      if (j > i && words[j].text.length < 4) continue;
      found = _findWord(lower, words[j].text.toLowerCase(), pos);
      if (found >= 0) {
        index = j;
        break;
      }
    }
    if (found < 0) break;
    final end = found + words[index].text.length;
    if (found > pos) runs.add(StrongsRun(text.substring(pos, found)));
    runs.add(StrongsRun(text.substring(found, end), words[index]));
    pos = end;
    i = index + 1;
  }
  if (pos < text.length) runs.add(StrongsRun(text.substring(pos)));
  return (runs, i);
}

/// Where [word] starts in [text] at or after [from], as a whole word.
int _findWord(String text, String word, int from) {
  if (word.isEmpty) return -1;
  var at = text.indexOf(word, from);
  while (at >= 0) {
    final before = at == 0 ? '' : text[at - 1];
    final after = at + word.length >= text.length ? '' : text[at + word.length];
    if (!_isLetter(before) && !_isLetter(after)) return at;
    at = text.indexOf(word, at + 1);
  }
  return -1;
}

bool _isLetter(String c) =>
    c.isNotEmpty && RegExp(r"[\p{L}\p{N}'’]", unicode: true).hasMatch(c);

/// A Strong's number as shown next to a word: without its H or G and
/// leading zeros, such as `H0430` → `430`.
String shortStrong(String strong) =>
    strong.substring(1).replaceFirst(RegExp('^0+(?=.)'), '');
