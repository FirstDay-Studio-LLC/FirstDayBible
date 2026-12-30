// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/study/commentary_page.dart';
import 'package:firstday_bible/src/study/strong_definition_page.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../plans/fake_plans.dart';
import '../study/fake_interlinear.dart';
import '../study/fake_lexicon.dart';
import '../sword/fake_module.dart';
import 'fake_bible.dart';

/// The reader with made-up installed Bibles and commentaries.
void main() {
  late MemorySettingsStore store;
  late MemorySwordModuleStore modules;

  setUp(() async {
    store = MemorySettingsStore();
    modules = MemorySwordModuleStore();
    await modules.load();
    await modules.installFromFiles(
      fakeConf('Mine'),
      fakeModuleFiles({
        'GEN.1.1':
            'Mine <w lemma="strong:H0430">alpha</w>'
            '<note n="1">Or <hi>first</hi></note> one.',
        'GEN.1.2': 'Mine beta.',
        'JHN.1.1': 'Mine John.',
      }),
    );
    await modules.installFromFiles(
      fakeConf('Notes', commentary: true),
      fakeModuleFiles({'GEN.1.1': 'About the first verse.'}),
    );
    await modules.installFromFiles(
      fakeConf('Elsewhere', commentary: true),
      fakeModuleFiles({'JHN.1.1': 'About John.'}),
    );
  });

  Future<void> start(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FirstDayBibleApp(
        key: UniqueKey(),
        store: store,
        swordStore: modules,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
        lexiconLoader: fakeLexiconLoader,
        interlinearLoader: fakeInterlinearLoader,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> menu(WidgetTester tester, String key) async {
    await tap(tester, 'reader-more');
    await tap(tester, key);
  }

  String subtitle(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('translation-subtitle')))
      .data!;

  testWidgets('picks a Bible by how it words this verse, and opens it again '
      'the next time', (tester) async {
    await start(tester);
    await tap(tester, 'translation-menu');
    await tap(tester, 'bibles-verse');
    expect(find.text('KJV alpha one.'), findsOneWidget);
    expect(find.text('ASV alpha one.'), findsOneWidget);
    expect(find.text('Mine alpha one.'), findsOneWidget);
    await tap(tester, 'verse-in-sword-Mine');
    expect(subtitle(tester), contains('Mine'));
    expect(store.values[SettingKeys.installedBible], 'Mine');

    await start(tester);
    expect(subtitle(tester), contains('Mine'));
    expect(find.textContaining('Mine beta.'), findsOneWidget);

    await tap(tester, 'translation-menu');
    await tap(tester, 'bibles-verse');
    await tap(tester, 'verse-in-KJV');
    expect(store.values.containsKey(SettingKeys.installedBible), isFalse);
  });

  testWidgets('an installed Bible with the short name of a bundled one', (
    tester,
  ) async {
    await modules.installFromFiles(
      fakeConf('ASV'),
      fakeModuleFiles({'GEN.1.1': 'Another alpha one.'}),
    );
    await start(tester);
    await tap(tester, 'translation-menu');
    await tap(tester, 'bibles-verse');
    expect(find.text('ASV alpha one.'), findsOneWidget);
    expect(find.text('Another alpha one.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets("an installed Bible shows its own Strong's numbers and notes", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    store.values[SettingKeys.installedBible] = 'Mine';
    store.values[SettingKeys.strongsDisplay] = 'numbers';
    await start(tester);
    expect(find.textContaining('430', findRichText: true), findsWidgets);
    await tester.tap(find.bySemanticsLabel(RegExp('footnote')).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('verse-note')), findsOneWidget);
    expect(find.text('Or first'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.byType(StrongDefinitionPage), findsNothing);
    semantics.dispose();
  });

  testWidgets('split view shows an installed Bible beside a bundled one', (
    tester,
  ) async {
    store.values[SettingKeys.installedCompare] = 'Mine';
    await start(tester);
    expect(find.textContaining('KJV alpha one.'), findsOneWidget);
    expect(find.textContaining('Mine alpha'), findsOneWidget);
  });

  testWidgets('split view beside an installed Bible comes back with the '
      'bundled Bible read before it', (tester) async {
    store.values
      ..[SettingKeys.book] = 'GEN'
      ..[SettingKeys.chapter] = 1
      ..[SettingKeys.translation] = 'KJV'
      ..[SettingKeys.compareWith] = 'KJV'
      ..[SettingKeys.installedBible] = 'Mine';
    await start(tester);
    expect(subtitle(tester), 'Mine · KJV');
    expect(store.values[SettingKeys.compareWith], 'KJV');
  });

  testWidgets('compares translations verse by verse', (tester) async {
    await start(tester);
    await menu(tester, 'study-verse-menu');
    await tap(tester, 'study-compare');
    expect(find.text('Compare: Genesis 1:1'), findsOneWidget);
    await tap(tester, 'compare-next');
    expect(find.text('Compare: Genesis 1:2'), findsOneWidget);
    expect(find.text('Mine beta.'), findsOneWidget);
    await tap(tester, 'verse-in-sword-Mine');
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(subtitle(tester), contains('Mine'));
  });

  testWidgets('lists the commentaries that cover this verse, and my note', (
    tester,
  ) async {
    await start(tester);
    await menu(tester, 'study-verse-menu');
    expect(find.text('Study Genesis 1:1'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('study-commentary-Notes')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('study-commentary-Elsewhere')),
      findsNothing,
    );
    await tap(tester, 'study-note');
    await tester.enterText(find.byType(TextField), 'My thought');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('My thought'), findsOneWidget);

    await tap(tester, 'study-all');
    expect(
      find.byKey(const ValueKey('study-commentary-Elsewhere')),
      findsOneWidget,
    );
    await tap(tester, 'study-this-verse');
    await tap(tester, 'study-commentary-Notes');
    expect(find.byType(CommentaryPage), findsOneWidget);
    expect(find.textContaining('About the first verse.'), findsOneWidget);
  });

  testWidgets('workspaces keep their own place, Bible and text', (
    tester,
  ) async {
    await start(tester);
    await menu(tester, 'workspaces-menu');
    await tap(tester, 'workspace-new');
    await tester.enterText(
      find.byKey(const ValueKey('workspace-name')),
      'Sunday class',
    );
    await tester.pump();
    await tap(tester, 'workspace-save');

    await tap(tester, 'translation-menu');
    await tap(tester, 'bibles-verse');
    await tap(tester, 'verse-in-sword-Mine');
    await tester.fling(
      find.byKey(const ValueKey('chapter-scroll')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    final there = tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('passage-title')),
            matching: find.byType(Text),
          ),
        )
        .data!;
    expect(there, isNot('Genesis 1'));

    await menu(tester, 'workspaces-menu');
    await tester.tap(find.text('Main'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsOneWidget);
    expect(subtitle(tester), 'King James Version');

    // After a restart too.
    await start(tester);
    await menu(tester, 'workspaces-menu');
    await tester.tap(find.text('Sunday class'));
    await tester.pumpAndSettle();
    expect(find.text(there), findsOneWidget);
    expect(subtitle(tester), contains('Mine'));
  });

  testWidgets('marks a chapter as read and shows the progress', (tester) async {
    await start(tester);
    await menu(tester, 'mark-read-menu');
    expect(find.text('Genesis 1 marked as read'), findsOneWidget);
    await tap(tester, 'menu-button');
    await tap(tester, 'menu-progress');
    expect(find.text('1 of 1189 chapters'), findsOneWidget);
    expect(find.text('1%'), findsOneWidget);
    await tap(tester, 'progress-GEN');
    await tap(tester, 'progress-GEN-2');
    expect(store.values[SettingKeys.chaptersRead], 'GEN:1-2');
    await tap(tester, 'progress-clear');
    await tap(tester, 'progress-clear-confirm');
    expect(store.values[SettingKeys.chaptersRead], '');
  });

  testWidgets('text options and full screen open from the menu', (
    tester,
  ) async {
    await start(tester);
    await menu(tester, 'text-options-menu');
    expect(find.byKey(const ValueKey('text-options')), findsOneWidget);
    await tester.tapAt(const Offset(200, 10));
    await tester.pumpAndSettle();
    await menu(tester, 'full-screen-menu');
    expect(find.byType(AppBar), findsNothing);
    unawaited(tester.binding.handlePopRoute());
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
  });
}
