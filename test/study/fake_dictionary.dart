// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/study/dictionary.dart';

/// A small made-up dictionary in the `#FDDICT1` format, for tests.
const String fakeDictionary =
    '#FDDICT1\ttest\n'
    '#title\tTest Dictionary\n'
    '#credit\tTest Dictionary, made up for tests.\n'
    'Aaron\tTest brother of {t:Moses|MOSES} ({r:Exod.6.20|Ex. 6:20}).'
    r'\nSecond paragraph about {r:1Macc.1.1|1 Macc. 1:1}.'
    '\n'
    'Moses\tTest leader, see {r:Exod.3|Ex. 3}.\n'
    'Bethel\tTest place.\n'
    'Abel\tFirst test person.\n'
    'Abel\tSecond test person.\n';

/// A [DictionaryLoader] that returns the fake dictionary.
Future<List<BibleDictionary>> fakeDictionaryLoader() async => [
  BibleDictionary.parse(fakeDictionary),
];

/// A second made-up dictionary, for tests that need more than one.
const String fakeSecondDictionary =
    '#FDDICT1\tsecond\n'
    '#title\tSecond Dictionary\n'
    '#credit\tSecond Dictionary, also made up.\n'
    'Bethel\tAnother test place.\n'
    'Bethlehem\tTest town.\n';

/// A [DictionaryLoader] that returns both fake dictionaries.
Future<List<BibleDictionary>> fakeTwoDictionaryLoader() async => [
  BibleDictionary.parse(fakeDictionary),
  BibleDictionary.parse(fakeSecondDictionary),
];
