// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/share/share_content.dart';
import 'package:flutter_test/flutter_test.dart';

import '../reader/fake_bible.dart';

void main() {
  final bible = BibleText.parse(fakeBibleSource('BSB'));
  final genesis = bookByCode('GEN')!;
  final john = bookByCode('JHN')!;

  test('one verse keeps its words and names the translation', () {
    final share = verseShareFor(bible, john, 3, first: 16)!;
    expect(share.reference, 'John 3:16');
    expect(share.text, 'John three sixteen.');
    expect(share.translation, 'BSB');
    expect(share.message, '"John three sixteen."\nJohn 3:16 (BSB)');
    expect(share.fileName, 'John-3-16-BSB.png');
  });

  test('a range joins verses and turns breaks into spaces', () {
    final share = verseShareFor(bible, genesis, 1, first: 1, last: 2)!;
    expect(share.reference, 'Genesis 1:1-2');
    expect(share.text, 'BSB alpha one. Beta two. Gamma two.');
  });

  test('the range stops at the end of the chapter', () {
    final share = verseShareFor(bible, genesis, 1, first: 2, last: 40)!;
    expect(share.reference, 'Genesis 1:2');
    expect(lastShareableVerse(bible, genesis, 1, 1), 2);
  });

  test('a verse that is not there gives null', () {
    expect(verseShareFor(bible, genesis, 1, first: 9), isNull);
    expect(verseShareFor(bible, genesis, 50, first: 1), isNull);
  });

  test('no more than maxShareVerses verses go on one image', () {
    final source = [
      '$bibleFileMagic\tTST\tTest',
      'B\tPSA',
      'C\t1',
      for (var v = 1; v <= 20; v++) 'V\t$v\tWord $v.',
    ].join('\n');
    final long = BibleText.parse(source);
    final psalms = bookByCode('PSA')!;
    final share = verseShareFor(long, psalms, 1, first: 3, last: 20)!;
    expect(share.reference, 'Psalms 1:3-${3 + maxShareVerses - 1}');
    expect(lastShareableVerse(long, psalms, 1, 3), 3 + maxShareVerses - 1);
  });

  test('joined verse numbers are kept in the reference', () {
    final source = [
      '$bibleFileMagic\tTST\tTest',
      'B\tGEN',
      'C\t1',
      'V\t1-2\tJoined.',
      'V\t3\tThird.',
    ].join('\n');
    final joined = BibleText.parse(source);
    final genesis = bookByCode('GEN')!;
    expect(
      verseShareFor(joined, genesis, 1, first: 1)!.reference,
      'Genesis 1:1-2',
    );
    expect(
      verseShareFor(joined, genesis, 1, first: 1, last: 3)!.reference,
      'Genesis 1:1-3',
    );
  });

  test('day share text and a safe file name', () {
    const share = DayShare(
      planName: 'New Testament in 90 days',
      day: 5,
      days: 90,
      passages: ['Matthew 13-14', 'Matthew 15:1-20'],
      date: 'Tue, Dec 8, 2026',
    );
    expect(
      share.message,
      "Today's reading in New Testament in 90 days, day 5 of 90: "
      'Matthew 13-14; Matthew 15:1-20',
    );
    expect(share.fileName, 'New-Testament-in-90-days-day-5.png');
    expect(
      const DayShare(planName: '../..', day: 1, days: 1, passages: []).fileName,
      'day-1.png',
    );
  });
}
