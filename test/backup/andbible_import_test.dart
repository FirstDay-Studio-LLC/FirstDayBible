// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:firstday_bible/src/annotations/study_pad.dart';
import 'package:firstday_bible/src/annotations/verse_mark.dart';
import 'package:firstday_bible/src/backup/andbible_import.dart';
import 'package:firstday_bible/src/backup/backup.dart';
import 'package:firstday_bible/src/backup/kjv_ordinals.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/memorize/memory_text.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _fixture(String name) =>
    File('test/backup/fixtures/$name').readAsBytesSync();

final VerseRef _gen11 = VerseRef(bookByCode('GEN')!, 1, 1);
final VerseRef _gen12 = VerseRef(bookByCode('GEN')!, 1, 2);
final VerseRef _pro1525 = VerseRef(bookByCode('PRO')!, 15, 25);
final VerseRef _mat11 = VerseRef(bookByCode('MAT')!, 1, 1);
final VerseRef _john316 = VerseRef(bookByCode('JHN')!, 3, 16);
final VerseRef _john317 = VerseRef(bookByCode('JHN')!, 3, 17);
final VerseRef _john318 = VerseRef(bookByCode('JHN')!, 3, 18);
final VerseRef _rev2221 = VerseRef(bookByCode('REV')!, 22, 21);

void main() {
  group('KJV ordinals', () {
    test('maps canonical KJV ordinals to and from VerseRef', () {
      expect(kjvOrdinalToVerseRef(4), _gen11);
      expect(kjvOrdinalToVerseRef(17497), _pro1525);
      expect(kjvOrdinalToVerseRef(24118), _mat11);
      expect(kjvOrdinalToVerseRef(27182), _john316);
      expect(kjvOrdinalToVerseRef(32359), _rev2221);

      expect(verseRefToKjvOrdinal(_gen11), 4);
      expect(verseRefToKjvOrdinal(_pro1525), 17497);
      expect(verseRefToKjvOrdinal(_mat11), 24118);
      expect(verseRefToKjvOrdinal(_john316), 27182);
      expect(verseRefToKjvOrdinal(_rev2221), 32359);

      // Intro slots: Bible/OT/book intros return null; chapter intro -> 1.
      expect(kjvOrdinalToVerseRef(0), isNull);
      expect(kjvOrdinalToVerseRef(1), isNull);
      expect(kjvOrdinalToVerseRef(2), isNull);
      expect(kjvOrdinalToVerseRef(3), _gen11);
      expect(kjvOrdinalToVerseRef(32360), isNull);
    });
  });

  group('helpers', () {
    test('maps ARGB highlight colors to closest HighlightColor', () {
      expect(nearestHighlightColor(0xFFFFFF00), HighlightColor.yellow);
      expect(nearestHighlightColor(0xFF00FF00), HighlightColor.green);
      expect(nearestHighlightColor(0xFF0000FF), HighlightColor.blue);
      expect(nearestHighlightColor(0xFFFF00FF), HighlightColor.pink);
      expect(nearestHighlightColor(0xFFFFA500), HighlightColor.orange);
    });

    test('strips basic HTML notes cleanly', () {
      expect(
        stripSimpleHtml('<p>First line<br/><b>Second</b> &amp; third</p>'),
        'First line\nSecond & third',
      );
    });
  });

  group('readAndBibleBackup', () {
    test('imports synthetic .abdb backup and reports skipped items', () {
      final report = readAndBibleBackup(
        _fixture('synthetic_andbible.abdb.zip'),
        now: DateTime.utc(2026, 12, 10),
      );
      expect(report.andBibleVersion, 1288);
      final backup = report.backup;

      // System labels (__*) and unused EXAMPLE label are excluded.
      final labelNames = {for (final l in backup.labels) l.name};
      expect(labelNames, {'Yellow', 'Promises'});
      final labelIdByName = {for (final l in backup.labels) l.name: l.id};

      // Genesis 1:1 bookmark with yellow highlight, HTML-stripped note, labels.
      final genMark = backup.marks[_gen11]!;
      expect(genMark.bookmarked, isTrue);
      expect(genMark.highlight, HighlightColor.yellow);
      expect(genMark.note, 'In the beginning\nGod created & spoke.');
      final expectedLabels = {
        labelIdByName['Yellow'],
        labelIdByName['Promises'],
      };
      expect(genMark.labels, expectedLabels);

      // John 3:16-18 ranged bookmark: note on first verse, highlight on all 3.
      expect(backup.marks[_john316]!.note, 'Gospel summary');
      expect(backup.marks[_john316]!.highlight, HighlightColor.blue);
      expect(backup.marks[_john317]!.note, isEmpty);
      expect(backup.marks[_john317]!.bookmarked, isTrue);
      expect(backup.marks[_john318]!.bookmarked, isTrue);

      // Proverbs 15:25 with __UNLABELED__ stays a plain bookmark.
      final proMark = backup.marks[_pro1525]!;
      expect(proMark.bookmarked, isTrue);
      expect(proMark.highlight, isNull);
      expect(proMark.labels, isEmpty);

      // StudyPad "Promises" interleaves verses & text in orderNumber order.
      expect(backup.pads, hasLength(1));
      final pad = backup.pads.single;
      expect(pad.title, 'Promises');
      expect(pad.entries, hasLength(3));
      expect((pad.entries[0] as PadVerses).start, _gen11);
      expect((pad.entries[0] as PadVerses).end, isNull);
      expect((pad.entries[1] as PadText).text, 'Key reflection');
      expect((pad.entries[2] as PadVerses).start, _john316);
      expect((pad.entries[2] as PadVerses).end, _john318);

      // Memory verses and targets from progress.sqlite3.
      final memByRef = {for (final v in backup.memory) v.ref: v};
      expect(memByRef[_pro1525]?.level, MemoryLevel.blank);
      expect(memByRef[_gen11]?.level, MemoryLevel.read);
      expect(memByRef[_gen12]?.level, MemoryLevel.read);
      expect(backup.readingDates, hasLength(2));

      // Supported reading plan imported; unsupported plan reported.
      expect(backup.plans, hasLength(1));
      expect(backup.plans.single.planId, 'new-testament-90');
      expect(backup.plans.single.done[0], {0, 2});

      // Report lists everything that could not be imported.
      final notices = report.notices;
      expect(report.hasNotices, isTrue);
      expect(notices, anyElement(contains('outside the 66-book KJV canon')));
      expect(notices, anyElement(contains('non-Bible bookmark')));
      expect(notices, anyElement(contains('y1_mcheyne')));
      expect(notices, anyElement(contains('My Documents')));
      expect(notices, anyElement(contains('workspaces')));

      // Imported backup round-trips cleanly through FirstDay's own format.
      final roundTrip = readBackup(encodeBackup(backup));
      expect(roundTrip.marks.keys.toSet(), backup.marks.keys.toSet());
      expect(roundTrip.pads.single.entries, hasLength(3));
    });

    test('a verse range that ends far outside the Bible stops at its end', () {
      final backup = readAndBibleBackup(_fixture('huge_verse_range.abdb.zip'))
          .backup;
      expect(backup.marks.keys.toList(), [
        VerseRef(_rev2221.book, 22, 20),
        _rev2221,
      ]);
      expect({for (final v in backup.memory) v.ref}, {_gen11, _rev2221});
    });

    test('importing again keeps a study pad edited since', () {
      Backup import(DateTime now) => readAndBibleBackup(
        _fixture('synthetic_andbible.abdb.zip'),
        now: now,
      ).backup;
      final first = import(DateTime.utc(2026, 12, 10));
      final edited = first.pads.single.copyWith(
        title: 'Mine now',
        updated: DateTime.utc(2026, 12, 11),
      );
      final current = Backup(
        created: first.created,
        marks: first.marks,
        labels: first.labels,
        pads: [edited],
        memory: first.memory,
        plans: first.plans,
        readingDates: first.readingDates,
        settings: first.settings,
      );
      final merged = mergeBackup(current, import(DateTime.utc(2026, 12, 20)));
      expect(merged.pads.single.title, 'Mine now');
    });

    test('refuses module backups with a clear message', () {
      expect(
        () => readAndBibleBackup(_fixture('synthetic_andbible.abmd.zip')),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('modules backup'), isNot(contains('AndBible'))),
          ),
        ),
      );
    });

    test('refuses ZIP archives without a valid AndBible manifest', () {
      final emptyArchive = Archive()
        ..addFile(ArchiveFile.string('hello.txt', 'hi'));
      final noManifest = Uint8List.fromList(ZipEncoder().encode(emptyArchive));
      expect(() => readAndBibleBackup(noManifest), throwsFormatException);

      final badVersion = Archive()
        ..addFile(
          ArchiveFile.string(
            'AndBibleBackupManifest.json',
            '{"backupType":"DB_BACKUP","manifestVersion":99}',
          ),
        );
      final badBytes = Uint8List.fromList(ZipEncoder().encode(badVersion));
      expect(() => readAndBibleBackup(badBytes), throwsFormatException);
    });
  });
}
