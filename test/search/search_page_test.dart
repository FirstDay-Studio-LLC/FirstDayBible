// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';

void main() {
  Future<void> openSearch(WidgetTester tester) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        bibleLoader: FakeBibleLoader().call,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('search-button')));
    await tester.pumpAndSettle();
  }

  testWidgets('finds verses and opens the chapter of a result', (tester) async {
    await openSearch(tester);
    expect(find.textContaining('Find verses that have all'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('search-field')), 'one');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('5 verses.'), findsOneWidget);
    expect(find.text('Genesis 1:1'), findsOneWidget);
    expect(find.text('John 1:1'), findsOneWidget);

    await tester.tap(find.text('John 1:1'));
    await tester.pumpAndSettle();
    expect(find.text('John 1'), findsOneWidget);
    expect(find.textContaining('John one one.'), findsOneWidget);
  });

  testWidgets('scope chips narrow the search', (tester) async {
    await openSearch(tester);
    await tester.enterText(find.byKey(const ValueKey('search-field')), 'one');
    await tester.tap(find.byKey(const ValueKey('search-go')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('scope-oldTestament')));
    await tester.pumpAndSettle();
    expect(find.text('2 verses.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('scope-newTestament')));
    await tester.pumpAndSettle();
    expect(find.text('3 verses.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('search-field')), 'zzz');
    await tester.tap(find.byKey(const ValueKey('search-go')));
    await tester.pumpAndSettle();
    expect(find.text('No verses found.'), findsOneWidget);
  });
}
