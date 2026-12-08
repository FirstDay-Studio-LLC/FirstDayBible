// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/annotations/label.dart';
import 'package:firstday_bible/src/annotations/verse_mark.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:flutter_test/flutter_test.dart';

final VerseRef john316 = VerseRef(bookByCode('JHN')!, 3, 16);
final VerseRef gen11 = VerseRef(bookByCode('GEN')!, 1, 1);

Future<Annotations> loaded([MemoryAnnotationStore? store]) async {
  final a = Annotations(
    store ?? MemoryAnnotationStore(),
    clock: () => DateTime.utc(2026, 12, 8),
  );
  await a.load();
  return a;
}

void main() {
  test('label names are cleaned and ids checked', () {
    expect(cleanLabelName('  Promises   of\tGod '), 'Promises of God');
    expect(cleanLabelName('x' * 100).length, maxLabelNameLength);
    expect(isLabelId('abc123'), isTrue);
    expect(isLabelId('ABC'), isFalse);
    expect(isLabelId('a b'), isFalse);
    expect(isLabelId(''), isFalse);
    expect(isLabelId('a' * 25), isFalse);
    expect(Label.fromJson({'id': '../x', 'name': 'Bad'}), isNull);
    expect(Label.fromJson({'id': 'ok', 'name': '   '}), isNull);
  });

  test('create, rename and refuse duplicate names', () async {
    final a = await loaded();
    final prayer = a.createLabel(' Prayer ')!;
    expect(prayer.name, 'Prayer');
    expect(a.createLabel('prayer'), prayer); // same name, any case
    expect(a.createLabel('   '), isNull);
    final hope = a.createLabel('Hope')!;
    expect(hope.id, isNot(prayer.id));
    expect(a.labels.map((l) => l.name), ['Hope', 'Prayer']);

    expect(a.renameLabel(hope.id, 'PRAYER'), isFalse);
    expect(a.renameLabel(hope.id, 'Assurance'), isTrue);
    expect(a.labels.map((l) => l.name), ['Assurance', 'Prayer']);
  });

  test('labels go on verses, and a verse with only a label is kept', () async {
    final a = await loaded();
    final prayer = a.createLabel('Prayer')!;
    a.setLabel(john316, prayer.id, on: true);
    expect(a[john316]!.labels, {prayer.id});
    expect(a[john316]!.isEmpty, isFalse);
    expect(a.labelUseCount(prayer.id), 1);

    a.setLabel(john316, 'nosuchlabel', on: true);
    expect(a[john316]!.labels, {prayer.id});

    a.setLabel(john316, prayer.id, on: false);
    expect(a[john316], isNull);
  });

  test('deleting a label takes it off verses and drops empty ones', () async {
    final a = await loaded();
    final prayer = a.createLabel('Prayer')!;
    a
      ..setLabel(john316, prayer.id, on: true)
      ..setLabel(gen11, prayer.id, on: true)
      ..setBookmarked(gen11, bookmarked: true);
    final removed = a[john316]!;
    a.remove(john316);

    a.deleteLabel(prayer.id);
    expect(a.labels, isEmpty);
    expect(a[gen11]!.labels, isEmpty);
    expect(a[gen11]!.bookmarked, isTrue);

    // Undoing an earlier removal doesn't bring the deleted label back.
    a.restore(removed);
    expect(a[john316], isNull);
  });

  test('labels are saved and read back', () async {
    final store = MemoryAnnotationStore();
    final a = await loaded(store);
    final prayer = a.createLabel('Prayer')!;
    a
      ..setLabel(john316, prayer.id, on: true)
      ..setNote(john316, 'note');
    await a.saved;

    final b = await loaded(store);
    expect(b.labels, [prayer]);
    expect(b[john316]!.labels, {prayer.id});
    expect(b[john316]!.note, 'note');
  });

  test('version 1 files still load', () async {
    final text = jsonEncode({
      'format': annotationsFormat,
      'version': 1,
      'marks': [
        {
          'ref': 'JHN.3.16',
          'bookmark': true,
          'created': '2026-12-07T00:00:00Z',
        },
      ],
    });
    final file = readAnnotationsFile(text);
    expect(file.labels, isEmpty);
    expect(file.marks[john316]!.bookmarked, isTrue);
  });

  test('damaged label data is cleaned when read', () {
    final text = jsonEncode({
      'format': annotationsFormat,
      'version': annotationsVersion,
      'labels': [
        {'id': 'a1', 'name': 'Prayer'},
        {'id': 'a1', 'name': 'Duplicate id'},
        {'id': 'b2', 'name': 'PRAYER'},
        {'id': 'C!', 'name': 'Bad id'},
        'junk',
      ],
      'marks': [
        {
          'ref': 'JHN.3.16',
          'labels': ['a1', 'gone', 'BAD ID', 7],
          'created': '2026-12-07T00:00:00Z',
        },
        {
          'ref': 'GEN.1.1',
          'labels': ['gone'],
          'created': '2026-12-07T00:00:00Z',
        },
      ],
    });
    final file = readAnnotationsFile(text);
    expect(file.labels, [Label(id: 'a1', name: 'Prayer')]);
    expect(file.marks.keys, [john316]);
    expect(file.marks[john316]!.labels, {'a1'});
  });

  test('a verse keeps at most the allowed number of labels', () {
    final m = VerseMark(
      ref: john316,
      labels: [for (var i = 0; i < maxLabelsPerVerse + 5; i++) 'l$i'],
      created: DateTime.utc(2026),
    );
    expect(m.labels.length, maxLabelsPerVerse);
  });
}
