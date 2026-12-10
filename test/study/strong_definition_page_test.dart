// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/study/lexicon.dart';
import 'package:firstday_bible/src/study/strong_definition_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_lexicon.dart';

/// A made-up "Strong's dictionary" with different wording, for tests.
Future<Lexicon> _fakeStrongs(LexiconLanguage language) async =>
    Lexicon.parse(switch (language) {
      LexiconLanguage.greek =>
        '#FDLEX1\tgreek\n#credit\tTest Strong credit.\n'
            'G0026\tG0026\tἀγάπη\tagápē\t\tlove, i.e. affection\t'
            r'from G0025; love\nKJV: charity, love.'
            '\n',
      LexiconLanguage.hebrew => '#FDLEX1\thebrew\n',
    });

Future<Lexicon> _loader(StrongsDictionary d, LexiconLanguage l) =>
    d == StrongsDictionary.brief ? fakeLexiconLoader(l) : _fakeStrongs(l);

void main() {
  Future<AppSettings> open(WidgetTester tester, String strong) async {
    final settings = AppSettings(MemorySettingsStore());
    await tester.pumpWidget(
      MaterialApp(
        home: StrongDefinitionPage(
          strong: strong,
          settings: settings,
          loader: _loader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return settings;
  }

  testWidgets('shows the brief lexicon first and switches dictionary', (
    tester,
  ) async {
    final settings = await open(tester, 'G0026');
    expect(
      find.text('Test definition of love.\nSecond line, see G5368.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('dictionary-strongs')));
    await tester.pumpAndSettle();
    expect(settings.strongsDictionary, StrongsDictionary.strongs);
    expect(find.text('love, i.e. affection'), findsOneWidget);
    expect(find.text('from G0025; love\nKJV: charity, love.'), findsOneWidget);
    expect(find.text('Test Strong credit.'), findsOneWidget);
  });

  testWidgets('opens in the dictionary chosen last time', (tester) async {
    final settings = AppSettings(MemorySettingsStore())
      ..strongsDictionary = StrongsDictionary.strongs;
    await tester.pumpWidget(
      MaterialApp(
        home: StrongDefinitionPage(
          strong: 'G26',
          settings: settings,
          loader: _loader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('love, i.e. affection'), findsOneWidget);
  });

  testWidgets('says when a number is not in the dictionary', (tester) async {
    await open(tester, 'H0001');
    expect(find.text('Test father.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dictionary-strongs')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('definition-missing')), findsOneWidget);
  });

  testWidgets('related numbers open in the same dictionary', (tester) async {
    await open(tester, 'G0026');
    await tester.ensureVisible(find.byKey(const ValueKey('related-G5368')));
    await tester.tap(find.byKey(const ValueKey('related-G5368')));
    await tester.pumpAndSettle();
    expect(
      find.byType(StrongDefinitionPage, skipOffstage: false),
      findsNWidgets(2),
    );
    expect(find.text('Test definition two.'), findsOneWidget);
  });
}
