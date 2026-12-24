// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:firstday_bible/src/documents/download_documents_page.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object?> _listed(
  String id,
  String title, {
  bool picked = false,
}) => {
  'id': id,
  'source': 'CrossWire',
  'package':
      'https://www.crosswire.org/ftpmirror/pub/sword/packages/rawzip/$id.zip',
  'sha256': '0' * 64,
  'bytes': 1000,
  'recommended': picked,
  'conf': {
    'description': title,
    'lang': 'en',
    'moddrv': 'zText',
    'datapath': './modules/texts/ztext/${id.toLowerCase()}/',
    'distributionlicense': 'Public Domain',
  },
};

void main() {
  testWidgets('lists the FirstDay module list first, then everything', (
    tester,
  ) async {
    final list = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'format': 'firstday-bible-sword-modules',
          'version': 1,
          'modules': [
            _listed('Darby', 'Darby Bible'),
            _listed('Webster', 'Webster Bible', picked: true),
          ],
        }),
      ),
    );
    final tarGz = Uint8List.fromList(
      gzip.encode(
        TarEncoder().encode(
          Archive()..addFile(
            ArchiveFile.string(
              'mods.d/extra.conf',
              '[Extra]\nDataPath=./modules/texts/ztext/extra/\n'
                  'ModDrv=zText\nDescription=Extra Bible\n'
                  'DistributionLicense=Public Domain\n',
            ),
          ),
        ),
      ),
    );
    var catalogueFetches = 0;
    final repo = SwordRepositoryClient(
      sources: const [
        SwordRepositorySource(name: 'Repo', baseUrl: 'https://example.org/s'),
      ],
      moduleListUri: defaultSwordModuleListUri,
      listHttpGet: (uri, headers) async => list,
      httpGet: (uri) async {
        catalogueFetches++;
        return tarGz;
      },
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

    expect(catalogueFetches, 0);
    expect(find.byKey(const ValueKey('document-Darby')), findsOneWidget);
    expect(find.byKey(const ValueKey('document-Extra')), findsNothing);
    // The picked module comes first, with its star.
    final webster = tester.getTopLeft(
      find.byKey(const ValueKey('document-Webster')),
    );
    final darby = tester.getTopLeft(
      find.byKey(const ValueKey('document-Darby')),
    );
    expect(webster.dy, lessThan(darby.dy));
    expect(
      find.textContaining('Recommended!', findRichText: true),
      findsOneWidget,
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('browse-all-sword-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('browse-all-sword-button')));
    await tester.pumpAndSettle();

    expect(catalogueFetches, 1);
    expect(find.byKey(const ValueKey('document-Extra')), findsOneWidget);
    expect(find.byKey(const ValueKey('browse-all-sword-button')), findsNothing);
  });

  testWidgets('falls back to CrossWire and eBible.org when the list fails', (
    tester,
  ) async {
    final tarGz = Uint8List.fromList(
      gzip.encode(
        TarEncoder().encode(
          Archive()..addFile(
            ArchiveFile.string(
              'mods.d/extra.conf',
              '[Extra]\nDataPath=./modules/texts/ztext/extra/\n'
                  'ModDrv=zText\nDescription=Extra Bible\n'
                  'DistributionLicense=Public Domain\n',
            ),
          ),
        ),
      ),
    );
    final repo = SwordRepositoryClient(
      sources: const [
        SwordRepositorySource(name: 'Repo', baseUrl: 'https://example.org/s'),
      ],
      moduleListUri: defaultSwordModuleListUri,
      listHttpGet: (uri, headers) async =>
          throw const FormatException('HTTP 404'),
      httpGet: (uri) async => tarGz,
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
    expect(find.byKey(const ValueKey('document-Extra')), findsOneWidget);
  });
}
