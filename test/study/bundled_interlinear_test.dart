// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/study/interlinear.dart';
import 'package:firstday_bible/src/study/lexicon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final interlinear = decodeBundledInterlinear(
    File(interlinearAssetPath(Testament.newTestament)).readAsBytesSync(),
  );
  final hebrew = decodeBundledInterlinear(
    File(interlinearAssetPath(Testament.old)).readAsBytesSync(),
  );

  test('the Greek New Testament is complete and credited', () {
    expect(interlinear.chapterCount, 260);
    expect(interlinear.meta['licence'], startsWith('CC BY 4.0'));
    expect(interlinear.meta['credit'], contains('STEP Bible'));
    expect(interlinear.meta['credit'], contains('Tyndale House'));
    expect(
      interlinear.meta['source'],
      startsWith('https://raw.githubusercontent.com/STEPBible/'),
    );
    for (final book in bibleBooks) {
      final first = interlinear.chapter(book.code, 1);
      if (book.testament == Testament.old) {
        expect(first, isEmpty, reason: book.code);
        continue;
      }
      for (var c = 1; c <= book.chapterCount; c++) {
        expect(
          interlinear.chapter(book.code, c),
          isNotEmpty,
          reason: '${book.code} $c',
        );
      }
      expect(
        interlinear.chapter(book.code, book.chapterCount + 1),
        isEmpty,
        reason: book.code,
      );
    }
  });

  test('John 3:16 reads as expected', () {
    final verse = interlinear
        .chapter('JHN', 3)
        .firstWhere((v) => v.verse == 16);
    final words = verse.wordsFor(traditional: false);
    expect(words.first.original, 'οὕτως');
    final god = words.firstWhere((w) => w.strongs.contains('G2316'));
    expect(foldForSearch(god.original), foldForSearch('θεὸς'));
    expect(god.english, 'God');
    expect(god.grammarText, startsWith('noun, nominative singular'));
  });

  test("every Strong's number is well formed", () {
    final pattern = RegExp(r'^G\d{4,5}[A-Za-z]?$');
    var words = 0;
    for (final book in bibleBooks.where(
      (b) => b.testament == Testament.newTestament,
    )) {
      for (var c = 1; c <= book.chapterCount; c++) {
        for (final verse in interlinear.chapter(book.code, c)) {
          for (final w in verse.words) {
            words++;
            expect(w.strongs.every(pattern.hasMatch), isTrue);
            expect(w.strongs.length, w.grammar.length);
            expect(w.original, isNotEmpty);
          }
        }
      }
    }
    expect(words, greaterThan(130000));
  });

  test('the Hebrew Old Testament is complete and credited', () {
    expect(hebrew.chapterCount, 929);
    expect(hebrew.meta['licence'], startsWith('CC BY 4.0'));
    expect(hebrew.meta['credit'], contains('STEP Bible'));
    expect(
      hebrew.meta['source'],
      startsWith('https://raw.githubusercontent.com/STEPBible/'),
    );
    final pattern = RegExp(r'^H\d{4}[A-Za-z]?$');
    var words = 0;
    for (final book in bibleBooks) {
      if (book.testament == Testament.newTestament) {
        expect(hebrew.chapter(book.code, 1), isEmpty, reason: book.code);
        continue;
      }
      for (var c = 1; c <= book.chapterCount; c++) {
        final verses = hebrew.chapter(book.code, c);
        expect(verses, isNotEmpty, reason: '${book.code} $c');
        for (final verse in verses) {
          for (final w in verse.words) {
            words++;
            expect(w.source, WordSource.masoretic);
            expect(w.strongs.every(pattern.hasMatch), isTrue);
            expect(w.strongs.length, w.grammar.length);
            expect(w.original, isNotEmpty);
          }
        }
      }
    }
    expect(words, greaterThan(300000));
  });

  test('Genesis 1:1 and a psalm title read as expected', () {
    final words = hebrew.chapter('GEN', 1).first.words;
    expect(words[1].english, 'he created');
    expect(words[1].strongs, ['H1254A']);
    expect(words[2].english, 'God');
    expect(words[2].grammarText, 'noun, masculine plural absolute');
    final psalm3 = hebrew.chapter('PSA', 3);
    expect(psalm3.first.verse, 0);
    expect(psalm3.last.verse, 8);
  });
}
