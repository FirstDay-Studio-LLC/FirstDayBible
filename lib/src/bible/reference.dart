// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'books.dart';

/// The longest chapter in the Bible (Psalm 119) has 176 verses.
const int maxVerseNumber = 176;

/// A single verse, such as John 3:16.
class VerseRef implements Comparable<VerseRef> {
  const VerseRef(this.book, this.chapter, this.verse);

  final BibleBook book;
  final int chapter;
  final int verse;

  /// USFM-style code, such as `JHN.3.16`.
  String get code => '${book.code}.$chapter.$verse';

  /// Human label, such as `John 3:16`.
  String get label => '${book.name} $chapter:$verse';

  @override
  int compareTo(VerseRef other) {
    if (book.index != other.book.index) {
      return book.index.compareTo(other.book.index);
    }
    if (chapter != other.chapter) return chapter.compareTo(other.chapter);
    return verse.compareTo(other.verse);
  }

  @override
  bool operator ==(Object other) =>
      other is VerseRef &&
      other.book.code == book.code &&
      other.chapter == chapter &&
      other.verse == verse;

  @override
  int get hashCode => Object.hash(book.code, chapter, verse);

  @override
  String toString() => code;
}

/// A passage: a whole chapter, one verse, or a range of verses that may
/// cross chapters or books.
///
/// When [verse] is null the passage is the whole chapter [chapter] of
/// [book] (and [end] is null).
class Passage {
  const Passage._(this.book, this.chapter, this.verse, this.end);

  /// A whole chapter.
  const Passage.chapter(BibleBook book, int chapter)
    : this._(book, chapter, null, null);

  /// One verse, or a range from [start] to [end].
  Passage.verses(VerseRef start, [VerseRef? end])
    : this._(start.book, start.chapter, start.verse, end);

  final BibleBook book;
  final int chapter;
  final int? verse;
  final VerseRef? end;

  bool get isWholeChapter => verse == null;

  /// First verse, or null for a whole chapter.
  VerseRef? get start => verse == null ? null : VerseRef(book, chapter, verse!);

  /// Code in deep-link form, such as `JHN.3.16-18`, `PSA.23` or
  /// `ROM.8.28-ROM.9.5`.
  String get code {
    final first = '${book.code}.$chapter';
    if (verse == null) return first;
    final e = end;
    if (e == null || e == start) return '$first.$verse';
    if (e.book.code == book.code && e.chapter == chapter) {
      return '$first.$verse-${e.verse}';
    }
    return '$first.$verse-${e.code}';
  }

  /// Human label, such as `John 3:16-18` or `Psalms 23`.
  String get label {
    final first = '${book.name} $chapter';
    if (verse == null) return first;
    final e = end;
    if (e == null || e == start) return '$first:$verse';
    if (e.book.code == book.code && e.chapter == chapter) {
      return '$first:$verse-${e.verse}';
    }
    if (e.book.code == book.code) {
      return '$first:$verse-${e.chapter}:${e.verse}';
    }
    return '$first:$verse-${e.label}';
  }

  @override
  String toString() => code;

  /// Parses a passage code such as `JHN.3.16`, `JHN.3.16-18`, `PSA.23` or
  /// `ROM.8.28-ROM.9.5`. Book codes are case-insensitive.
  ///
  /// Returns null for anything malformed, unknown books, chapters outside
  /// the book, verse numbers outside 1-[maxVerseNumber], or a range that
  /// ends before it starts. Input longer than 40 characters is rejected, so
  /// untrusted input (deep links) is cheap to check.
  static Passage? tryParse(String input) {
    final text = input.trim();
    if (text.isEmpty || text.length > 40) return null;
    final dash = text.indexOf('-');
    final startPart = dash < 0 ? text : text.substring(0, dash);
    final endPart = dash < 0 ? null : text.substring(dash + 1);

    final startBits = startPart.split('.');
    if (startBits.length < 2 || startBits.length > 3) return null;
    final book = bookByCode(startBits[0]);
    final chapter = _number(startBits[1], book?.chapterCount ?? 0);
    if (book == null || chapter == null) return null;
    if (startBits.length == 2) {
      return endPart == null ? Passage.chapter(book, chapter) : null;
    }
    final verse = _number(startBits[2], maxVerseNumber);
    if (verse == null) return null;
    final start = VerseRef(book, chapter, verse);
    if (endPart == null) return Passage.verses(start);

    final VerseRef end;
    final endBits = endPart.split('.');
    if (endBits.length == 1) {
      final v = _number(endBits[0], maxVerseNumber);
      if (v == null) return null;
      end = VerseRef(book, chapter, v);
    } else if (endBits.length == 2) {
      final c = _number(endBits[0], book.chapterCount);
      final v = _number(endBits[1], maxVerseNumber);
      if (c == null || v == null) return null;
      end = VerseRef(book, c, v);
    } else if (endBits.length == 3) {
      final b = bookByCode(endBits[0]);
      final c = _number(endBits[1], b?.chapterCount ?? 0);
      final v = _number(endBits[2], maxVerseNumber);
      if (b == null || c == null || v == null) return null;
      end = VerseRef(b, c, v);
    } else {
      return null;
    }
    if (end.compareTo(start) < 0) return null;
    return Passage.verses(start, end);
  }

  static final RegExp _digits = RegExp(r'^[0-9]{1,3}$');

  static int? _number(String text, int max) {
    if (!_digits.hasMatch(text)) return null;
    final n = int.parse(text);
    return n >= 1 && n <= max ? n : null;
  }
}
