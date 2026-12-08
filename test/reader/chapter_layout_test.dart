// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/reader/chapter_layout.dart';
import 'package:flutter_test/flutter_test.dart';

/// Writes blocks as plain text: `[n]` for verse numbers, `# ` for headings,
/// `~ ` for psalm titles, one block per line, `|` for poetry line breaks.
String describe(List<ChapterBlock> blocks) => [
  for (final b in blocks)
    switch (b) {
      HeadingBlock(:final text, isPsalmTitle: true) => '~ $text',
      HeadingBlock(:final text) => '# $text',
      ParagraphBlock(:final pieces) =>
        pieces
            .map(
              (p) => switch (p) {
                VerseNumberPiece(:final number) => '[$number]',
                TextPiece(:final text) => text.replaceAll('\n', '|'),
              },
            )
            .join(),
    },
].join('\n');

void main() {
  test('verses run together in one paragraph with spaces', () {
    final blocks = layoutChapter(const [
      Verse('1', 'One.'),
      Verse('2', 'Two.'),
    ]);
    expect(describe(blocks), '[1]One. [2]Two.');
  });

  test('headings and paragraph breaks start new blocks', () {
    final blocks = layoutChapter(const [
      Heading('Start'),
      Verse('1', 'One a.${paragraphBreak}One b.'),
      Verse('2', '${paragraphBreak}Two.'),
      Heading('Song', isPsalmTitle: true),
      Verse('3', 'Three.'),
    ]);
    expect(
      describe(blocks),
      '# Start\n[1]One a.\nOne b.\n[2]Two.\n~ Song\n[3]Three.',
    );
  });

  test('poetry lines break inside a paragraph and keep indentation', () {
    final blocks = layoutChapter(const [
      Verse('1', '${lineBreak}Line a,$lineBreak line b.'),
      Verse('2', '${lineBreak}Line c.'),
    ]);
    expect(describe(blocks), '[1]Line a,| line b.|[2]Line c.');
  });

  test('a verse with no text still shows its number', () {
    final blocks = layoutChapter(const [Verse('1', 'One.'), Verse('2', '')]);
    expect(describe(blocks), '[1]One. [2]');
  });

  test('an empty chapter has no blocks', () {
    expect(layoutChapter(const []), isEmpty);
  });

  test('text pieces know their verse; the gap belongs to the verse before', () {
    final blocks = layoutChapter(const [
      Verse('1', 'One.'),
      Verse('2', 'Two.'),
    ]);
    final pieces = (blocks.single as ParagraphBlock).pieces
        .whereType<TextPiece>()
        .map((p) => '${p.verse}:${p.text}');
    expect(pieces, ['1:One. ', '2:Two.']);
  });
}
