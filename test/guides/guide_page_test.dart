// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/guides/chapter_guide.dart';
import 'package:firstday_bible/src/guides/guide_page.dart';
import 'package:firstday_bible/src/plans/plan_progress.dart';
import 'package:firstday_bible/src/plans/plans_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../plans/fake_plans.dart';
import 'fake_guides.dart';

void main() {
  final pack = GuidePack.parse(fakeGuidePackJson());

  testWidgets('shows summaries and scores the quiz', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final library = GuideLibrary([pack]);
    await tester.pumpWidget(
      MaterialApp(
        home: ChapterGuidePage(
          title: 'Genesis 1-2',
          guides: library.forPassage(Passage.tryParse('GEN.1.1-2.25')!),
        ),
      ),
    );
    expect(find.text('Genesis 1'), findsOneWidget);
    expect(find.text('Genesis 2'), findsOneWidget);
    expect(find.text('Test summary one.'), findsOneWidget);
    expect(find.text('Test summary two.'), findsOneWidget);
    expect(find.text('Answered 0 of 2'), findsOneWidget);

    final q1 = find.byKey(const ValueKey('question-GEN.1-0'));
    await tester.tap(find.descendant(of: q1, matching: find.text('Alpha')));
    await tester.pump();
    expect(find.text('Not quite.'), findsOneWidget);
    expect(find.text('Test explanation one.'), findsOneWidget);
    // An answered question can't be changed.
    await tester.tap(find.descendant(of: q1, matching: find.text('Beta')));
    await tester.pump();
    expect(find.text('Right!'), findsNothing);

    final q2 = find.byKey(const ValueKey('question-GEN.1-1'));
    await tester.ensureVisible(q2);
    await tester.tap(find.descendant(of: q2, matching: find.text('Yes')));
    await tester.pumpAndSettle();
    expect(find.text('Right!'), findsOneWidget);
    expect(find.text('You got 1 of 2 right.'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('quiz-reset')));
    await tester.tap(find.byKey(const ValueKey('quiz-reset')));
    await tester.pump();
    expect(find.text('Answered 0 of 2'), findsOneWidget);
    expect(find.text('Not quite.'), findsNothing);
  });

  testWidgets('Today shows a guide button only where there is a guide', (
    tester,
  ) async {
    final progress = PlanProgressStore(
      MemorySettingsStore(),
      clock: () => DateTime(2026, 12, 8, 9),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TodayPage(
          progress: progress,
          loader: fakePlanLoader,
          guideLoader: () async => GuideLibrary([pack]),
          showGuides: true,
          onOpen: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final plan = (await fakePlanLoader()).first;
    progress.start(plan);
    await tester.pumpAndSettle();

    // Day 1 is Genesis 1 and Genesis 2; both have guides in the test pack
    // (Genesis 2 has only a summary).
    expect(find.byKey(const ValueKey('guide-test-plan-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-test-plan-0-1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('guide-test-plan-0-1')));
    await tester.pumpAndSettle();
    expect(find.byType(ChapterGuidePage), findsOneWidget);
    expect(find.text('Test summary two.'), findsOneWidget);
    // Opening the guide doesn't mark the passage read.
    expect(progress.active.single.isPassageDone(0, 1), isFalse);
  });

  testWidgets('Today has no guide buttons without guides', (tester) async {
    final progress = PlanProgressStore(
      MemorySettingsStore(),
      clock: () => DateTime(2026, 12, 8, 9),
    );
    final plan = (await fakePlanLoader()).first;
    progress.start(plan);
    await tester.pumpWidget(
      MaterialApp(
        home: TodayPage(
          progress: progress,
          loader: fakePlanLoader,
          guideLoader: () async => GuideLibrary([
            GuidePack.parse(fakeGuidePackJson(reviewed: false)),
          ], includeDrafts: false),
          showGuides: true,
          onOpen: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsOneWidget);
    expect(find.byIcon(Icons.quiz_outlined), findsNothing);
  });

  testWidgets('Today hides guides when they are turned off', (tester) async {
    final progress = PlanProgressStore(
      MemorySettingsStore(),
      clock: () => DateTime(2026, 12, 8, 9),
    );
    final plan = (await fakePlanLoader()).first;
    progress.start(plan);
    var loaded = false;
    await tester.pumpWidget(
      MaterialApp(
        home: TodayPage(
          progress: progress,
          loader: fakePlanLoader,
          guideLoader: () async {
            loaded = true;
            return GuideLibrary([pack]);
          },
          showGuides: false,
          onOpen: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsOneWidget);
    expect(find.byIcon(Icons.quiz_outlined), findsNothing);
    expect(loaded, isFalse);
  });

  test('guides are off in 1.0 builds', () {
    expect(guidesEnabled, isFalse);
  });
}
