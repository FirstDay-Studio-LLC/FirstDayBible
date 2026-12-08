// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/plans/plan_builder.dart';
import 'package:firstday_bible/src/plans/reading_plan.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_plans.dart';

void main() {
  group('ReadingPlan.parse', () {
    test('reads days, chapter runs and verse ranges', () {
      final plan = ReadingPlan.parse(fakePlanSource);
      expect(plan.id, 'test-plan');
      expect(plan.name, 'Test plan');
      expect(plan.description, 'A plan for tests.');
      expect(plan.length, 3);
      expect(plan.days[0].map((p) => p.code), ['GEN.1', 'GEN.2']);
      expect(plan.days[1].map((p) => p.code), ['JHN.1', 'JHN.3.16']);
      expect(plan.chapterCount, 5);
    });

    test('toText round-trips and joins chapter runs', () {
      final plan = ReadingPlan.parse(fakePlanSource);
      expect(plan.toText(), fakePlanSource);
      expect(ReadingPlan.parse(plan.toText()).days, hasLength(3));
    });

    test('ignores unknown header lines', () {
      final plan = ReadingPlan.parse('$fakePlanSource#future\tsomething\n');
      expect(plan.length, 3);
    });

    for (final bad in <String, String>{
      'no magic': 'PLAN\tx\tY\nD\tGEN.1',
      'bad id': '$planFileMagic\tBad Id\tY\nD\tGEN.1',
      'empty name': '$planFileMagic\tx\t \nD\tGEN.1',
      'no days': '$planFileMagic\tx\tY\n',
      'bad passage': '$planFileMagic\tx\tY\nD\tXYZ.1',
      'chapter out of book': '$planFileMagic\tx\tY\nD\tJUD.2',
      'backward run': '$planFileMagic\tx\tY\nD\tGEN.3-1',
      'run past book': '$planFileMagic\tx\tY\nD\tRUT.1-5',
      'empty day': '$planFileMagic\tx\tY\nD\t ',
      'unknown record': '$planFileMagic\tx\tY\nD\tGEN.1\nX\tGEN.2',
      'too many passages': '$planFileMagic\tx\tY\nD\tPSA.1-41',
    }.entries) {
      test('rejects ${bad.key}', () {
        expect(() => ReadingPlan.parse(bad.value), throwsFormatException);
      });
    }

    test('rejects too many days and oversized files', () {
      final many = StringBuffer('$planFileMagic\tx\tY\n');
      for (var i = 0; i <= maxPlanDays; i++) {
        many.writeln('D\tGEN.1');
      }
      expect(() => ReadingPlan.parse(many.toString()), throwsFormatException);
      expect(
        () => ReadingPlan.parse(
          '$planFileMagic\tx\tY\n${'#' * maxPlanFileLength}',
        ),
        throwsFormatException,
      );
    });
  });

  test('describeReadings joins chapter runs', () {
    final plan = ReadingPlan.parse(fakePlanSource);
    expect(describeReadings(plan.days[0]), 'Genesis 1-2');
    expect(describeReadings(plan.days[1]), 'John 1, John 3:16');
  });

  group('splitIntoDays', () {
    final ruth = chaptersOf([bookByCode('RUT')!]);

    test('keeps order, covers every chapter and balances weight', () {
      // Weights 10, 10, 10, 10: two days of two chapters.
      final days = splitIntoDays(ruth, 2, (_) => 10);
      expect(days.map((d) => d.map((p) => p.code)), [
        ['RUT.1', 'RUT.2'],
        ['RUT.3', 'RUT.4'],
      ]);
    });

    test('a heavy chapter gets a day of its own', () {
      final weights = {1: 100, 2: 10, 3: 10, 4: 10};
      final days = splitIntoDays(ruth, 2, (p) => weights[p.chapter]!);
      expect(days.map((d) => d.length), [1, 3]);
    });

    test('every day has at least one chapter', () {
      final weights = {1: 0, 2: 0, 3: 0, 4: 1000};
      final days = splitIntoDays(ruth, 4, (p) => weights[p.chapter]!);
      expect(days.map((d) => d.length), [1, 1, 1, 1]);
    });

    test('rejects more days than chapters', () {
      expect(() => splitIntoDays(ruth, 5, (_) => 1), throwsArgumentError);
      expect(() => splitIntoDays(ruth, 0, (_) => 1), throwsArgumentError);
    });
  });

  test('chapter runs are not passage codes, so they cannot be confused', () {
    expect(Passage.tryParse('GEN.1-3'), isNull);
  });
}
