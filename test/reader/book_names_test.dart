// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/reader/passage_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every short book name says which book it is', () {
    final names = [for (final b in bibleBooks) bookShortName(b)];
    expect(names.toSet(), hasLength(66), reason: 'no two alike');
    for (final n in names) {
      // three letters at least, not counting a number in front: "1 C" is no name
      expect(
        n.replaceFirst(RegExp(r'^[123] '), '').length,
        greaterThan(2),
        reason: n,
      );
    }
    expect(names, containsAll(['John', '1 Cor', '2 Cor', 'Phil', 'Phlm']));
  });
}
