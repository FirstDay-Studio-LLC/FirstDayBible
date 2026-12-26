// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io' show Directory, File;
import 'dart:typed_data';

import 'package:firstday_bible/src/documents/download_documents_page.dart';
import 'package:firstday_bible/src/documents/installed_modules_page.dart';
import 'package:firstday_bible/src/documents/study_data.dart';
import 'package:firstday_bible/src/sword/sword_conf.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _german = SwordConf(
  id: 'GerImport',
  sourceRepo: 'Test',
  fields: {
    'moddrv': 'RawText',
    'datapath': './modules/texts/rawtext/gerimport/',
    'description': 'Imported German Bible',
    'lang': 'de',
    'distributionlicense': 'Public Domain',
  },
);

SwordConf _module(String id, String driver) => SwordConf(
  id: id,
  sourceRepo: 'Test',
  fields: {
    'moddrv': driver,
    'datapath': './modules/$id/',
    'description': '$id module',
    'lang': 'en',
    'distributionlicense': 'Public Domain',
  },
);

void main() {
  Future<void> pick(WidgetTester tester, String chip) async {
    final finder = find.byKey(ValueKey('type-$chip'));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('chips filter Manage Modules by type', (tester) async {
    final store = MemorySwordModuleStore();
    await store.load();
    await tester.pumpWidget(
      MaterialApp(home: DownloadDocumentsPage(swordStore: store)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bibles (3)'), findsOneWidget);
    expect(find.text('Commentaries (0)'), findsOneWidget);
    expect(find.text('Study (1)'), findsOneWidget);

    await pick(tester, 'study');
    expect(find.text('1 document'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('document-openbible-xrefs')),
      findsOneWidget,
    );

    // No commentary comes with the app: say where to get one.
    await pick(tester, 'commentary');
    expect(find.textContaining('Browse online modules" below'), findsOneWidget);
    await store.installFromFiles(_module('MHC', 'zCom'), {'ot': Uint8List(4)});
    await tester.pumpAndSettle();
    expect(find.text('Commentaries (1)'), findsOneWidget);
    expect(find.byKey(const ValueKey('document-MHC')), findsOneWidget);
    expect(find.byKey(const ValueKey('document-KJV')), findsNothing);

    // Tapping the chosen type again shows everything.
    await pick(tester, 'commentary');
    expect(find.byKey(const ValueKey('document-KJV')), findsOneWidget);
  });

  testWidgets('chips filter Installed modules by type', (tester) async {
    final store = MemorySwordModuleStore();
    await store.load();
    await store.installFromFiles(_german, {'ot': Uint8List(4)});
    await tester.pumpWidget(
      MaterialApp(home: InstalledModulesPage(swordStore: store)),
    );
    await tester.pumpAndSettle();
    // One type only: nothing to filter.
    expect(find.byKey(const ValueKey('type-filter')), findsNothing);

    await store.installFromFiles(_module('MHC', 'zCom'), {'ot': Uint8List(4)});
    await tester.pumpAndSettle();
    await pick(tester, 'commentary');
    expect(find.byKey(const ValueKey('installed-module-MHC')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('installed-module-GerImport')),
      findsNothing,
    );

    // Uninstalling the last commentary goes back to all of them.
    await store.remove('MHC');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('installed-module-GerImport')),
      findsOneWidget,
    );
  });

  testWidgets('Manage Modules lists an imported module in any language and '
      'uninstalls it from its row', (tester) async {
    final store = MemorySwordModuleStore();
    await store.load();
    await store.installFromFiles(_german, {'ot': Uint8List(4)});

    await tester.pumpWidget(
      MaterialApp(home: DownloadDocumentsPage(swordStore: store)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Manage Modules'), findsOneWidget);
    // The language filter starts on English; the German module still shows.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('document-GerImport')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('document-GerImport')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('uninstall-GerImport')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-uninstall')));
    await tester.pumpAndSettle();
    expect(store.isInstalled('GerImport'), isFalse);
    expect(find.byKey(const ValueKey('document-GerImport')), findsNothing);
  });

  group('downloaded study data', () {
    late Directory temp;
    setUp(() => temp = Directory.systemTemp.createTempSync('fdb-study-'));
    tearDown(() => temp.deleteSync(recursive: true));

    testWidgets('can be uninstalled from its row; built-in items say so', (
      tester,
    ) async {
      File('${temp.path}/${StudyData.easton.releaseName}')
          .writeAsBytesSync([1, 2, 3]);
      final studyData = StudyDataStore(
        directory: () async => temp,
        httpGet: (_) async => Uint8List(0),
      );
      await tester.runAsync(studyData.load);
      expect(studyData.isInstalled(StudyData.easton), isTrue);

      final store = MemorySwordModuleStore();
      await store.load();
      await tester.pumpWidget(
        MaterialApp(
          home: DownloadDocumentsPage(swordStore: store, studyData: studyData),
        ),
      );
      await tester.pumpAndSettle();

      // The KJV comes with the app: no uninstall, and it says why.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('document-KJV')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('built-in-KJV')), findsOneWidget);
      expect(find.byKey(const ValueKey('uninstall-KJV')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('document-KJV')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('built-in-note')), findsOneWidget);
      expect(find.text('Built in'), findsOneWidget);
      Navigator.of(tester.element(find.byKey(const ValueKey('built-in-note'))))
          .pop();
      await tester.pumpAndSettle();

      final uninstall = find.byKey(const ValueKey('uninstall-easton'));
      await tester.scrollUntilVisible(
        uninstall,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(uninstall);
      await tester.pumpAndSettle();
      await tester.tap(uninstall);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-uninstall')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(studyData.isInstalled(StudyData.easton), isFalse);
      expect(
        File('${temp.path}/${StudyData.easton.fileName}').existsSync(),
        isFalse,
      );
      expect(uninstall, findsNothing);
    });
  });

  group('unreadable module folders', () {
    late Directory temp;
    setUp(() => temp = Directory.systemTemp.createTempSync('fdb-unreadable-'));
    tearDown(() => temp.deleteSync(recursive: true));

    testWidgets('are listed and can be uninstalled', (tester) async {
      final root = Directory('${temp.path}/sword_modules')..createSync();
      Directory('${root.path}/NoConf').createSync();
      File('${root.path}/NoConf/ot').writeAsBytesSync([1, 2, 3]);
      Directory('${root.path}/BadConf').createSync();
      File('${root.path}/BadConf/module.conf').writeAsStringSync('nonsense');

      final store = DeviceSwordModuleStore(root);
      await tester.runAsync(store.load);
      expect(store.installedModules, isEmpty);
      expect(store.unreadableModules, ['BadConf', 'NoConf']);

      await tester.pumpWidget(
        MaterialApp(home: InstalledModulesPage(swordStore: store)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('unreadable-module-NoConf')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('uninstall-module-NoConf')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-uninstall')));
      await tester.pumpAndSettle();

      expect(Directory('${root.path}/NoConf').existsSync(), isFalse);
      expect(Directory('${root.path}/BadConf').existsSync(), isTrue);
      expect(store.unreadableModules, ['BadConf']);
      expect(
        find.byKey(const ValueKey('unreadable-module-NoConf')),
        findsNothing,
      );
    });
  });
}
