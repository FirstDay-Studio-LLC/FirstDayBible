// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import '../bible/bible_text.dart';

/// One block of a laid-out chapter: a heading or a paragraph.
sealed class ChapterBlock {
  const ChapterBlock();
}

/// A section heading or psalm title.
class HeadingBlock extends ChapterBlock {
  const HeadingBlock(this.text, {this.isPsalmTitle = false});

  final String text;
  final bool isPsalmTitle;
}

/// A paragraph or poetry stanza: verse numbers and text, in order.
class ParagraphBlock extends ChapterBlock {
  const ParagraphBlock(this.pieces);

  final List<ParagraphPiece> pieces;
}

/// Part of a paragraph.
sealed class ParagraphPiece {
  const ParagraphPiece();
}

/// The number shown before a verse.
class VerseNumberPiece extends ParagraphPiece {
  const VerseNumberPiece(this.number);

  final String number;
}

/// Text. May contain `\n` (a poetry line break) followed by em spaces
/// (poetry indentation).
class TextPiece extends ParagraphPiece {
  const TextPiece(this.text, {this.verse, this.notes = const []});

  final String text;

  /// Number of the verse the text belongs to, so a tap on it can select
  /// that verse.
  final String? verse;

  /// Notes in this text, in order, each with its place in [text].
  final List<(int, VerseNote)> notes;
}

final RegExp _breaks = RegExp('([$paragraphBreak$lineBreak])( *)');

/// Turns the items of a chapter into headings and paragraphs, following
/// the [paragraphBreak] and [lineBreak] marks inside verse text.
///
/// With [versePerLine] every verse starts a new paragraph, and with [notes]
/// the marks of footnotes and cross references are kept.
List<ChapterBlock> layoutChapter(
  List<ChapterItem> items, {
  bool versePerLine = false,
  bool notes = false,
}) {
  final blocks = <ChapterBlock>[];
  var pieces = <ParagraphPiece>[];
  String? verse;

  void flush() {
    if (pieces.isNotEmpty) {
      blocks.add(ParagraphBlock(pieces));
      pieces = [];
    }
  }

  void addText(String text, [List<(int, VerseNote)> marks = const []]) {
    if (text.isEmpty) return;
    final last = pieces.isEmpty ? null : pieces.last;
    if (last is TextPiece && last.verse == verse) {
      pieces[pieces.length - 1] = TextPiece(
        last.text + text,
        verse: verse,
        notes: [
          ...last.notes,
          for (final (at, note) in marks) (last.text.length + at, note),
        ],
      );
    } else {
      pieces.add(TextPiece(text, verse: verse, notes: marks));
    }
  }

  void addVerseNumber(String number) {
    final last = pieces.isEmpty ? null : pieces.last;
    if (last is TextPiece &&
        !last.text.endsWith(' ') &&
        !last.text.endsWith('\n') &&
        !last.text.endsWith(' ')) {
      // The space belongs to the verse before, so a highlight on the next
      // verse doesn't start with it.
      pieces[pieces.length - 1] = TextPiece(
        '${last.text} ',
        verse: last.verse,
        notes: last.notes,
      );
    }
    pieces.add(VerseNumberPiece(number));
  }

  for (final item in items) {
    switch (item) {
      case Heading():
        flush();
        verse = null;
        blocks.add(HeadingBlock(item.text, isPsalmTitle: item.isPsalmTitle));
      case Verse():
        if (versePerLine) flush();
        verse = item.number;
        final marks = notes ? item.notes : const <VerseNote>[];
        var nextMark = 0;
        var numberPending = true;
        var position = 0;
        // [start] is where the segment is in the verse's text.
        void addSegment(String segment, int start) {
          if (segment.isEmpty) return;
          if (numberPending) {
            addVerseNumber(item.number);
            numberPending = false;
          }
          final here = <(int, VerseNote)>[];
          while (nextMark < marks.length &&
              marks[nextMark].offset <= start + segment.length) {
            final at = marks[nextMark].offset - start;
            here.add((at < 0 ? 0 : at, marks[nextMark]));
            nextMark++;
          }
          addText(segment, here);
        }

        for (final m in _breaks.allMatches(item.text)) {
          addSegment(item.text.substring(position, m.start), position);
          position = m.end;
          if (m[1] == paragraphBreak) {
            flush();
            addText(m[2]!);
          } else {
            addText(pieces.isEmpty ? m[2]! : '\n${m[2]}');
          }
        }
        addSegment(item.text.substring(position), position);
        if (numberPending) addVerseNumber(item.number);
    }
  }
  flush();
  return blocks;
}
