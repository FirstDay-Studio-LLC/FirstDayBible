// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/study/interlinear_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_interlinear.dart';
import 'fake_lexicon.dart';

void main() {
  Widget app() => MaterialApp(
    home: InterlinearPage(
      book: bookByCode('JHN')!,
      chapter: 3,
      loader: fakeInterlinearLoader,
      lexiconLoader: fakeLexiconLoader,
    ),
  );

  testWidgets('shows the Greek words of a chapter with their glosses', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('John 3 · Greek'), findsOneWidget);
    expect(find.text('θεὸς'), findsOneWidget);
    expect(find.text('theos'), findsOneWidget);
    expect(find.text('God-test'), findsOneWidget);
    expect(find.text('G2532 G1473'), findsOneWidget);
    expect(find.text('kjv-only-test'), findsNothing);
    expect(find.textContaining('STEP Bible'), findsOneWidget);
    expect(find.textContaining("only in the KJV's Greek"), findsOneWidget);
  });

  testWidgets("can add the KJV's extra words", (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('interlinear-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckedPopupMenuItem<int>));
    await tester.pumpAndSettle();
    expect(find.text('kjv-only-test'), findsOneWidget);
    expect(find.text('only-kjv-verse'), findsOneWidget);
    expect(find.textContaining("only in the KJV's Greek"), findsNothing);
  });

  testWidgets('tapping a word shows its grammar and dictionary entry', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('God-test'));
    await tester.pumpAndSettle();
    expect(find.text('noun, nominative singular masculine'), findsOneWidget);
    expect(find.byKey(const ValueKey('word-entry-G2316')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('word-entry-G2316')));
    await tester.pumpAndSettle();
    expect(find.text('Test definition three.'), findsOneWidget);
  });

  testWidgets('a word not in the dictionary says so', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('thus-test'));
    await tester.pumpAndSettle();
    expect(find.text('Not in the dictionary.'), findsOneWidget);
  });

  testWidgets('moves between chapters', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('interlinear-next')));
    await tester.pumpAndSettle();
    expect(find.text('John 4 · Greek'), findsOneWidget);
    expect(find.text('when-test'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('interlinear-next')));
    await tester.pumpAndSettle();
    expect(find.text('John 5 · Greek'), findsOneWidget);
    expect(find.text('No Greek text for this chapter.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('interlinear-previous')));
    await tester.tap(find.byKey(const ValueKey('interlinear-previous')));
    await tester.pumpAndSettle();
    expect(find.text('John 3 · Greek'), findsOneWidget);
  });

  testWidgets('stops at the ends of the New Testament', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: InterlinearPage(
          book: bookByCode('MAT')!,
          chapter: 1,
          loader: fakeInterlinearLoader,
          lexiconLoader: fakeLexiconLoader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final previous = tester.widget<IconButton>(
      find.byKey(const ValueKey('interlinear-previous')),
    );
    expect(previous.onPressed, isNull);
  });

  group('Hebrew', () {
    Widget hebrewApp(String book, int chapter) => MaterialApp(
      home: InterlinearPage(
        book: bookByCode(book)!,
        chapter: chapter,
        loader: fakeInterlinearLoader,
        lexiconLoader: fakeLexiconLoader,
      ),
    );

    testWidgets('shows an Old Testament chapter in Hebrew, right to left', (
      tester,
    ) async {
      await tester.pumpWidget(hebrewApp('GEN', 1));
      await tester.pumpAndSettle();
      expect(find.text('Genesis 1 · Hebrew'), findsOneWidget);
      expect(find.text('God-hebrew-test'), findsOneWidget);
      // The tile shows the main word's number, not the prefix's.
      expect(find.text('H7225G'), findsOneWidget);
      expect(find.byKey(const ValueKey('interlinear-menu')), findsNothing);
      expect(find.textContaining('TAHOT'), findsOneWidget);
      final wrap = tester.widget<Wrap>(find.byType(Wrap).first);
      expect(wrap.textDirection, TextDirection.rtl);
      final previous = tester.widget<IconButton>(
        find.byKey(const ValueKey('interlinear-previous')),
      );
      expect(previous.onPressed, isNull);
    });

    testWidgets('tapping a Hebrew word shows its grammar and entry', (
      tester,
    ) async {
      await tester.pumpWidget(hebrewApp('GEN', 1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('God-hebrew-test'));
      await tester.pumpAndSettle();
      expect(find.text('noun, masculine plural absolute'), findsOneWidget);
      expect(find.byKey(const ValueKey('word-entry-H0430G')), findsOneWidget);
    });

    testWidgets('a psalm title is shown as the title', (tester) async {
      await tester.pumpWidget(hebrewApp('PSA', 3));
      await tester.pumpAndSettle();
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('psalm-test'), findsOneWidget);
    });

    test('Hebrew prefixes and suffixes are recognised', () {
      expect(isHebrewAffix('H9003'), isTrue);
      expect(isHebrewAffix('H0430G'), isFalse);
      expect(isHebrewAffix('G9003'), isFalse);
      expect(isHebrewAffix('H1'), isFalse);
    });
  });
}
