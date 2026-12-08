// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/plans/bundled_plans.dart';
import 'package:firstday_bible/src/plans/reading_plan.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/plan_definitions.dart';

void main() {
  final bsb = decodeBundledBible(
    File(BundledBible.bsb.assetPath).readAsBytesSync(),
  );

  test('every split plan has a bundled file', () {
    expect(
      BundledPlan.values.map((p) => p.id).toSet(),
      splitPlans.map((p) => p.id).toSet(),
    );
  });

  for (final def in splitPlans) {
    test('${def.id} matches tool/build_plans.dart output', () {
      final file = File('assets/plans/${def.id}.txt').readAsStringSync();
      expect(
        file,
        def.build(bsb).toText(),
        reason: 'Run: dart run tool/build_plans.dart',
      );
    });

    test('${def.id} reads every chapter once, in order', () {
      final plan = ReadingPlan.parse(
        File('assets/plans/${def.id}.txt').readAsStringSync(),
      );
      expect(plan.id, def.id);
      expect(plan.length, def.days);
      final chapters = [for (final day in plan.days) ...day];
      final expected = [
        for (final code in def.books)
          for (var c = 1; c <= bookByCode(code)!.chapterCount; c++) '$code.$c',
      ];
      expect(chapters.map((p) => p.code), expected);
      expect(plan.days.every((d) => d.isNotEmpty), isTrue);
    });
  }

  test('days of the year plan are reasonably even', () {
    final plan = splitPlans
        .firstWhere((p) => p.id == 'canonical-365')
        .build(bsb);
    final words = [
      for (final day in plan.days)
        day.fold<int>(0, (sum, p) => sum + wordCount(bsb, p)),
    ];
    final average = words.reduce((a, b) => a + b) / words.length;
    // Psalm 119 alone is longer than an average day; nothing else should be
    // far off.
    final longDays = words.where((w) => w > average * 1.6).length;
    expect(longDays, lessThanOrEqualTo(2));
  });
}
