// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/annotations/verse_mark.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:flutter_test/flutter_test.dart';

final BibleBook john = bookByCode('JHN')!;
final VerseRef john316 = VerseRef(john, 3, 16);
final VerseRef gen11 = VerseRef(bookByCode('GEN')!, 1, 1);

void main() {
  test('parseVerseCode accepts real verses and refuses the rest', () {
    expect(parseVerseCode('JHN.3.16'), john316);
    expect(parseVerseCode('JHN.22.1'), isNull); // John has 21 chapters
    expect(parseVerseCode('XYZ.1.1'), isNull);
    expect(parseVerseCode('JHN.3.0'), isNull);
    expect(parseVerseCode('JHN.3.177'), isNull);
    expect(parseVerseCode('JHN.3.16 '), isNull);
    expect(parseVerseCode(316), isNull);
  });

  test('bookmark, highlight and note combine, and empty marks go', () async {
    final store = MemoryAnnotationStore();
    final a = Annotations(store, clock: () => DateTime.utc(2026, 12, 8));
    await a.load();

    a.setBookmarked(john316, bookmarked: true);
    a.setHighlight(john316, HighlightColor.green);
    a.setNote(john316, '  God so loved  ');
    final mark = a[john316]!;
    expect(mark.bookmarked, isTrue);
    expect(mark.highlight, HighlightColor.green);
    expect(mark.note, 'God so loved');

    a
      ..setBookmarked(john316, bookmarked: false)
      ..setHighlight(john316, null)
      ..setNote(john316, '   ');
    expect(a[john316], isNull);
    expect(a.all, isEmpty);
  });

  test('marks are saved and read back, in Bible order', () async {
    final store = MemoryAnnotationStore();
    final a = Annotations(store, clock: () => DateTime.utc(2026, 12, 8));
    await a.load();
    a
      ..setNote(john316, 'note')
      ..setHighlight(gen11, HighlightColor.yellow);
    await a.saved;

    final b = Annotations(store);
    await b.load();
    expect(b.all.map((m) => m.ref), [gen11, john316]);
    expect(b[john316]!.note, 'note');
    expect(b[gen11]!.highlight, HighlightColor.yellow);
    expect(b.inChapter(john, 3).keys, [16]);
    expect(b[john316]!.created, DateTime.utc(2026, 12, 8));
  });

  test('damaged entries are skipped, the rest are kept', () {
    final text = jsonEncode({
      'format': annotationsFormat,
      'version': 1,
      'marks': [
        {'ref': 'JHN.3.16', 'bookmark': true, 'created': '2026-12-08T00:00Z'},
        {'ref': 'NOPE.1.1', 'bookmark': true, 'created': '2026-12-08T00:00Z'},
        {'ref': 'GEN.1.1', 'bookmark': true},
        {'ref': 'GEN.1.2', 'highlight': 'plaid', 'created': '2026-12-08'},
        'junk',
        null,
      ],
    });
    final marks = decodeAnnotations(text);
    expect(marks.keys, [john316]);
  });

  test('other files and newer versions are refused', () {
    expect(() => decodeAnnotations('[]'), throwsFormatException);
    expect(() => decodeAnnotations('{"format":"x"}'), throwsFormatException);
    expect(
      () => decodeAnnotations(
        jsonEncode({
          'format': annotationsFormat,
          'version': 99,
          'marks': <Object>[],
        }),
      ),
      throwsFormatException,
    );
  });

  test('a file that cannot be read is never overwritten', () async {
    final store = MemoryAnnotationStore('not json');
    final a = Annotations(store);
    await a.load();
    expect(a.loadError, isNotNull);
    a.setBookmarked(john316, bookmarked: true);
    await a.saved;
    expect(store.text, 'not json');
  });

  test(
    'a save that fails is reported, and cleared by one that works',
    () async {
      final store = _FullStore();
      final a = Annotations(store);
      await a.load();
      var told = 0;
      a.addListener(() => told++);
      a.setNote(john316, 'one');
      await a.saved;
      expect(a.saveError, isNotNull);
      expect(told, 2);
      await expectLater(
        a.replaceAll(marks: const {}, labels: const [], pads: const []),
        throwsA(isA<AnnotationsNotSaved>()),
      );
      store.full = false;
      a.setNote(john316, 'two');
      await a.saved;
      expect(a.saveError, isNull);
      expect(store.text, contains('two'));
    },
  );

  test('changes made while loading are kept and saved', () async {
    final store = MemoryAnnotationStore(
      encodeAnnotations([
        VerseMark(ref: gen11, bookmarked: true, created: DateTime.utc(2026)),
      ]),
    );
    final a = Annotations(store)..setNote(john316, 'early');
    await a.load();
    await a.saved;
    final b = Annotations(store);
    await b.load();
    expect(b.all.map((m) => m.ref), [gen11, john316]);
  });

  test('remove and restore', () async {
    final a = Annotations(MemoryAnnotationStore());
    await a.load();
    a.setBookmarked(john316, bookmarked: true);
    final mark = a[john316]!;
    a.remove(john316);
    expect(a[john316], isNull);
    a.restore(mark);
    expect(a[john316]!.bookmarked, isTrue);
  });

  test('long notes are cut to the limit', () {
    final m = VerseMark(
      ref: john316,
      note: 'x' * (maxNoteLength + 10),
      created: DateTime.utc(2026),
    );
    expect(m.note.length, maxNoteLength);
  });

  test('file store writes through a temporary file', () async {
    final dir = Directory.systemTemp.createTempSync('fdb_annotations');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = FileAnnotationStore(File('${dir.path}/sub/a.json'));
    expect(await store.read(), isNull);
    await store.write('{"hello":1}');
    expect(await store.read(), '{"hello":1}');
    expect(File('${dir.path}/sub/a.json.tmp').existsSync(), isFalse);
  });
}

/// A store on a device with no space left.
class _FullStore extends MemoryAnnotationStore {
  bool full = true;

  @override
  Future<void> write(String text) async {
    if (full) throw const FileSystemException('No space left on device');
    await super.write(text);
  }
}
