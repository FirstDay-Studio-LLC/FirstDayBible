// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/plans/plans_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_plans.dart';

void main() {
  testWidgets('lists plans, previews days and opens a passage', (tester) async {
    final opened = <Passage>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PlansPage(loader: fakePlanLoader, onOpen: opened.add),
      ),
    );
    await tester.pumpAndSettle();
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

  testWidgets('shows a message when plans cannot be loaded', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PlansPage(
          loader: () => Future.error(const FormatException('bad')),
          onOpen: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('The reading plans could not be loaded.'), findsOneWidget);
  });
}
