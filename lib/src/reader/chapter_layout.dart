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
  const TextPiece(this.text);

  final String text;
}

final RegExp _breaks = RegExp('([$paragraphBreak$lineBreak])( *)');

/// Turns the items of a chapter into headings and paragraphs, following
/// the [paragraphBreak] and [lineBreak] marks inside verse text.
List<ChapterBlock> layoutChapter(List<ChapterItem> items) {
  final blocks = <ChapterBlock>[];
  var pieces = <ParagraphPiece>[];

  void flush() {
    if (pieces.isNotEmpty) {
      blocks.add(ParagraphBlock(pieces));
      pieces = [];
    }
  }

  void addText(String text) {
    if (text.isEmpty) return;
    final last = pieces.isEmpty ? null : pieces.last;
    if (last is TextPiece) {
      pieces[pieces.length - 1] = TextPiece(last.text + text);
    } else {
      pieces.add(TextPiece(text));
    }
  }

  void addVerseNumber(String number) {
    final last = pieces.isEmpty ? null : pieces.last;
    if (last is TextPiece &&
        !last.text.endsWith(' ') &&
        !last.text.endsWith('\n') &&
        !last.text.endsWith(' ')) {
      addText(' ');
    }
    pieces.add(VerseNumberPiece(number));
  }

  for (final item in items) {
    switch (item) {
      case Heading():
        flush();
        blocks.add(HeadingBlock(item.text, isPsalmTitle: item.isPsalmTitle));
      case Verse():
        var numberPending = true;
        var position = 0;
        void addSegment(String segment) {
          if (segment.isEmpty) return;
          if (numberPending) {
            addVerseNumber(item.number);
            numberPending = false;
          }
          addText(segment);
        }

        for (final m in _breaks.allMatches(item.text)) {
          addSegment(item.text.substring(position, m.start));
          position = m.end;
          if (m[1] == paragraphBreak) {
            flush();
            addText(m[2]!);
          } else {
            addText(pieces.isEmpty ? m[2]! : '\n${m[2]}');
          }
        }
        addSegment(item.text.substring(position));
        if (numberPending) addVerseNumber(item.number);
    }
  }
  flush();
  return blocks;
}
