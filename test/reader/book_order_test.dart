// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/reader/passage_picker.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_bible.dart';

void main() {
  test('books run across rows or down columns', () {
    // 66 books in 6 columns make 11 rows.
    int at(int cell, {required bool down}) =>
        bookAtCell(cell, rows: 11, columns: 6, downColumns: down);
    expect(
      [for (var i = 0; i < 7; i++) at(i, down: false)],
      [
        0, 1, 2, 3, 4, 5, 6, //
      ],
    );
    // Down: the first row holds Genesis, 2 Kings, Psalms, ...
    expect(
      [for (var i = 0; i < 6; i++) at(i, down: true)],
      [
        0, 11, 22, 33, 44, 55, //
      ],
    );
    // Down: the second row starts with Exodus.
    expect(at(6, down: true), 1);
    // Every book appears once either way.
    for (final down in [false, true]) {
      final all = {for (var i = 0; i < 66; i++) at(i, down: down)};
      expect(all, {for (var i = 0; i < bibleBooks.length; i++) i});
    }
  });

  Future<(Offset, Offset)> genesisAndExodus(
    WidgetTester tester,
    SettingsStore store,
  ) async {
    await tester.pumpWidget(
      FirstDayBibleApp(store: store, bibleLoader: FakeBibleLoader().call),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('passage-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('book-REV')), findsOneWidget);
    return (
      tester.getCenter(find.byKey(const ValueKey('book-GEN'))),
      tester.getCenter(find.byKey(const ValueKey('book-EXO'))),
    );
  }

  testWidgets('the book chooser goes across by default', (tester) async {
    final (gen, exo) = await genesisAndExodus(tester, MemorySettingsStore());
    expect(exo.dy, gen.dy);
    expect(exo.dx, greaterThan(gen.dx));
  });

  testWidgets('the book chooser can go down the columns', (tester) async {
    final (gen, exo) = await genesisAndExodus(
      tester,
      MemorySettingsStore({SettingKeys.booksDownColumns: 1}),
    );
    expect(exo.dx, gen.dx);
    expect(exo.dy, greaterThan(gen.dy));
  });

  testWidgets('tapping the translation name opens the book chooser', (
    tester,
  ) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        bibleLoader: FakeBibleLoader().call,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('translation-subtitle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('book-grid')), findsOneWidget);
    expect(find.byKey(const ValueKey('bibles-all')), findsNothing);
  });
}
