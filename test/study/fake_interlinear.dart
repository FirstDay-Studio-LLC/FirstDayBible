// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/study/interlinear.dart';

/// A small made-up interlinear in the `#FDINT1` format, for tests. The
/// glosses are placeholders.
const String fakeInterlinearSource =
    '#FDINT1\tgreek-nt\n'
    '#licence\tCC BY 4.0\n'
    '@JHN\t3\n'
    '=16\n'
    'N\tοὕτως\thoutōs\tthus-test\tG3779\tADV\n'
    'N\tθεὸς\ttheos\tGod-test\tG2316\tN-NSM-T\n'
    'K\tἀγάπη\tagapē\tkjv-only-test\tG0026\tN-NSF\n'
    'N\tκἀγώ\tkagō\tand-I-test\tG2532+G1473\tCONJ+P-1NS\n'
    '=17\n'
    'K\tμόνον\tmonon\tonly-kjv-verse\tG3440\tADV\n'
    '@JHN\t4\n'
    '=1\n'
    'N\tὡς\thōs\twhen-test\tG5613\tADV\n';

/// A small made-up Hebrew interlinear, for tests. The glosses are
/// placeholders.
const String fakeHebrewInterlinearSource =
    '#FDINT1\thebrew-ot\n'
    '#licence\tCC BY 4.0\n'
    '@GEN\t1\n'
    '=1\n'
    'M\tבְּרֵאשִׁ֖ית\tbe.re.Shit\tin-beginning-test\tH9003+H7225G\tHR+HNcfsa\n'
    'M\tאֱלֹהִ֑ים\t\'E.lo.Him\tGod-hebrew-test\tH0430G\tHNcmpa\n'
    '@PSA\t3\n'
    '=0\n'
    'M\tמִזְמ֥וֹר\tmiz.Mor\tpsalm-test\tH4210\tHNcmsa\n'
    '=1\n'
    'M\tיְהוָ֗ה\tYah.weh\tLORD-test\tH3068G\tHNpm\n';

/// An [InterlinearLoader] that returns [fakeInterlinearSource] for the New
/// Testament and [fakeHebrewInterlinearSource] for the Old.
Future<Interlinear> fakeInterlinearLoader(Testament testament) async =>
    Interlinear.parse(
      testament == Testament.old
          ? fakeHebrewInterlinearSource
          : fakeInterlinearSource,
    );
