// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/study/lexicon.dart';

/// Small made-up lexicons in the `#FDLEX1` format, for tests.
const String fakeGreekLexicon =
    '#FDLEX1\tgreek\n'
    '#licence\tCC BY 4.0\n'
    'G0026\tG0026\tἀγάπη\tagapē\tG:N-F\tlove\t'
    r'Test definition of love.\nSecond line, see G5368.'
    '\n'
    'G5368\tG5368\tφιλέω\tphileō\tG:V\tto love\tTest definition two.\n'
    'G2316\tG2316\tθεός\ttheos\tG:N-M\tGod\tTest definition three.\n';

const String fakeHebrewLexicon =
    '#FDLEX1\thebrew\n'
    'H0001G\tH0001\tאָב\tav\tH:N-M\tfather\tTest father.\n'
    'H0001H\tH0001\tאָב\tav\tH:N-M\t(Huram)-abi\tTest name, see H2438H.\n'
    'H2438H\tH2438\tחִירָם\tHiram\tN:N-M-P\tHiram\tTest Hiram.\n'
    'H0430G\tH0430\tאֱלֹהִים\telohim\tH:N-M\tGod\tTest God.\n';

/// A [LexiconLoader] that returns the fake lexicons.
Future<Lexicon> fakeLexiconLoader(LexiconLanguage language) async =>
    Lexicon.parse(switch (language) {
      LexiconLanguage.greek => fakeGreekLexicon,
      LexiconLanguage.hebrew => fakeHebrewLexicon,
    });
