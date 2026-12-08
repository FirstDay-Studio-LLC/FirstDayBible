// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Checks the real cross reference file. It is built by
// tool/build_cross_references.dart and not committed, so these tests are
// skipped when it has not been built (the Cross reference data workflow
// builds it first).

import 'dart:convert';
import 'dart:io';

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/study/cross_reference_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final file = File('assets/crossrefs/openbible.fdx.gz');
  final skip = file.existsSync() ? false : 'cross reference file not built';

  test('real cross reference file reads and covers the Bible', () {
    final refs = CrossReferences.parse(
      utf8.decode(gzip.decode(file.readAsBytesSync())),
    );
    expect(refs.verseCount, greaterThan(25000));
    expect(refs.meta['licence'], contains('CC BY 4.0'));
    expect(refs.meta['credit'], contains('OpenBible.info'));
    for (final ref in [
      VerseRef(bookByCode('GEN')!, 1, 1),
      VerseRef(bookByCode('PSA')!, 23, 1),
      VerseRef(bookByCode('JHN')!, 3, 16),
      VerseRef(bookByCode('REV')!, 22, 21),
    ]) {
      expect(refs.forVerse(ref), isNotEmpty, reason: ref.code);
    }
  }, skip: skip);
}
