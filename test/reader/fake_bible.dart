// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';

/// A tiny made-up Bible file for tests. The words are placeholders, not
/// Bible text.
String fakeBibleSource(String abbreviation) => [
  '$bibleFileMagic\t$abbreviation\tTest $abbreviation',
  'B\tGEN',
  'C\t1',
  'H\tFirst heading',
  'V\t1\t$abbreviation alpha one.',
  'V\t2\tBeta two.${paragraphBreak}Gamma two.',
  'C\t2',
  'V\t1\tGenesis two one.',
  'B\tJHN',
  'C\t1',
  'V\t1\tJohn one one.',
  'C\t2',
  'V\t1\tJohn two one.',
  'C\t3',
  'V\t16\tJohn three sixteen.',
  'B\tJUD',
  'C\t1',
  'V\t1\tJude one.',
].join('\n');

/// Loads [fakeBibleSource] for any translation, counting calls.
class FakeBibleLoader {
  final List<BundledBible> calls = [];

  Future<BibleText> call(BundledBible bible) {
    calls.add(bible);
    return Future.value(BibleText.parse(fakeBibleSource(bible.abbreviation)));
  }
}
