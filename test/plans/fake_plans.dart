// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/plans/reading_plan.dart';

/// A small made-up plan over the chapters in the fake Bible.
const String fakePlanSource =
    '$planFileMagic\ttest-plan\tTest plan\n'
    '#description\tA plan for tests.\n'
    'D\tGEN.1-2\n'
    'D\tJHN.1 JHN.3.16\n'
    'D\tJUD.1\n';

Future<List<ReadingPlan>> fakePlanLoader() =>
    Future.value([ReadingPlan.parse(fakePlanSource)]);
