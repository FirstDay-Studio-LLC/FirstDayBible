// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('defaults when nothing is saved', () {
    final s = AppSettings(MemorySettingsStore());
    expect(s.themeMode, ThemeMode.system);
    expect(s.accent, AccentChoice.blue);
    expect(s.textSize, defaultTextSize);
  });

  test('changes are saved and read back', () {
    final store = MemorySettingsStore();
    var notified = 0;
    AppSettings(store)
      ..addListener(() => notified++)
      ..themeMode = ThemeMode.dark
      ..accent = AccentChoice.teal
      ..textSize = 24.4;
    expect(notified, 3);
    expect(store.values, {
      SettingKeys.themeMode: 'dark',
      SettingKeys.accent: 'teal',
      SettingKeys.textSize: 24,
    });

    final again = AppSettings(store);
    expect(again.themeMode, ThemeMode.dark);
    expect(again.accent, AccentChoice.teal);
    expect(again.textSize, 24);
  });

  test('setting the same value does not notify', () {
    var notified = 0;
    AppSettings(MemorySettingsStore())
      ..addListener(() => notified++)
      ..themeMode = ThemeMode.system
      ..accent = AccentChoice.blue
      ..textSize = defaultTextSize;
    expect(notified, 0);
  });

  test('text size is kept within limits', () {
    final s = AppSettings(MemorySettingsStore())..textSize = 100;
    expect(s.textSize, maxTextSize);
    s.textSize = 2;
    expect(s.textSize, minTextSize);
    expect(
      AppSettings(MemorySettingsStore({SettingKeys.textSize: 999})).textSize,
      maxTextSize,
    );
  });

  test('unknown or wrongly typed saved values fall back to defaults', () {
    final s = AppSettings(
      MemorySettingsStore({
        SettingKeys.themeMode: 'neon',
        SettingKeys.accent: 42,
        SettingKeys.textSize: 'big',
      }),
    );
    expect(s.themeMode, ThemeMode.system);
    expect(s.accent, AccentChoice.blue);
    expect(s.textSize, defaultTextSize);
  });

  group('ReadingPlace', () {
    test('is null until something is saved', () {
      expect(ReadingPlace.load(MemorySettingsStore()), isNull);
    });

    test('saves and loads', () async {
      final store = MemorySettingsStore();
      await ReadingPlace(BundledBible.kjv, bookByCode('JHN')!, 3).save(store);
      final place = ReadingPlace.load(store)!;
      expect(place.translation, BundledBible.kjv);
      expect(place.book.code, 'JHN');
      expect(place.chapter, 3);
      expect(place.compareWith, isNull);
    });

    test('saves and loads the split view translation', () async {
      final store = MemorySettingsStore();
      final saved = ReadingPlace(
        BundledBible.bsb,
        bookByCode('PSA')!,
        23,
        compareWith: BundledBible.kjv,
      );
      await saved.save(store);
      expect(ReadingPlace.load(store), saved);

      await ReadingPlace(BundledBible.bsb, bookByCode('PSA')!, 23).save(store);
      expect(ReadingPlace.load(store)!.compareWith, isNull);
    });

    test('ignores broken values', () {
      expect(
        ReadingPlace.load(MemorySettingsStore({SettingKeys.book: 'XYZ'})),
        isNull,
      );
      final place = ReadingPlace.load(
        MemorySettingsStore({
          SettingKeys.book: 'JUD',
          SettingKeys.chapter: 9,
          SettingKeys.translation: 'nope',
          SettingKeys.compareWith: 'nope',
        }),
      )!;
      expect(place.book.code, 'JUD');
      expect(place.chapter, 1);
      expect(place.translation, defaultBible);
      expect(place.compareWith, isNull);

      final same = ReadingPlace.load(
        MemorySettingsStore({
          SettingKeys.book: 'JUD',
          SettingKeys.translation: 'KJV',
          SettingKeys.compareWith: 'KJV',
        }),
      )!;
      expect(same.compareWith, isNull);
    });
  });

  test('recent Bibles keep imported modules in order with bundled ones', () {
    final store = MemorySettingsStore();
    AppSettings(store)
      ..noteBibleUsed(BundledBible.kjv)
      ..noteSwordBibleUsed('ImpBible')
      ..noteBibleUsed(BundledBible.web);
    final back = AppSettings(store);
    expect(back.recentBibleKeys, ['WEB', 'sword:ImpBible', 'KJV']);
    expect(back.recentBibles, [BundledBible.web, BundledBible.kjv]);

    store.values[SettingKeys.recentBibles] = 'sword:../x,KJV,nope,sword:A';
    expect(AppSettings(store).recentBibleKeys, ['KJV', 'sword:A']);
  });

  test('the default Bible is the KJV', () {
    expect(defaultBible, BundledBible.kjv);
  });

  test('recent Bibles, history and the verse step are saved', () {
    final store = MemorySettingsStore();
    final gen1 = ChapterPlace(bookByCode('GEN')!, 1);
    final jhn3 = ChapterPlace(bookByCode('JHN')!, 3);
    AppSettings(store)
      ..noteBibleUsed(BundledBible.kjv)
      ..noteBibleUsed(BundledBible.web)
      ..noteBibleUsed(BundledBible.kjv)
      ..noteChapterRead(gen1)
      ..noteChapterRead(jhn3)
      ..noteChapterRead(gen1)
      ..pickVerse = true
      ..booksDownColumns = true;

    final back = AppSettings(store);
    expect(back.recentBibles, [BundledBible.kjv, BundledBible.web]);
    expect(back.history, [gen1, jhn3]);
    expect(back.pickVerse, isTrue);
    expect(back.booksDownColumns, isTrue);

    back.clearHistory();
    expect(AppSettings(store).history, isEmpty);
  });

  test('broken saved history and Bibles are skipped', () {
    final s = AppSettings(
      MemorySettingsStore({
        SettingKeys.recentBibles: 'NOPE,ASV,,ASV',
        SettingKeys.history: 'GEN.99,XYZ.1,PSA.23,junk',
      }),
    );
    expect(s.recentBibles, [BundledBible.asv]);
    expect(s.history, [ChapterPlace(bookByCode('PSA')!, 23)]);
    expect(s.pickVerse, isFalse);
    expect(s.booksDownColumns, isFalse);
  });
}
