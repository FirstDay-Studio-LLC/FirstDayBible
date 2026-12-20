// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io' show Directory, File;
import 'dart:typed_data';

import 'package:firstday_bible/src/documents/download_documents_page.dart';
import 'package:firstday_bible/src/documents/installed_modules_page.dart';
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

void main() {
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
