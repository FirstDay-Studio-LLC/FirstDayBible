// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/services.dart';

import 'reading_plan.dart';

/// A reading plan bundled with the app, built by tool/build_plans.dart.
enum BundledPlan {
  canonical365('canonical-365'),
  newTestament90('new-testament-90'),
  oldTestament180('old-testament-180'),
  gospels30('gospels-30');

  const BundledPlan(this.id);

  final String id;

  String get assetPath => 'assets/plans/$id.txt';
}

/// Loads a bundled plan from the app's assets.
Future<ReadingPlan> loadBundledPlan(
  BundledPlan plan, {
  AssetBundle? bundle,
}) async {
  final text = await (bundle ?? rootBundle).loadString(plan.assetPath);
  return ReadingPlan.parse(text);
}

/// Loads every bundled plan, in [BundledPlan] order.
Future<List<ReadingPlan>> loadBundledPlans({AssetBundle? bundle}) =>
    Future.wait([
      for (final p in BundledPlan.values) loadBundledPlan(p, bundle: bundle),
    ]);
