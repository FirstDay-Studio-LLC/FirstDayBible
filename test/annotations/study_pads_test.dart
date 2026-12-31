// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/annotations/study_pad.dart';
import 'package:firstday_bible/src/annotations/study_pads_page.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/memorize/memorize_page.dart'
    show memoryVerseText;
import 'package:flutter_test/flutter_test.dart';

import '../reader/fake_bible.dart';

final VerseRef john316 = VerseRef(bookByCode('JHN')!, 3, 16);
final VerseRef gen11 = VerseRef(bookByCode('GEN')!, 1, 1);
final VerseRef gen12 = VerseRef(bookByCode('GEN')!, 1, 2);
final VerseRef gen21 = VerseRef(bookByCode('GEN')!, 2, 1);

Future<Annotations> loaded([MemoryAnnotationStore? store]) async {
  var tick = 0;
  final a = Annotations(
    store ?? MemoryAnnotationStore(),
    clock: () => DateTime.utc(2026, 12, 8).add(Duration(seconds: tick++)),
  );
  await a.load();
  return a;
}

List<String> texts(StudyPad pad) => [
  for (final e in pad.entries)
    switch (e) {
      PadVerses() => e.passage.code,
      PadText() => e.text,
    },
];

void main() {
  test('titles are cleaned and empty ones refused', () async {
    expect(cleanPadTitle('  Sermon   on\tthe mount '), 'Sermon on the mount');
    expect(cleanPadTitle('x' * 200).length, maxPadTitleLength);
    final a = await loaded();
    expect(a.createPad('   '), isNull);
    final pad = a.createPad(' Grace ')!;
    expect(pad.title, 'Grace');
    expect(a.renamePad(pad.id, ''), isFalse);
    expect(a.renamePad(pad.id, 'Grace and faith'), isTrue);
    expect(a.pad(pad.id)!.title, 'Grace and faith');
  });

  test('entries are added, edited, moved and removed', () async {
    final a = await loaded();
    final pad = a.createPad('Grace')!;
    expect(a.addVersesToPad(pad.id, john316), isTrue);
    expect(a.addTextToPad(pad.id, '  God gives first.  '), isTrue);
    expect(a.addTextToPad(pad.id, '   '), isFalse);
    expect(a.addVersesToPad(pad.id, gen11, gen12), isTrue);
    expect(a.addVersesToPad('nosuchpad', gen11), isFalse);
    expect(texts(a.pad(pad.id)!), [
      'JHN.3.16',
      'God gives first.',
      'GEN.1.1-2',
    ]);
    expect(a.pad(pad.id)!.verseCount, 2);

    final ids = a.pad(pad.id)!.entries.map((e) => e.id).toList();
    expect(ids.toSet().length, 3);

    a.movePadEntry(pad.id, 2, 0);
    expect(texts(a.pad(pad.id)!), [
      'GEN.1.1-2',
      'JHN.3.16',
      'God gives first.',
    ]);
    a.movePadEntry(pad.id, 0, 9); // out of range: ignored
    expect(texts(a.pad(pad.id)!).first, 'GEN.1.1-2');

    a.setPadText(pad.id, ids[1], 'Grace comes first.');
    expect(texts(a.pad(pad.id)!).last, 'Grace comes first.');
    a.setPadText(pad.id, ids[0], 'not a text entry'); // verses: ignored
    expect(texts(a.pad(pad.id)!)[1], 'JHN.3.16');

    a.setPadText(pad.id, ids[1], '  '); // empty text removes the entry
    a.removePadEntry(pad.id, ids[0]);
    expect(texts(a.pad(pad.id)!), ['GEN.1.1-2']);
  });

  test('a backwards range is kept as one verse', () {
    final e = PadVerses('a1', gen12, gen11);
    expect(e.end, isNull);
    expect(e.passage.code, 'GEN.1.2');
  });

  test('pads are listed newest change first, deleted and restored', () async {
    final a = await loaded();
    final one = a.createPad('One')!;
    final two = a.createPad('Two')!;
    expect(a.pads.map((p) => p.title), ['Two', 'One']);
    a.addTextToPad(one.id, 'changed');
    expect(a.pads.map((p) => p.title), ['One', 'Two']);

    final removed = a.deletePad(two.id)!;
    expect(a.pads.map((p) => p.title), ['One']);
    a.restorePad(removed);
    expect(a.pads.map((p) => p.title), ['One', 'Two']);
    expect(a.deletePad('nosuchpad'), isNull);
  });

  test('a full pad refuses more entries', () async {
    final a = await loaded();
    final pad = a.createPad('Big')!;
    for (var i = 0; i < maxPadEntries; i++) {
      a.addTextToPad(pad.id, 'line $i');
    }
    expect(a.pad(pad.id)!.isFull, isTrue);
    expect(a.addVersesToPad(pad.id, john316), isFalse);
  });

  test('pads are saved and read back', () async {
    final store = MemoryAnnotationStore();
    final a = await loaded(store);
    final pad = a.createPad('Grace')!;
    a
      ..addVersesToPad(pad.id, john316)
      ..addTextToPad(pad.id, 'Note text')
      ..addVersesToPad(pad.id, gen11, gen21);
    await a.saved;

    final file = readAnnotationsFile(store.text!);
    expect(file.pads, hasLength(1));
    expect(texts(file.pads.single), [
      'JHN.3.16',
      'Note text',
      'GEN.1.1-GEN.2.1',
    ]);

    final b = await loaded(store);
    expect(texts(b.pad(pad.id)!), texts(a.pad(pad.id)!));
    expect(b.pad(pad.id)!.title, 'Grace');
  });

  test('damaged pads and entries are skipped', () {
    final text = jsonEncode({
      'format': annotationsFormat,
      'version': annotationsVersion,
      'marks': <Object>[],
      'pads': [
        'not a pad',
        {'id': '../x', 'title': 'Bad id', 'created': '2026-12-08T00:00:00Z'},
        {'id': 'p1', 'title': '  ', 'created': '2026-12-08T00:00:00Z'},
        {'id': 'p2', 'title': 'No date'},
        {
          'id': 'p3',
          'title': 'Good',
          'created': '2026-12-08T00:00:00Z',
          'entries': [
            {'id': 'e1', 'ref': 'JHN.3.16'},
            {'id': 'e1', 'text': 'repeated id'},
            {'id': 'e2', 'ref': 'XYZ.1.1'},
            {'id': 'e3', 'ref': 'GEN.1.1', 'end': 'bad'},
            {'id': 'e4', 'text': '   '},
            {'id': 'e5', 'text': 'Kept'},
            {'id': 'e6', 'text': 5},
            {'text': 'no id'},
          ],
        },
        {'id': 'p3', 'title': 'Same id', 'created': '2026-12-08T00:00:00Z'},
      ],
    });
    final file = readAnnotationsFile(text);
    expect(file.pads, hasLength(1));
    expect(file.pads.single.title, 'Good');
    expect(texts(file.pads.single), ['JHN.3.16', 'Kept']);
  });

  test('version 2 files without pads still load', () {
    final text = jsonEncode({
      'format': annotationsFormat,
      'version': 2,
      'labels': <Object>[],
      'marks': <Object>[],
    });
    expect(readAnnotationsFile(text).pads, isEmpty);
  });

  test('verse text for an entry, across chapters, with numbers', () {
    final bible = BibleText.parse(fakeBibleSource('BSB'));
    expect(padVersesText(bible, PadVerses('a', gen12)), 'Beta two. Gamma two.');
    expect(
      padVersesText(bible, PadVerses('a', gen11, gen21)),
      '1 BSB alpha one. 2 Beta two. Gamma two. 1 Genesis two one.',
    );
    expect(padVersesText(null, PadVerses('a', gen11)), isNull);
    final missing = VerseRef(bookByCode('REV')!, 1, 1);
    expect(padVersesText(bible, PadVerses('a', missing)), isNull);
  });

  test('a verse joined with the one before shows their text', () {
    final bible = BibleText.parse(
      '$bibleFileMagic\tT\tTest\nB\tGEN\nC\t1\nV\t1-2\tOne and two.\n'
      'V\t3\tThree.\n',
    );
    expect(padVersesText(bible, PadVerses('a', gen12)), 'One and two.');
    expect(
      padVersesText(bible, PadVerses('a', gen12, VerseRef(gen12.book, 1, 3))),
      '1-2 One and two. 3 Three.',
    );
    expect(memoryVerseText(bible, gen12), 'One and two.');
    expect(memoryVerseText(bible, VerseRef(gen12.book, 1, 4)), isNull);
  });
}
