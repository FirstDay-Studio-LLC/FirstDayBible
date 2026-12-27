// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show gzip, zlib;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:firstday_bible/src/backup/kjv_ordinals.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/sword/sword_conf.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:firstday_bible/src/sword/tar_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TarReader & SwordRepositoryClient', () {
    test(
      'extracts mods.d/*.conf from gzipped tar and filters licences',
      () async {
        final tarArchive = Archive()
          ..addFile(
            ArchiveFile.bytes(
              'mods.d/openmod.conf',
              utf8.encode('''
[OpenMod]
DataPath=./modules/texts/rawtext/openmod/
ModDrv=RawText
Description=Open Synthetic Bible
DistributionLicense=Public Domain
'''),
            ),
          )
          ..addFile(
            ArchiveFile.bytes(
              'mods.d/restricted.conf',
              utf8.encode('''
[RestrictedMod]
DataPath=./modules/texts/rawtext/restricted/
ModDrv=RawText
Description=Copyrighted Module
DistributionLicense=Copyrighted; Permission granted to distribute by CrossWire
'''),
            ),
          )
          ..addFile(
            ArchiveFile.bytes(
              '../escape.conf',
              utf8.encode('[Bad]\nModDrv=RawText\n'),
            ),
          );

        final tarGz = Uint8List.fromList(
          gzip.encode(TarEncoder().encode(tarArchive)),
        );

        final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
        final dat = utf8.encode('Synthetic verse one.');
        final vss = ByteData((gen11 + 1) * 6)
          ..setUint32(gen11 * 6, 0, Endian.little)
          ..setUint16(gen11 * 6 + 4, dat.length, Endian.little);
        final modZip = Archive()
          ..addFile(
            ArchiveFile.bytes('mods.d/openmod.conf', utf8.encode('[OpenMod]')),
          )
          ..addFile(ArchiveFile.bytes('modules/texts/rawtext/openmod/ot', dat))
          ..addFile(
            ArchiveFile.bytes(
              'modules/texts/rawtext/openmod/ot.vss',
              vss.buffer.asUint8List(),
            ),
          );
        final zipBytes = Uint8List.fromList(ZipEncoder().encode(modZip));

        const source = SwordRepositorySource(
          name: 'Synthetic Repo',
          baseUrl: 'https://example.org/sword',
        );
        final client = SwordRepositoryClient(
          sources: const [source],
          httpGet: (uri) async {
            if (uri.path.endsWith('mods.d.tar.gz')) return tarGz;
            if (uri.path.endsWith('packages/rawzip/OpenMod.zip')) {
              return zipBytes;
            }
            throw FormatException('Unexpected URI: $uri');
          },
        );

        final parsedTar = TarReader.parseGzip(tarGz);
        expect(parsedTar.entries.containsKey('../escape.conf'), isFalse);

        final openOnly = await client.fetchCatalog();
        expect(openOnly.length, 1);
        expect(openOnly.single.conf.id, 'OpenMod');

        final withRestricted = await client.fetchCatalog(
          includeRestricted: true,
        );
        expect(withRestricted.length, 2);

        final (:files, conf: _) = await client.downloadModule(openOnly.single);
        final store = MemorySwordModuleStore();
        await store.load();
        await store.installFromFiles(openOnly.single.conf, files);

        expect(store.isInstalled('OpenMod'), isTrue);
        final bible = await store.loadBible('OpenMod');
        expect(
          bible.verses(bibleBooks[0], 1).single.text,
          'Synthetic verse one.',
        );

        await store.remove('OpenMod');
        expect(store.isInstalled('OpenMod'), isFalse);
      },
    );

    test('a locked module is refused', () async {
      final store = MemorySwordModuleStore();
      await store.load();
      const locked = SwordConf(
        id: 'Locked',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'zText',
          'distributionlicense': 'Public Domain',
          'cipherkey': 'SECRET',
        },
      );
      await expectLater(
        store.installFromFiles(locked, {'a': Uint8List(1)}),
        throwsFormatException,
      );
    });

    test('decompressing stops at the limit and refuses damaged data', () {
      final big = Uint8List.fromList(zlib.encode(Uint8List(5 << 20)));
      expect(decodeBounded(zlib.decoder, big, 5 << 20), hasLength(5 << 20));
      expect(
        () => decodeBounded(zlib.decoder, big, (5 << 20) - 1),
        throwsA(isA<DecodedTooLarge>()),
      );
      expect(
        () => decodeBounded(zlib.decoder, Uint8List.fromList([1, 2, 3]), 99),
        throwsFormatException,
      );
    });
  });
}
