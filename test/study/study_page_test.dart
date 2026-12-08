// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/study/study_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_lexicon.dart';

void main() {
  Widget app() => const MaterialApp(home: StudyPage(loader: fakeLexiconLoader));

  testWidgets('finds words by meaning and opens one', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.textContaining('STEP Bible'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('lexicon-query')), 'god');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lexicon-G2316')), findsOneWidget);
    expect(find.byKey(const ValueKey('lexicon-H0430G')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('lexicon-G2316')));
    await tester.pumpAndSettle();
    expect(find.text('θεός'), findsOneWidget);
    expect(find.textContaining('Greek noun (masculine)'), findsOneWidget);
    expect(find.text('Test definition three.'), findsOneWidget);
  });

  testWidgets("looks up a Strong's number and follows a related word", (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('lexicon-query')), 'G26');
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lexicon-G0026')));
    await tester.pumpAndSettle();
    expect(find.text('love'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('related-G5368')));
    await tester.pumpAndSettle();
    expect(find.text('φιλέω'), findsOneWidget);
    expect(find.text('Test definition two.'), findsOneWidget);
  });

  testWidgets('says when nothing is found', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('lexicon-query')), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('No words found.'), findsOneWidget);
  });
}
