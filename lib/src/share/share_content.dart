// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import '../bible/bible_text.dart';
import '../bible/books.dart';

/// The most verses one share image can hold, so the image stays readable
/// and a reasonable size.
const int maxShareVerses = 8;

/// What a share image shows.
sealed class ShareContent {
  const ShareContent();

  /// The words sent with the image, for apps that show text too.
  String get message;

  /// A file name for the image, without folders.
  String get fileName;
}

/// One or more verses of one chapter.
class VerseShare extends ShareContent {
  const VerseShare({
    required this.reference,
    required this.text,
    required this.translation,
  });

  /// Such as `John 3:16-18`.
  final String reference;

  /// The verses as plain text, unchanged except for line breaks.
  final String text;

  /// Short translation name such as `BSB`.
  final String translation;

  @override
  String get message => '"$text"\n$reference ($translation)';

  @override
  String get fileName => '${_safeName('$reference $translation')}.png';
}

/// One day of a reading plan.
class DayShare extends ShareContent {
  const DayShare({
    required this.planName,
    required this.day,
    required this.days,
    required this.passages,
    this.date,
  });

  final String planName;

  /// Day number, from 1.
  final int day;

  /// Days in the plan.
  final int days;

  /// Passage labels such as `Genesis 1-3`.
  final List<String> passages;

  /// A date label such as `Tue, Dec 8, 2026`, for plans that follow the
  /// calendar.
  final String? date;

  @override
  String get message =>
      "Today's reading in $planName, day $day of $days: "
      '${passages.join('; ')}';

  @override
  String get fileName => '${_safeName('$planName day $day')}.png';
}

final RegExp _breaks = RegExp('[$paragraphBreak$lineBreak]+ *');
final RegExp _unsafe = RegExp('[^A-Za-z0-9]+');

/// Letters and digits only, joined by `-`, so the name is a safe file name
/// on every phone.
String _safeName(String s) {
  final name = s.replaceAll(_unsafe, '-').replaceAll(RegExp('^-+|-+\$'), '');
  final short = name.length > 60 ? name.substring(0, 60) : name;
  return short.isEmpty ? 'FirstDay-Bible' : short;
}

/// Verse text as one line: paragraph and line breaks become spaces.
String plainVerseText(String text) => text.replaceAll(_breaks, ' ').trim();

/// The verses of [book] [chapter] from [first] to [last] in [bible], or
/// null when [first] isn't in the chapter. [last] is clamped to the
/// chapter and to [maxShareVerses] verses.
VerseShare? verseShareFor(
  BibleText bible,
  BibleBook book,
  int chapter, {
  required int first,
  int? last,
}) {
  final verses = bible.verses(book, chapter).toList();
  final start = verses.indexWhere((v) => v.first == first);
  if (start < 0) return null;
  final wanted = last ?? first;
  var end = start;
  while (end + 1 < verses.length &&
      end + 1 - start < maxShareVerses &&
      verses[end + 1].first <= wanted) {
    end++;
  }
  final picked = verses.sublist(start, end + 1);
  final text = picked.map((v) => plainVerseText(v.text)).join(' ');
  final verseLabel = picked.length == 1
      ? picked.first.number
      : '${picked.first.first}-${picked.last.number.split('-').last}';
  return VerseShare(
    reference: '${book.name} $chapter:$verseLabel',
    text: text,
    translation: bible.abbreviation,
  );
}

/// The last verse number that [verseShareFor] could reach from [first].
int lastShareableVerse(
  BibleText bible,
  BibleBook book,
  int chapter,
  int first,
) {
  final verses = bible.verses(book, chapter).toList();
  final start = verses.indexWhere((v) => v.first == first);
  if (start < 0) return first;
  final end = (start + maxShareVerses - 1).clamp(start, verses.length - 1);
  return verses[end].first;
}
