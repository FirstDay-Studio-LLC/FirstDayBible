// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show gzip, zlib;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/backup/backup.dart' show maxBackupFileLength;
import 'package:firstday_bible/src/backup/backup_files.dart';
import 'package:firstday_bible/src/backup/kjv_ordinals.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/documents/copyrights_page.dart';
import 'package:firstday_bible/src/documents/download_documents_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/study/commentary_page.dart';
import 'package:firstday_bible/src/sword/sword_conf.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../plans/fake_plans.dart';
import '../reader/fake_bible.dart';
import '../study/fake_interlinear.dart';
import '../study/fake_lexicon.dart';
import '../support/real_async.dart';

class _FakeAbmdIO implements BackupFileIO {
  _FakeAbmdIO(this.bytes);

  final Uint8List bytes;

  @override
  Future<Uint8List?> openBinaryFile({
    int maxBytes = maxBackupFileLength,
  }) async {
    return bytes;
  }

  @override
  Future<PickedFile?> openBinaryFileToDisk({
    int maxBytes = maxModuleArchiveBytes,
  }) async => pickedFileFor(bytes);

  @override
  Future<int?> freeSpaceBytes() async => freeSpace;

  int? freeSpace;

  @override
  Future<String?> openTextFile({int maxBytes = maxBackupFileLength}) async {
    return null;
  }

  @override
  Future<bool> saveTextFile(
    String content, {
    required String fileName,
    Rect? origin,
  }) async => true;

  @override
  Future<void> shareTextFile(
    String content, {
    required String fileName,
    Rect? origin,
  }) async {}
}

void main() {
  group('SWORD UI & Backup .abmd integration', () {
    testWidgets(
      'browses, previews licence, installs, and removes SWORD module',
      (tester) async {
        final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
        final dat = utf8.encode('Downloaded synthetic text.');
        final vss = ByteData((gen11 + 1) * 6)
          ..setUint32(gen11 * 6, 0, Endian.little)
          ..setUint16(gen11 * 6 + 4, dat.length, Endian.little);

        final tarArchive = Archive()
          ..addFile(
            ArchiveFile.string('mods.d/synremote.conf', '''
[SynRemote]
DataPath=./modules/texts/rawtext/synremote/
ModDrv=RawText
Description=Synthetic Online Bible
DistributionLicense=CC0
Copyright=Public domain test fixture
'''),
          );
        final tarGz = Uint8List.fromList(
          gzip.encode(TarEncoder().encode(tarArchive)),
        );
        final modZip = Archive()
          ..addFile(
            ArchiveFile.bytes('modules/texts/rawtext/synremote/ot', dat),
          )
          ..addFile(
            ArchiveFile.bytes(
              'modules/texts/rawtext/synremote/ot.vss',
              vss.buffer.asUint8List(),
            ),
          );
        final zipBytes = Uint8List.fromList(ZipEncoder().encode(modZip));

        final repo = SwordRepositoryClient(
          sources: const [
            SwordRepositorySource(
              name: 'Synthetic Repo',
              baseUrl: 'https://example.org/sword',
            ),
          ],
          httpGet: (uri) async =>
              uri.path.endsWith('mods.d.tar.gz') ? tarGz : zipBytes,
        );
        final store = MemorySwordModuleStore();
        await store.load();

        await tester.pumpWidget(
          MaterialApp(
            home: DownloadDocumentsPage(
              documents: const [],
              swordStore: store,
              repository: repo,
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('browse-sword-button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('document-SynRemote')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('document-SynRemote')));
        await tester.pumpAndSettle();

        expect(find.text('Licence: CC0 1.0'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('install-sword-SynRemote')));
        await tester.pumpAndSettle();

        expect(store.isInstalled('SynRemote'), isTrue);

        await tester.pumpWidget(
          MaterialApp(
            home: CopyrightsPage(documents: const [], swordStore: store),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('copyright-SynRemote')),
          findsOneWidget,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: DownloadDocumentsPage(
              documents: const [],
              swordStore: store,
              repository: repo,
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('document-SynRemote')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('remove-sword-SynRemote')));
        await tester.pumpAndSettle();

        expect(store.isInstalled('SynRemote'), isFalse);
      },
    );

    testWidgets('CommentaryPage shows installed zCom note and steps verse', (
      tester,
    ) async {
      final store = MemorySwordModuleStore();
      await store.load();
      final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
      final raw = utf8.encode('<p>Synthetic commentary note on verse 1.</p>');
      final compressed = Uint8List.fromList(zlib.encode(raw));
      final bzs = ByteData(12)
        ..setUint32(0, 0, Endian.little)
        ..setUint32(4, compressed.length, Endian.little)
        ..setUint32(8, raw.length, Endian.little);
      final bzv = ByteData((gen11 + 1) * 10)
        ..setUint32(gen11 * 10, 0, Endian.little)
        ..setUint32(gen11 * 10 + 4, 0, Endian.little)
        ..setUint16(gen11 * 10 + 8, raw.length, Endian.little);

      const conf = SwordConf(
        id: 'SynNotes',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'zCom',
          'datapath': './modules/comments/zcom/synnotes/',
          'description': 'Synthetic Commentary',
          'distributionlicense': 'Public Domain',
        },
      );
      await store.installFromFiles(conf, {
        'ot.bzs': bzs.buffer.asUint8List(),
        'ot.bzv': bzv.buffer.asUint8List(),
        'ot.bzz': compressed,
      });

      await tester.pumpWidget(
        MaterialApp(
          home: CommentaryPage(
            swordStore: store,
            initialVerse: VerseRef(bibleBooks[0], 1, 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('commentary-SynNotes')), findsOneWidget);
      expect(
        find.text('Synthetic commentary note on verse 1.'),
        findsOneWidget,
      );
    });

    testWidgets('BackupPage imports .abmd open module into store', (
      tester,
    ) async {
      final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
      final dat = utf8.encode('Imported via abmd flow.');
      final vss = ByteData((gen11 + 1) * 6)
        ..setUint32(gen11 * 6, 0, Endian.little)
        ..setUint16(gen11 * 6 + 4, dat.length, Endian.little);
      final archive = Archive()
        ..addFile(
          ArchiveFile.string(
            'AndBibleBackupManifest.json',
            jsonEncode({'backupType': 'MODULE_BACKUP', 'manifestVersion': 1}),
          ),
        )
        ..addFile(
          ArchiveFile.string('mods.d/impbible.conf', '''
[ImpBible]
DataPath=./modules/texts/rawtext/impbible/
ModDrv=RawText
Description=Imported Bible
DistributionLicense=Public Domain
'''),
        )
        ..addFile(ArchiveFile.bytes('modules/texts/rawtext/impbible/ot', dat))
        ..addFile(
          ArchiveFile.bytes(
            'modules/texts/rawtext/impbible/ot.vss',
            vss.buffer.asUint8List(),
          ),
        );
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final swordStore = MemorySwordModuleStore();
      await swordStore.load();

      await tester.pumpWidget(
        FirstDayBibleApp(
          store: MemorySettingsStore(),
          bibleLoader: FakeBibleLoader().call,
          planLoader: fakePlanLoader,
          lexiconLoader: fakeLexiconLoader,
          interlinearLoader: fakeInterlinearLoader,
          backupFileIO: _FakeAbmdIO(bytes),
          swordStore: swordStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('menu-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('backup-tile')));
      await tester.tap(find.byKey(const ValueKey('backup-tile')));
      await tester.pumpAndSettle();

      await tapAndWaitForRealWork(
        tester,
        find.byKey(const ValueKey('import-backup-button')),
        done: () => find
            .byKey(const ValueKey('abmd-preview-dialog'))
            .evaluate()
            .isNotEmpty,
      );

      expect(find.byKey(const ValueKey('abmd-preview-dialog')), findsOneWidget);
      await tapAndWaitForRealWork(
        tester,
        find.byKey(const ValueKey('abmd-install-button')),
        done: () => swordStore.isInstalled('ImpBible'),
      );

      expect(swordStore.isInstalled('ImpBible'), isTrue);
      expect(find.text('Installed 1 module.'), findsOneWidget);

      // The imported module can be uninstalled from the same page.
      await tester.tap(find.byKey(const ValueKey('installed-modules-button')));
      await tester.pumpAndSettle();
      expect(find.text('Imported Bible'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('uninstall-module-ImpBible')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(swordStore.isInstalled('ImpBible'), isTrue);

      await tester.tap(find.byKey(const ValueKey('uninstall-module-ImpBible')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-uninstall')));
      await tester.pumpAndSettle();
      expect(swordStore.isInstalled('ImpBible'), isFalse);
      expect(find.text('Imported Bible'), findsNothing);
      expect(find.textContaining('No modules are installed'), findsOneWidget);
    });

    testWidgets('reader leaves a Bible module when it is uninstalled', (
      tester,
    ) async {
      final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
      final dat = utf8.encode('In the beginning (imported).');
      final vss = ByteData((gen11 + 1) * 6)
        ..setUint32(gen11 * 6, 0, Endian.little)
        ..setUint16(gen11 * 6 + 4, dat.length, Endian.little);
      const conf = SwordConf(
        id: 'ImpBible',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'RawText',
          'datapath': './modules/texts/rawtext/impbible/',
          'description': 'Imported Bible',
          'distributionlicense': 'Public Domain',
        },
      );
      final swordStore = MemorySwordModuleStore();
      await swordStore.load();
      await swordStore.installFromFiles(conf, {
        'ot': Uint8List.fromList(dat),
        'ot.vss': vss.buffer.asUint8List(),
      });

      await tester.pumpWidget(
        FirstDayBibleApp(
          store: MemorySettingsStore(),
          bibleLoader: FakeBibleLoader().call,
          planLoader: fakePlanLoader,
          lexiconLoader: fakeLexiconLoader,
          interlinearLoader: fakeInterlinearLoader,
          swordStore: swordStore,
        ),
      );
      await tester.pumpAndSettle();

      String subtitle() => tester
          .widget<Text>(find.byKey(const ValueKey('translation-subtitle')))
          .data!;

      await tester.tap(find.byTooltip('Choose Bible'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bibles-all')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('bible-sword-ImpBible')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const ValueKey('bible-sword-ImpBible')));
      await tester.pumpAndSettle();
      expect(subtitle(), contains('Imported Bible'));

      // Back to a bundled Bible: the imported one is in the Recent tab.
      await tester.tap(find.byTooltip('Choose Bible'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bibles-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bible-KJV')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Choose Bible'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bibles-recent')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('bible-sword-ImpBible')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('bible-sword-ImpBible')));
      await tester.pumpAndSettle();
      expect(subtitle(), contains('Imported Bible'));

      await swordStore.remove('ImpBible');
      await tester.pumpAndSettle();
      expect(subtitle(), isNot(contains('Imported Bible')));

      // An uninstalled module is left out of the Recent tab.
      await tester.tap(find.byTooltip('Choose Bible'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bible-sword-ImpBible')), findsNothing);
    });
  });
}
