// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:firstday_bible/src/backup/andbible_import.dart';
import 'package:firstday_bible/src/backup/andbible_modules_import.dart';
import 'package:firstday_bible/src/backup/kjv_ordinals.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AndBible .abmd modules backup importer', () {
    test('extracts open modules and skips restricted/locked modules', () {
      final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
      final dat = utf8.encode('Synthetic imported Bible verse.');
      final vss = ByteData((gen11 + 1) * 6)
        ..setUint32(gen11 * 6, 0, Endian.little)
        ..setUint16(gen11 * 6 + 4, dat.length, Endian.little);

      final manifest = jsonEncode({
        'backupType': 'MODULE_BACKUP',
        'manifestVersion': 1,
        'andBibleVersion': 1288,
      });

      final archive = Archive()
        ..addFile(ArchiveFile.string('AndBibleBackupManifest.json', manifest))
        ..addFile(
          ArchiveFile.string('mods.d/openbible.conf', '''
[OpenBible]
DataPath=./modules/texts/rawtext/openbible/
ModDrv=RawText
Description=Open Imported Bible
DistributionLicense=Public Domain
'''),
        )
        ..addFile(ArchiveFile.bytes('modules/texts/rawtext/openbible/ot', dat))
        ..addFile(
          ArchiveFile.bytes(
            'modules/texts/rawtext/openbible/ot.vss',
            vss.buffer.asUint8List(),
          ),
        )
        ..addFile(
          ArchiveFile.string('mods.d/esvlocked.conf', '''
[CopyrightMod]
DataPath=./modules/texts/ztext/copyrightmod/
ModDrv=zText
Description=Copyrighted Restricted Bible
DistributionLicense=Copyrighted; Permission granted to distribute by CrossWire
'''),
        )
        ..addFile(
          ArchiveFile.string('mods.d/encrypted.conf', '''
[EncryptedMod]
DataPath=./modules/texts/ztext/encryptedmod/
ModDrv=zText
Description=Encrypted Bible
DistributionLicense=Public Domain
CipherKey=SECRET
'''),
        );

      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
      expect(detectAndBibleBackupKind(bytes), AndBibleBackupKind.modules);

      final report = readAndBibleModulesBackup(bytes);
      expect(report.andBibleVersion, 1288);
      expect(report.installable, hasLength(1));
      expect(report.installable.single.conf.id, 'OpenBible');
      expect(
        report.installable.single.files.keys,
        containsAll([
          'modules/texts/rawtext/openbible/ot',
          'modules/texts/rawtext/openbible/ot.vss',
        ]),
      );

      expect(report.skipped, hasLength(2));
      expect(
        report.skipped.map((s) => s.moduleId),
        containsAll(['CopyrightMod', 'EncryptedMod']),
      );
    });
    test('keeps dictionary files named from the DataPath stem', () {
      final manifest = jsonEncode({
        'backupType': 'MODULE_BACKUP',
        'manifestVersion': 1,
      });
      final archive = Archive()
        ..addFile(ArchiveFile.string('AndBibleBackupManifest.json', manifest))
        ..addFile(
          ArchiveFile.string(
            'mods.d/nave.conf',
            '[Nave]\nDataPath=./modules/lexdict/rawld/nave/nave\n'
                'ModDrv=RawLD\nDistributionLicense=Public Domain\n',
          ),
        )
        ..addFile(
          ArchiveFile.bytes('modules/lexdict/rawld/nave/nave.idx', [1, 2]),
        )
        ..addFile(
          ArchiveFile.bytes('modules/lexdict/rawld/nave/nave.dat', [3, 4]),
        );
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
      final candidate = readAndBibleModulesBackup(bytes).installable.single;
      expect(candidate.files.keys, {
        'modules/lexdict/rawld/nave/nave.idx',
        'modules/lexdict/rawld/nave/nave.dat',
      });
      expect(candidate.unpackedBytes, 4);
    });
  });
}
