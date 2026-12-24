// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/backup/backup.dart'
    show maxBackupSettingLength;
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/progress/chapters_read.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final genesis = bookByCode('GEN')!;
  final john = bookByCode('JHN')!;

  test('remembers chapters, saved in runs', () {
    final store = MemorySettingsStore();
    final chapters = ChaptersRead(store);
    for (final c in [3, 1, 2, 7]) {
      chapters.setRead(genesis, c, read: true);
    }
    chapters
      ..setRead(john, 3, read: true)
      ..setRead(john, 99, read: true);
    expect(store.values[SettingKeys.chaptersRead], 'GEN:1-3.7,JHN:3');

    final again = ChaptersRead(store);
    expect(again.countIn(genesis), 4);
    expect(again.isRead(genesis, 7), isTrue);
    expect(again.isRead(genesis, 4), isFalse);
    again.setRead(genesis, 2, read: false);
    expect(store.values[SettingKeys.chaptersRead], 'GEN:1.3.7,JHN:3');
    again.clear();
    expect(again.count(bibleBooks), 0);
  });

  test('ignores damaged saved chapters', () {
    final store = MemorySettingsStore();
    store.values[SettingKeys.chaptersRead] =
        'GEN:1-2.x.900,NOPE:1,JHN,:,EXO:0-2,LEV:1-2-3,NUM:-';
    final chapters = ChaptersRead(store);
    expect(chapters.countIn(genesis), 2);
    expect(chapters.count(bibleBooks), 4);
  });

  test('counts only the whole chapters of a reading plan', () {
    final chapters = ChaptersRead(MemorySettingsStore())
      ..addPassages([
        Passage.chapter(genesis, 5),
        Passage.verses(VerseRef(john, 3, 16)),
      ]);
    expect(chapters.isRead(genesis, 5), isTrue);
    expect(chapters.isRead(john, 3), isFalse);
  });

  test('always fits in a backup', () {
    final store = MemorySettingsStore();
    final chapters = ChaptersRead(store);
    for (final book in bibleBooks) {
      for (var c = 1; c <= book.chapterCount; c += 2) {
        chapters.setRead(book, c, read: true);
      }
    }
    expect(
      (store.values[SettingKeys.chaptersRead]! as String).length,
      lessThan(maxBackupSettingLength),
    );
  });
}
