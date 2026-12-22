// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/plans/plan_progress.dart';
import 'package:firstday_bible/src/plans/plans_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/share/share_card.dart';
import 'package:firstday_bible/src/share/share_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_plans.dart';

void main() {
  late DateTime now;
  late PlanProgressStore progress;

  setUp(() {
    now = DateTime(2026, 12, 8, 9);
    progress = PlanProgressStore(MemorySettingsStore(), clock: () => now);
  });

  Widget app(List<Passage> opened) => MaterialApp(
    home: TodayPage(
      progress: progress,
      loader: fakePlanLoader,
      onOpen: opened.add,
    ),
  );

  testWidgets('lists plans, previews days and opens a passage', (tester) async {
    final opened = <Passage>[];
    await tester.pumpWidget(app(opened));
    await tester.pumpAndSettle();
    expect(find.text('Reading plans'), findsOneWidget);
    expect(find.text('Test plan'), findsOneWidget);
    expect(find.textContaining('3 days'), findsOneWidget);

    await tester.tap(find.text('Test plan'));
    await tester.pumpAndSettle();
    expect(find.text('Day 1'), findsOneWidget);
    expect(find.text('Genesis 1-2'), findsOneWidget);
    expect(find.text('John 1, John 3:16'), findsOneWidget);

    await tester.tap(find.text('Day 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('John 3:16'));
    await tester.pumpAndSettle();
    expect(opened.map((p) => p.code), ['JHN.3.16']);
    expect(find.byType(PlanPreviewPage), findsNothing);
  });

  testWidgets('starts a plan, ticks passages and keeps a streak', (
    tester,
  ) async {
    final opened = <Passage>[];
    await tester.pumpWidget(app(opened));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('start-plan')));
    await tester.pumpAndSettle();

    expect(progress.isFollowing('test-plan'), isTrue);
    expect(find.text('Day 1 of 3'), findsOneWidget);
    expect(find.text('Read today to start a streak.'), findsOneWidget);
    expect(find.text('Genesis 1'), findsOneWidget);
    expect(find.text('Genesis 2'), findsOneWidget);

    // Opening a passage doesn't mark it read; the bar under it does.
    await tester.tap(find.text('Genesis 1'));
    await tester.pumpAndSettle();
    expect(opened.map((p) => p.code), ['GEN.1']);
    expect(progress['test-plan']!.isPassageDone(0, 0), isFalse);
    await tester.tap(find.text('Mark as read'));
    await tester.pumpAndSettle();
    expect(progress['test-plan']!.isPassageDone(0, 0), isTrue);
    expect(find.text('Streak: 1 day in a row'), findsOneWidget);

    // Ticking the box (read in a paper Bible) finishes the day.
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('passage-test-plan-0-1')),
        matching: find.byType(Checkbox),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mark day unread'), findsOneWidget);

    // The next day, day 2 is today.
    now = DateTime(2026, 12, 9, 7);
    await tester.tap(find.text('Mark day unread'));
    await tester.pumpAndSettle();
    expect(find.text('Day 2 of 3 · 1 day behind'), findsOneWidget);
  });

  testWidgets('plan page switches mode, jumps, resets and stops', (
    tester,
  ) async {
    final plan = (await fakePlanLoader()).single;
    progress.start(plan);
    await tester.pumpWidget(app([]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test plan'));
    await tester.pumpAndSettle();
    expect(find.byType(PlanProgressPage), findsOneWidget);
    expect(find.text('Day 1 (today)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('day-check-1')));
    await tester.pumpAndSettle();
    expect(progress['test-plan']!.isDayDone(plan, 0), isTrue);

    await tester.tap(find.byKey(const ValueKey('mode-switch')));
    await tester.pumpAndSettle();
    expect(progress['test-plan']!.mode, PlanMode.catchUp);
    expect(find.text('Day 2 (today)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('jump')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('jump-day')), '3');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('jump-go')));
    await tester.pumpAndSettle();
    expect(find.text('Day 3 (today)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-reset')));
    await tester.pumpAndSettle();
    expect(progress['test-plan']!.done, isEmpty);
    expect(find.text('Day 1 (today)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stop')));
    await tester.pumpAndSettle();
    expect(progress.isFollowing('test-plan'), isFalse);
    expect(find.text('Stopped Test plan'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(progress.isFollowing('test-plan'), isTrue);
  });

  testWidgets("shares today's reading as an image", (tester) async {
    final plan = (await fakePlanLoader()).single;
    progress.start(plan);
    await tester.pumpWidget(app([]));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('share-day-test-plan')));
    await tester.pumpAndSettle();
    expect(find.byType(SharePreviewPage), findsOneWidget);
    expect(find.text('Day 1 of 3 · Tue, Dec 8, 2026'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ShareCard),
        matching: find.text('Genesis 1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows a message when plans cannot be loaded', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TodayPage(
          progress: progress,
          loader: () => Future.error(const FormatException('bad')),
          onOpen: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('The reading plans could not be loaded.'), findsOneWidget);
  });
}
