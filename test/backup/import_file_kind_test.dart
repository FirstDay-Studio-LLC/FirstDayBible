// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:firstday_bible/src/backup/andbible_import.dart';
import 'package:firstday_bible/src/backup/backup.dart';
import 'package:firstday_bible/src/backup/import_file_kind.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _fixture(String name) =>
    File('test/backup/fixtures/$name').readAsBytesSync();

Uint8List _zip(Map<String, String> files) {
  final archive = Archive();
  for (final e in files.entries) {
    archive.addFile(ArchiveFile.string(e.key, e.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

String _backupText() =>
    encodeBackup(Backup(created: DateTime.utc(2026, 12, 13)));

/// Writes [bytes] to a new temporary file and returns its path.
String _onDisk(Uint8List bytes) {
  final dir = Directory.systemTemp.createTempSync('fdb-kind-');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/picked.bin')..writeAsBytesSync(bytes);
  return file.path;
}

Matcher _formatError(String message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', message),
);

void main() {
  group('detectImportFileKind', () {
    test('a FirstDay backup is told apart by its contents', () {
      expect(
        detectImportFileKind(_bytes(_backupText())),
        ImportFileKind.firstDayBackup,
      );
    });

    test('a FirstDay backup with a byte order mark and white space', () {
      final bytes = Uint8List.fromList([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode(' \r\n\t${_backupText()}'),
      ]);
      expect(detectImportFileKind(bytes), ImportFileKind.firstDayBackup);
    });

    test('a notes backup archive', () {
      expect(
        detectImportFileKind(_fixture('synthetic_andbible.abdb.zip')),
        ImportFileKind.notesArchive,
      );
    });

    test('a modules backup archive', () {
      expect(
        detectImportFileKind(_fixture('synthetic_andbible.abmd.zip')),
        ImportFileKind.modulesArchive,
      );
    });

    test('a file that is no backup is refused with a plain message', () {
      expect(
        () => detectImportFileKind(_bytes('hello')),
        _formatError(unknownBackupArchiveMessage),
      );
      expect(
        () => detectImportFileKind(Uint8List(0)),
        _formatError(unknownBackupArchiveMessage),
      );
      expect(
        () => detectImportFileKind(_bytes('[1, 2, 3]')),
        _formatError(unknownBackupArchiveMessage),
      );
    });

    test('a ZIP file that is no backup archive is refused', () {
      expect(
        () => detectImportFileKind(_zip({'photo.txt': 'not a backup'})),
        _formatError(unknownBackupArchiveMessage),
      );
      expect(
        () => detectImportFileKind(
          _zip({'AndBibleBackupManifest.json': 'not json'}),
        ),
        _formatError(unknownBackupArchiveMessage),
      );
    });

    test('a backup archive in an unknown format is refused', () {
      expect(
        () => detectImportFileKind(
          _zip({
            'AndBibleBackupManifest.json': jsonEncode({
              'backupType': 'SOMETHING_ELSE',
              'manifestVersion': 1,
            }),
          }),
        ),
        _formatError(unsupportedBackupArchiveMessage),
      );
      expect(
        () => detectImportFileKind(
          _zip({
            'AndBibleBackupManifest.json': jsonEncode({
              'backupType': 'DB_BACKUP',
              'manifestVersion': 2,
            }),
          }),
        ),
        _formatError(unsupportedBackupArchiveMessage),
      );
    });

    test('messages the reader can see never name another app', () {
      for (final message in [
        unknownBackupArchiveMessage,
        unsupportedBackupArchiveMessage,
      ]) {
        expect(message.toLowerCase(), isNot(contains('andbible')));
      }
    });
  });

  group('detectImportFileKindInFile', () {
    test('tells each kind apart from a file on disk', () {
      expect(
        detectImportFileKindInFile(_onDisk(_bytes(_backupText()))),
        ImportFileKind.firstDayBackup,
      );
      expect(
        detectImportFileKindInFile(
          _onDisk(_fixture('synthetic_andbible.abdb.zip')),
        ),
        ImportFileKind.notesArchive,
      );
      expect(
        detectImportFileKindInFile(
          _onDisk(_fixture('synthetic_andbible.abmd.zip')),
        ),
        ImportFileKind.modulesArchive,
      );
    });

    test('refuses other files, including a damaged ZIP', () {
      expect(
        () => detectImportFileKindInFile(_onDisk(_bytes('plain text'))),
        _formatError(unknownBackupArchiveMessage),
      );
      // A ZIP signature with nothing valid after it.
      final damaged = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 1, 2, 3]);
      expect(
        () => detectImportFileKindInFile(_onDisk(damaged)),
        _formatError(unknownBackupArchiveMessage),
      );
    });

    test('a missing file gives a plain message', () {
      final dir = Directory.systemTemp.createTempSync('fdb-kind-');
      addTearDown(() => dir.deleteSync(recursive: true));
      expect(
        () => detectImportFileKindInFile('${dir.path}/gone.bin'),
        _formatError('The file could not be read.'),
      );
    });

    test('runs on a background isolate', () async {
      expect(
        await detectImportFileKindInFileInBackground(
          _onDisk(_fixture('synthetic_andbible.abmd.zip')),
        ),
        ImportFileKind.modulesArchive,
      );
    });
  });

  group('readBackupBytes', () {
    test('reads a FirstDay backup and drops a byte order mark', () {
      final bytes = Uint8List.fromList([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode(_backupText()),
      ]);
      expect(readBackupBytes(bytes).created, DateTime.utc(2026, 12, 13));
    });

    test('refuses text that is not UTF-8', () {
      expect(
        () => readBackupBytes(Uint8List.fromList([0x7B, 0xFF, 0xFE, 0x7D])),
        _formatError('Not a FirstDay Bible backup file'),
      );
    });

    test('refuses files over the size limit before decoding them', () {
      expect(
        () => readBackupBytes(Uint8List(maxBackupFileLength + 1)),
        _formatError('Backup file is too large'),
      );
    });
  });
}
