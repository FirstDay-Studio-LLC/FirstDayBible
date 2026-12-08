// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/study/interlinear.dart';
import 'package:firstday_bible/src/study/strong_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final greek = decodeBundledInterlinear(
    File(interlinearAssetPath(Testament.newTestament)).readAsBytesSync(),
  );
  final hebrew = decodeBundledInterlinear(
    File(interlinearAssetPath(Testament.old)).readAsBytesSync(),
  );

  StrongResults search(Interlinear i, String q) =>
      searchStrong(i, StrongQuery.parse(q)!, books: bibleBooks);

  test('finds common words in the bundled interlinears', () {
    final love = search(greek, 'G26');
    expect(love.verseTotal, greaterThan(100));
    expect(love.hits.any((h) => h.label == '1 John 4:8'), isTrue);

    final god = search(hebrew, 'H430');
    expect(god.verseTotal, greaterThan(2000));
    expect(god.hits.first.label, 'Genesis 1:1');
    expect(god.hits, hasLength(maxStrongResults));
    expect(god.isTruncated, isTrue);
  });

  test('a lettered number finds only that word', () {
    final son = search(hebrew, 'H1121A').wordTotal;
    final all = search(hebrew, 'H1121').wordTotal;
    expect(son, greaterThan(0));
    expect(all, greaterThan(son));
  });

  test('searching a whole testament is quick', () {
    final watch = Stopwatch()..start();
    search(hebrew, 'H3068');
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });
}
