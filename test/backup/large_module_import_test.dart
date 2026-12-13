// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:firstday_bible/src/backup/andbible_import.dart';
import 'package:firstday_bible/src/backup/andbible_modules_import.dart';
import 'package:firstday_bible/src/backup/kjv_ordinals.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/sword/sword_conf.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/zip_builder.dart';

const int _mib = 1024 * 1024;

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('fdb-large-'));
  tearDown(() => temp.deleteSync(recursive: true));

  test('imports a 260 MB AndBible modules backup from disk', () async {
    final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
    final dat = utf8.encode('Large backup verse.');
    final vss = ByteData((gen11 + 1) * 6)
      ..setUint32(gen11 * 6, 0, Endian.little)
      ..setUint16(gen11 * 6 + 4, dat.length, Endian.little);

    // 1 MiB of noise, repeated, so the archive really is 260 MB on disk.
    final random = Random(7);
    final noise = Uint8List.fromList(
      List<int>.generate(_mib, (_) => random.nextInt(256)),
    );
    const paddingMib = 258;

    final archivePath = '${temp.path}/large.abmd';
    StoredZipWriter(archivePath)
      ..add(
        'AndBibleBackupManifest.json',
        utf8.encode(
          jsonEncode({'backupType': 'MODULE_BACKUP', 'manifestVersion': 1}),
        ),
      )
      ..add(
        'mods.d/bigbible.conf',
        utf8.encode('''
[BigBible]
DataPath=./modules/texts/rawtext/bigbible/
ModDrv=RawText
Description=Big Bible
DistributionLicense=Public Domain
'''),
      )
      ..add('modules/texts/rawtext/bigbible/ot', dat)
      ..add('modules/texts/rawtext/bigbible/ot.vss', vss.buffer.asUint8List())
      ..addChunks('modules/texts/rawtext/bigbible/notes.bin', [
        for (var i = 0; i < paddingMib; i++) noise,
      ])
      ..close();
    final archiveSize = File(archivePath).lengthSync();
    expect(archiveSize, greaterThan(250 * 1000 * 1000));

    expect(
      await detectAndBibleBackupKindInFileInBackground(archivePath),
      AndBibleBackupKind.modules,
    );
    final report = await readAndBibleModulesBackupFileInBackground(archivePath);
    final candidate = report.installable.single;
    expect(candidate.conf.id, 'BigBible');
    expect(candidate.files, isEmpty);
    expect(candidate.archiveEntries, hasLength(3));
    expect(candidate.unpackedBytes, greaterThan(paddingMib * _mib));

    final root = Directory('${temp.path}/sword_modules');
    final store = DeviceSwordModuleStore(root);
    await store.load();
    await store.installFromArchive(
      candidate.conf,
      archivePath,
      candidate.archiveEntries,
    );
    expect(store.isInstalled('BigBible'), isTrue);

    final moduleDir = '${root.path}/BigBible/modules/texts/rawtext/bigbible';
    expect(File('$moduleDir/notes.bin').lengthSync(), paddingMib * _mib);
    expect(File('$moduleDir/ot').readAsBytesSync(), dat);
    // No staging folder is left behind.
    expect(
      root.listSync().map(
        (e) => e.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
      ),
      ['BigBible'],
    );

    final reloaded = DeviceSwordModuleStore(root);
    await reloaded.load();
    expect(reloaded.isInstalled('BigBible'), isTrue);
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('a copyrighted Bible from a backup installs, reloads and reads as '
      'the reader\'s own copy', () async {
    final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
    final dat = utf8.encode('My own copy of this verse.');
    final vss = ByteData((gen11 + 1) * 6)
      ..setUint32(gen11 * 6, 0, Endian.little)
      ..setUint16(gen11 * 6 + 4, dat.length, Endian.little);
    final archivePath = '${temp.path}/mine.abmd';
    StoredZipWriter(archivePath)
      ..add(
        'AndBibleBackupManifest.json',
        utf8.encode(
          jsonEncode({'backupType': 'MODULE_BACKUP', 'manifestVersion': 1}),
        ),
      )
      ..add(
        'mods.d/mine.conf',
        utf8.encode('''
[MyBible]
DataPath=./modules/texts/rawtext/mybible/
ModDrv=RawText
Description=My Copyrighted Bible
DistributionLicense=Copyrighted; Permission to distribute granted to CrossWire
'''),
      )
      ..add('modules/texts/rawtext/mybible/ot', dat)
      ..add('modules/texts/rawtext/mybible/ot.vss', vss.buffer.asUint8List())
      ..close();

    final report = readAndBibleModulesBackupFile(archivePath);
    final candidate = report.installable.single;
    expect(candidate.conf.personalCopy, isTrue);

    final root = Directory('${temp.path}/sword_modules');
    final store = DeviceSwordModuleStore(root);
    await store.load();
    await store.installFromArchive(
      candidate.conf,
      archivePath,
      candidate.archiveEntries,
    );
    expect(store.installedBibles.single.id, 'MyBible');

    // After a restart the module is still the reader's own copy and reads.
    final reloaded = DeviceSwordModuleStore(root);
    await reloaded.load();
    final conf = reloaded.moduleById('MyBible')!;
    expect(conf.personalCopy, isTrue);
    expect(conf.useDecision.shortLabel, 'Your copy');
    final bible = await reloaded.loadBible('MyBible');
    expect(bible, isNotNull);
    // The marker is not handed to the reader as a module file.
    expect(
      (await reloaded.readModuleFiles('MyBible')).keys,
      isNot(contains('personal-copy')),
    );

    // The same descriptor from a module source (not a backup) is refused.
    final downloaded = MemorySwordModuleStore();
    await downloaded.load();
    await expectLater(
      downloaded.installFromFiles(
        SwordConf.parse(conf.toConfString()),
        const {},
      ),
      throwsFormatException,
    );
  });

  test('a damaged archive leaves no half-installed module', () async {
    const dataName = 'modules/texts/rawtext/broken/ot';
    final archivePath = '${temp.path}/bad.abmd';
    StoredZipWriter(archivePath)
      ..add(
        'AndBibleBackupManifest.json',
        utf8.encode(
          jsonEncode({'backupType': 'MODULE_BACKUP', 'manifestVersion': 1}),
        ),
      )
      ..add(
        'mods.d/broken.conf',
        utf8.encode(
          '[Broken]\nDataPath=./modules/texts/rawtext/broken/\n'
          'ModDrv=RawText\nDistributionLicense=Public Domain\n',
        ),
      )
      ..add(dataName, List<int>.filled(4096, 1))
      ..close();
    // Damage the data entry's bytes, just after its local header.
    final bytes = File(archivePath).readAsBytesSync();
    final at = _indexOf(bytes, utf8.encode(dataName)) + dataName.length + 100;
    bytes[at] ^= 0xFF;
    File(archivePath).writeAsBytesSync(bytes);

    final report = readAndBibleModulesBackupFile(archivePath);
    final candidate = report.installable.single;
    final root = Directory('${temp.path}/sword_modules');
    final store = DeviceSwordModuleStore(root);
    await store.load();
    await expectLater(
      store.installFromArchive(
        candidate.conf,
        archivePath,
        candidate.archiveEntries,
      ),
      throwsFormatException,
    );
    expect(store.isInstalled('Broken'), isFalse);
    expect(root.existsSync() ? root.listSync() : const <Object>[], isEmpty);
  });
}

int _indexOf(List<int> haystack, List<int> needle) {
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}
