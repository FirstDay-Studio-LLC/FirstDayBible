// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:firstday_bible/src/backup/zip_file_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/zip_builder.dart';

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('fdb-zip-'));
  tearDown(() => temp.deleteSync(recursive: true));

  String path(String name) => '${temp.path}/$name';

  test('reads stored and deflated entries and checks their CRC', () {
    final text = utf8.encode('In the beginning ' * 500);
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('deflated.txt', text))
      ..addFile(
        ArchiveFile.bytes('stored.bin', [1, 2, 3])
          ..compression = CompressionType.none,
      )
      ..addFile(ArchiveFile.directory('folder/'));
    File(path('a.zip')).writeAsBytesSync(ZipEncoder().encode(archive));

    final zip = ZipFileReader.open(path('a.zip'));
    addTearDown(zip.close);
    expect(zip.names, unorderedEquals(['deflated.txt', 'stored.bin']));
    expect(zip.readSmall('stored.bin'), [1, 2, 3]);
    expect(zip.readSmall('missing'), isNull);
    expect(
      zip.extractTo('deflated.txt', path('out/deflated.txt')),
      text.length,
    );
    expect(File(path('out/deflated.txt')).readAsBytesSync(), text);
    expect(
      () => zip.readSmall('deflated.txt', maxBytes: 100),
      throwsFormatException,
    );
  });

  test('refuses a damaged entry and removes the partial file', () {
    final w = StoredZipWriter(path('bad.zip'))
      ..add('data.bin', List<int>.filled(1000, 7));
    w.close();
    final bytes = File(path('bad.zip')).readAsBytesSync();
    // Flip one data byte after the 30-byte header and 8-byte name.
    bytes[30 + 8 + 500] ^= 0xFF;
    File(path('bad.zip')).writeAsBytesSync(bytes);

    final zip = ZipFileReader.open(path('bad.zip'));
    addTearDown(zip.close);
    expect(
      () => zip.extractTo('data.bin', path('out/data.bin')),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('CRC'),
        ),
      ),
    );
    expect(File(path('out/data.bin')).existsSync(), isFalse);
  });

  for (final name in [
    '../evil.txt',
    'a/../../evil.txt',
    '/etc/passwd',
    r'a\b.txt',
    'C:/evil.txt',
  ]) {
    test('refuses unsafe entry name $name', () {
      StoredZipWriter(path('u.zip'))
        ..add(name, [1])
        ..close();
      expect(() => ZipFileReader.open(path('u.zip')), throwsFormatException);
    });
  }

  test('refuses duplicate names, encrypted entries and non-ZIP files', () {
    StoredZipWriter(path('dup.zip'))
      ..add('a.txt', [1])
      ..add('a.txt', [2])
      ..close();
    expect(() => ZipFileReader.open(path('dup.zip')), throwsFormatException);

    StoredZipWriter(path('enc.zip'))
      ..add('a.txt', [1], flags: 1)
      ..close();
    expect(() => ZipFileReader.open(path('enc.zip')), throwsFormatException);

    File(path('not.zip')).writeAsStringSync('hello');
    expect(() => ZipFileReader.open(path('not.zip')), throwsFormatException);
  });

  test('refuses an archive larger than the limit', () {
    StoredZipWriter(path('big.zip'))
      ..add('a.bin', Uint8List(4096))
      ..close();
    expect(
      () => ZipFileReader.open(path('big.zip'), maxBytes: 1024),
      throwsFormatException,
    );
  });

  test('refuses an entry that inflates past its declared size', () {
    final payload = Uint8List(64 * 1024);
    final archive = Archive()..addFile(ArchiveFile.bytes('bomb.bin', payload));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    // Declare a smaller size in the central directory than the data holds.
    final data = ByteData.sublistView(bytes);
    for (var i = bytes.length - 22; i >= 0; i--) {
      if (data.getUint32(i, Endian.little) == 0x02014b50) {
        data.setUint32(i + 24, 100, Endian.little);
        break;
      }
    }
    File(path('bomb.zip')).writeAsBytesSync(bytes);
    final zip = ZipFileReader.open(path('bomb.zip'));
    addTearDown(zip.close);
    expect(
      () => zip.extractTo('bomb.bin', path('out/bomb.bin')),
      throwsFormatException,
    );
    expect(File(path('out/bomb.bin')).existsSync(), isFalse);
  });
}
