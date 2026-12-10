// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';
import 'dart:typed_data';

import 'package:firstday_bible/src/backup/sqlite_reader.dart';
import 'package:firstday_bible/src/backup/zip_reader.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _fixture(String name) =>
    File('test/backup/fixtures/$name').readAsBytesSync();

void main() {
  group('ZipReader', () {
    test('lists and inflates entries from a real ZIP archive', () {
      final zip = ZipReader(_fixture('synthetic_andbible.abdb.zip'));
      expect(zip.contains('AndBibleBackupManifest.json'), isTrue);
      expect(zip.contains('db/bookmarks.sqlite3'), isTrue);
      expect(zip.readEntry('does/not/exist'), isNull);
      final manifest = zip.readEntry('AndBibleBackupManifest.json');
      expect(manifest, isNotNull);
      expect(manifest!.length, greaterThan(20));
    });

    test('enforces entry and total byte size limits', () {
      final bytes = _fixture('synthetic_andbible.abdb.zip');
      final small = ZipReader(bytes, maxEntryBytes: 10);
      expect(
        () => small.readEntry('AndBibleBackupManifest.json'),
        throwsFormatException,
      );
      final tinyTotal = ZipReader(bytes, maxTotalBytes: 20);
      expect(
        () => tinyTotal.readEntry('AndBibleBackupManifest.json'),
        throwsFormatException,
      );
    });

    test('refuses non-ZIP bytes', () {
      expect(
        () => ZipReader(Uint8List.fromList('not a zip'.codeUnits)),
        throwsFormatException,
      );
    });
  });

  group('SqliteReader', () {
    test('reads multi-page B-trees, overflow pages and all SQLite types', () {
      final db = SqliteReader(_fixture('synthetic_sqlite_types.sqlite3'));
      expect(db.userVersion, 42);
      expect(db.hasTable('Items'), isTrue);
      expect(db.tableColumns('Items'), ['id', 'num', 'ratio', 'label', 'raw']);

      final rows = db.readTable('Items');
      expect(rows, hasLength(119));

      expect(rows[0]['id'], 1);
      expect(rows[0]['num'], 0);
      expect(rows[0]['ratio'], 0.0);
      expect(rows[0]['label'], 'zero');
      expect(rows[0]['raw'], Uint8List.fromList([0x00, 0xff]));

      expect(rows[1]['id'], 2);
      expect(rows[1]['num'], 1);
      expect(rows[1]['ratio'], 3.5);

      expect(rows[2]['num'], -42);
      expect(rows[2]['ratio'], -12.25);
      expect(rows[2]['raw'], isNull);

      expect(rows[3]['num'], -50000);
      expect(rows[3]['ratio'], 0.125);

      // Overflow text (> 3 KB across multiple 1 KB pages) + 6-byte epoch ms.
      expect(rows[4]['num'], 1764666400000);
      final overflow = rows[4]['label']! as String;
      expect(overflow, startsWith('Overflow payload 0123456789abcdef'));
      expect(overflow.length, 'Overflow payload '.length + 16 * 200);
      expect(rows[4]['raw'], Uint8List.fromList(List.generate(16, (i) => i)));

      // Last row confirms interior B-tree page traversal.
      expect(rows.last['id'], 119);
      expect(rows.last['num'], 119000);
      expect(rows.last['label'], 'row-119-padding-text-for-interior-pages');
    });

    test('parses CREATE TABLE columns and ignores table constraints', () {
      final parsed = parseCreateTableColumns(
        'CREATE TABLE `Sample` ('
        '`id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, '
        '`name` TEXT NOT NULL, '
        '`note` TEXT DEFAULT "a, b", '
        'FOREIGN KEY(`id`) REFERENCES `Other`(`id`), '
        'PRIMARY KEY(`id`, `name`)'
        ')',
      );
      expect(parsed.columns, ['id', 'name', 'note']);
      expect(parsed.rowIdColumnIndex, 0);
    });

    test('refuses non-SQLite bytes', () {
      expect(
        () => SqliteReader(Uint8List.fromList(List.filled(128, 0))),
        throwsFormatException,
      );
    });
  });
}
