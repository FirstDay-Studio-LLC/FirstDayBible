// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/memorize/memory_text.dart';
import 'package:firstday_bible/src/memorize/memory_verses.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final john = bookByCode('JHN')!;
  final ref = VerseRef(john, 3, 16);
  final other = VerseRef(john, 1, 1);

  test('add, practice and remove are saved and read back', () {
    final store = MemorySettingsStore();
    final memory = MemoryVerses(store, clock: () => DateTime(2026, 12, 8, 9));
    expect(memory.add(ref), isTrue);
    expect(memory.add(other), isTrue);
    memory.recordPractice(ref, MemoryLevel.most);
    memory.recordPractice(ref, MemoryLevel.blank);

    final again = MemoryVerses(store);
    expect([for (final v in again.all) v.ref], [other, ref]);
    final saved = again[ref]!;
    expect(saved.level, MemoryLevel.blank);
    expect(saved.practiceCount, 2);
    expect(saved.lastPracticed, DateTime.utc(2026, 12, 8));
    expect(again[other]!.practiceCount, 0);

    again.remove(ref);
    expect(MemoryVerses(store).contains(ref), isFalse);
    again.restore(saved);
    expect(MemoryVerses(store)[ref]!.practiceCount, 2);
  });

  test('practicing a verse not in the list adds it', () {
    final memory = MemoryVerses(MemorySettingsStore());
    memory.recordPractice(ref, MemoryLevel.half);
    expect(memory.contains(ref), isTrue);
  });

  test('damaged saved values are skipped', () {
    final store = MemorySettingsStore({
      SettingKeys.memoryVerses: jsonEncode({
        'v': 1,
        'verses': [
          {'ref': 'JHN.3.16', 'level': 3, 'count': 4, 'last': '2026-12-01'},
          {'ref': 'JHN.3.16-18'},
          {'ref': 'XXX.1.1'},
          {'ref': 'JHN.3'},
          {'ref': 'JHN.1.1', 'level': 'x', 'count': -2, 'last': '2026-02-31'},
          'junk',
          {'ref': 'JHN.3.16', 'count': 9},
        ],
      }),
    });
    final memory = MemoryVerses(store);
    expect(memory.all.length, 2);
    expect(memory[ref]!.practiceCount, 4);
    expect(memory[ref]!.level, MemoryLevel.most);
    final bad = memory[other]!;
    expect(bad.level, MemoryLevel.read);
    expect(bad.practiceCount, 0);
    expect(bad.lastPracticed, isNull);

    expect(
      MemoryVerses(MemorySettingsStore({SettingKeys.memoryVerses: '{'})).all,
      isEmpty,
    );
    expect(
      MemoryVerses(MemorySettingsStore({SettingKeys.memoryVerses: '[]'})).all,
      isEmpty,
    );
  });

  test('the list has a limit', () {
    final memory = MemoryVerses(MemorySettingsStore());
    var added = 0;
    outer:
    for (final book in bibleBooks) {
      for (var c = 1; c <= book.chapterCount; c++) {
        for (var v = 1; v <= 3; v++) {
          if (!memory.add(VerseRef(book, c, v))) break outer;
          added++;
        }
      }
    }
    expect(added, maxMemoryVerses);
    expect(memory.add(VerseRef(john, 21, 25)), isFalse);
  });

  test('memory verses and read aloud speed are kept by the phone store', () {
    expect(settingKeys, contains(SettingKeys.memoryVerses));
    expect(settingKeys, contains(SettingKeys.readAloudSpeed));
  });
}
