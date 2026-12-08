// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/study/dictionary_page.dart';
import 'package:firstday_bible/src/study/study_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_dictionary.dart';
import 'fake_lexicon.dart';

void main() {
  testWidgets('finds an entry, follows its links and opens a verse', (
    tester,
  ) async {
    final opened = <Passage>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DictionaryPage(
          loader: fakeDictionaryLoader,
          onOpenPassage: (context, passage) => opened.add(passage),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('made up for tests'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('dictionary-query')),
      'aar',
    );
    await tester.pumpAndSettle();
    expect(find.text('Aaron'), findsOneWidget);
    await tester.tap(find.text('Aaron'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Second paragraph'), findsOneWidget);
    expect(find.textContaining('made up for tests'), findsOneWidget);

    await tester.tapOnText(find.textRange.ofSubstring('Ex. 6:20'));
    await tester.pump();
    expect(opened.single.code, 'EXO.6.20');

    await tester.tapOnText(find.textRange.ofSubstring('MOSES'));
    await tester.pumpAndSettle();
    expect(find.text('Moses'), findsOneWidget);
    await tester.tapOnText(find.textRange.ofSubstring('Ex. 3'));
    await tester.pump();
    expect(opened.last.code, 'EXO.3');
  });

  testWidgets('lists every entry with the same headword', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DictionaryPage(loader: fakeDictionaryLoader)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('dictionary-query')),
      'abel',
    );
    await tester.pumpAndSettle();
    expect(find.text('Abel'), findsNWidgets(2));
    expect(find.text('Second test person.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('dictionary-query')),
      'zzz',
    );
    await tester.pumpAndSettle();
    expect(find.text('Nothing found.'), findsOneWidget);
  });

  testWidgets('the Study tab opens the dictionary', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: StudyPage(
          loader: fakeLexiconLoader,
          dictionaryLoader: fakeDictionaryLoader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dictionary-button')));
    await tester.pumpAndSettle();
    expect(find.text('Bible dictionary'), findsOneWidget);
    expect(find.byKey(const ValueKey('dictionary-query')), findsOneWidget);
  });

  testWidgets('searches every dictionary and names each one', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DictionaryPage(loader: fakeTwoDictionaryLoader)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('also made up'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('dictionary-query')),
      'bethel',
    );
    await tester.pumpAndSettle();
    expect(find.text('Bethel'), findsNWidgets(2));
    expect(find.text('Test Dictionary: Test place.'), findsOneWidget);
    expect(find.text('Second Dictionary: Another test place.'), findsOneWidget);
    await tester.tap(find.text('Second Dictionary: Another test place.'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Another test place'), findsOneWidget);
  });

  test('takes the best match of each dictionary in turn', () async {
    final both = await fakeTwoDictionaryLoader();
    final results = interleaveDictionaryResults(both, 'beth');
    expect(
      [for (final (d, e) in results) '${d.id}:${e.term}'],
      ['test:Bethel', 'second:Bethel', 'second:Bethlehem'],
    );
  });
}
