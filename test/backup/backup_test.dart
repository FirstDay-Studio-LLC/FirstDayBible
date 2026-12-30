// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/annotations/label.dart';
import 'package:firstday_bible/src/annotations/study_pad.dart';
import 'package:firstday_bible/src/annotations/verse_mark.dart';
import 'package:firstday_bible/src/backup/backup.dart';
import 'package:firstday_bible/src/backup/backup_service.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/memorize/memory_text.dart';
import 'package:firstday_bible/src/memorize/memory_verses.dart';
import 'package:firstday_bible/src/plans/plan_progress.dart';
import 'package:firstday_bible/src/reminder/daily_reminder.dart';
import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

final VerseRef john316 = VerseRef(bookByCode('JHN')!, 3, 16);
final VerseRef gen11 = VerseRef(bookByCode('GEN')!, 1, 1);
final DateTime day1 = DateTime(2026, 12, 1, 9);
final DateTime day2 = DateTime(2026, 12, 2, 9);

Backup sample() => Backup(
  created: DateTime.utc(2026, 12, 9, 15),
  marks: {
    john316: VerseMark(
      ref: john316,
      bookmarked: true,
      highlight: HighlightColor.yellow,
      note: 'For God so loved',
      labels: const ['love'],
      created: day1,
    ),
  },
  labels: [Label(id: 'love', name: 'Love')],
  pads: [
    StudyPad(
      id: 'pad1',
      title: 'Gospel',
      entries: [PadVerses('e1', john316), PadText('e2', 'A note')],
      created: day1,
    ),
  ],
  memory: [MemoryVerse(john316, level: MemoryLevel.some, practiceCount: 3)],
  plans: [
    PlanProgress(
      planId: 'nt-90',
      startDate: day1,
      done: {
        0: {0, 1},
      },
    ),
  ],
  readingDates: [day1, day2, day1],
  settings: {
    SettingKeys.themeMode: 'dark',
    SettingKeys.textSize: 20,
    SettingKeys.planProgress: 'must not be carried',
  },
);

void main() {
  test('a backup survives writing and reading back', () {
    final text = encodeBackup(sample());
    final back = readBackup(text);
    expect(back.created, DateTime.utc(2026, 12, 9, 15));
    expect(back.marks[john316]!.note, 'For God so loved');
    expect(back.marks[john316]!.labels, {'love'});
    expect(back.labels.single.name, 'Love');
    expect(back.pads.single.entries, hasLength(2));
    expect(back.memory.single.practiceCount, 3);
    expect(back.plans.single.done[0], {0, 1});
    expect(back.readingDates, [
      DateTime.utc(2026, 12, 1),
      DateTime.utc(2026, 12, 2),
    ]);
    expect(back.settings, {
      SettingKeys.themeMode: 'dark',
      SettingKeys.textSize: 20,
    });
    expect(encodeBackup(back), text);
  });

  test('the summary counts what the backup holds', () {
    final s = sample().summary;
    expect(
      [s.bookmarks, s.highlights, s.notes, s.labels, s.studyPads],
      [1, 1, 1, 1, 1],
    );
    expect([s.memoryVerses, s.readingPlans, s.settings], [1, 1, 2]);
    expect(s.isEmpty, isFalse);
    expect(Backup(created: day1).summary.isEmpty, isTrue);
  });

  test('files that are not backups are refused', () {
    for (final text in [
      'not json',
      '[]',
      '{"format":"something-else","version":1}',
      '{"format":"firstday-bible-backup","version":99,"created":"2026-12-09"}',
      '{"format":"firstday-bible-backup","version":1}',
    ]) {
      expect(() => readBackup(text), throwsFormatException, reason: text);
    }
    expect(
      () => readBackup(' ' * (maxBackupFileLength + 1)),
      throwsFormatException,
    );
  });

  test('damaged and unknown entries are skipped', () {
    final json = jsonDecode(encodeBackup(sample())) as Map<String, Object?>;
    json['memory'] = [
      'junk',
      {'ref': 'NOPE.1.1'},
      ...(json['memory']! as List<Object?>),
    ];
    json['plans'] = [
      {'id': '../etc', 'start': '2026-12-01'},
      ...(json['plans']! as List<Object?>),
    ];
    json['readingDates'] = ['2026-13-45', 7, '2026-12-03'];
    json['settings'] = {
      'theme_mode': 'light',
      'unknown_key': 'x',
      'accent': ['not', 'a', 'value'],
      'history': 'x' * (maxBackupSettingLength + 1),
    };
    final back = readBackup(jsonEncode(json));
    expect(back.memory, hasLength(1));
    expect(back.plans.single.planId, 'nt-90');
    expect(back.readingDates, [DateTime.utc(2026, 12, 3)]);
    expect(back.settings, {'theme_mode': 'light'});
  });

  test('a backup without annotations reads as empty notes', () {
    final back = readBackup(
      '{"format":"firstday-bible-backup","version":1,'
      '"created":"2026-12-09T00:00:00Z"}',
    );
    expect(back.marks, isEmpty);
    expect(back.summary.isEmpty, isTrue);
  });

  group('merge', () {
    test('keeps newer marks and pads, more practised verses', () {
      final current = sample();
      final incoming = Backup(
        created: day2,
        marks: {
          john316: VerseMark(
            ref: john316,
            note: 'older',
            created: day1,
            updated: DateTime(2026, 11, 1),
          ),
          gen11: VerseMark(ref: gen11, bookmarked: true, created: day2),
        },
        pads: [
          StudyPad(id: 'pad1', title: 'Newer', created: day1, updated: day2),
          StudyPad(id: 'pad2', title: 'Other', created: day1),
        ],
        memory: [
          MemoryVerse(john316, practiceCount: 1),
          MemoryVerse(gen11, practiceCount: 9),
        ],
      );
      final merged = mergeBackup(current, incoming);
      expect(merged.marks[john316]!.note, 'For God so loved');
      expect(merged.marks[gen11]!.bookmarked, isTrue);
      expect(
        {for (final p in merged.pads) p.id: p.title},
        {'pad1': 'Newer', 'pad2': 'Other'},
      );
      expect(
        {for (final v in merged.memory) v.ref: v.practiceCount},
        {john316: 3, gen11: 9},
      );
    });

    test('a label with the same name is joined onto the current one', () {
      final incoming = Backup(
        created: day2,
        labels: [
          Label(id: 'abc', name: 'LOVE'),
          Label(id: 'hope', name: 'Hope'),
        ],
        marks: {
          gen11: VerseMark(
            ref: gen11,
            labels: const ['abc', 'hope'],
            created: day2,
          ),
        },
      );
      final merged = mergeBackup(sample(), incoming);
      expect({for (final l in merged.labels) l.id}, {'love', 'hope'});
      expect(merged.marks[gen11]!.labels, {'love', 'hope'});
      final back = readBackup(encodeBackup(merged));
      expect(back.marks[gen11]!.labels, {'love', 'hope'});
    });

    test('plans join their ticked readings; current settings win', () {
      final incoming = Backup(
        created: day2,
        plans: [
          PlanProgress(
            planId: 'nt-90',
            startDate: day2,
            done: {
              0: {2},
              5: {0},
            },
          ),
        ],
        readingDates: [DateTime(2026, 11, 30)],
        settings: {SettingKeys.themeMode: 'light', SettingKeys.accent: 'teal'},
      );
      final merged = mergeBackup(sample(), incoming);
      final plan = merged.plans.single;
      expect(plan.startDate, DateTime.utc(2026, 12, 1));
      expect(plan.done, {
        0: {0, 1, 2},
        5: {0},
      });
      expect(merged.readingDates, hasLength(3));
      expect(merged.settings[SettingKeys.themeMode], 'dark');
      expect(merged.settings[SettingKeys.accent], 'teal');
    });

    test('chapters marked as read are joined', () {
      Backup reading(String chapters) =>
          Backup(created: day2, settings: {SettingKeys.chaptersRead: chapters});
      final merged = mergeBackup(
        reading('GEN:1-3,JHN:3'),
        reading('GEN:3-4.7,RUT:1'),
      );
      expect(
        merged.settings[SettingKeys.chaptersRead],
        'GEN:1-4.7,JHN:3,RUT:1',
      );
    });

    test('a label with a clashing id and different name gets a fresh id', () {
      final incoming = Backup(
        created: day2,
        labels: [Label(id: 'love', name: 'Hope')],
        marks: {
          gen11: VerseMark(ref: gen11, labels: const ['love'], created: day2),
        },
      );
      final merged = mergeBackup(sample(), incoming);
      final byName = {for (final l in merged.labels) l.name: l.id};
      expect(byName.keys, containsAll(['Love', 'Hope']));
      expect(byName['Love'], 'love');
      expect(byName['Hope'], isNot('love'));
      expect(isLabelId(byName['Hope']), isTrue);
      expect(merged.marks[john316]!.labels, {'love'});
      expect(merged.marks[gen11]!.labels, {byName['Hope']});
      final back = readBackup(encodeBackup(merged));
      expect(back.marks[gen11]!.labels, {byName['Hope']});
    });

    test('verse marks merge fields without wiping earlier highlights', () {
      final incoming = Backup(
        created: day2,
        labels: [Label(id: 'grace', name: 'Grace')],
        marks: {
          john316: VerseMark(
            ref: john316,
            note: 'Updated note',
            labels: const ['grace'],
            created: day2,
            updated: day2,
          ),
        },
      );
      final merged = mergeBackup(sample(), incoming);
      final mark = merged.marks[john316]!;
      expect(mark.note, 'Updated note');
      expect(mark.bookmarked, isTrue);
      expect(mark.highlight, HighlightColor.yellow);
      expect(mark.labels, {'love', 'grace'});
      expect(mark.created, day1);
      expect(mark.updated, day2);
    });
  });

  group('BackupService', () {
    test('exports, merges and replaces stores and reloads settings', () async {
      final store = MemorySettingsStore({
        SettingKeys.themeMode: 'light',
        SettingKeys.accent: 'teal',
        SettingKeys.dailyReminder: '07:30',
      });
      final settings = AppSettings(store);
      final annotations = Annotations(
        MemoryAnnotationStore(),
        clock: () => day1,
      );
      await annotations.load();
      annotations.setBookmarked(gen11, bookmarked: true);
      final memory = MemoryVerses(store, clock: () => day1)..add(gen11);
      final plans = PlanProgressStore(store, clock: () => day1);
      final scheduler = MemoryReminderScheduler();
      final reminder = DailyReminder(store, scheduler);
      var settingsReloaded = 0;
      final service = BackupService(
        store: store,
        settings: settings,
        annotations: annotations,
        memory: memory,
        plans: plans,
        reminder: reminder,
        onSettingsRestored: () => settingsReloaded++,
        clock: () => day2,
      );

      final exported = service.exportSnapshot();
      expect(exported.marks.keys, {gen11});
      expect(exported.memory.single.ref, gen11);
      expect(exported.settings[SettingKeys.accent], 'teal');

      await service.applyBackup(sample(), replace: false);
      expect(annotations[gen11]?.bookmarked, isTrue);
      expect(annotations[john316]?.note, 'For God so loved');
      expect(memory.contains(gen11), isTrue);
      expect(memory.contains(john316), isTrue);
      expect(plans.isFollowing('nt-90'), isTrue);
      expect(settings.themeMode, ThemeMode.light);
      expect(settings.textSize, 20);
      expect(settingsReloaded, 1);

      await service.applyBackup(sample(), replace: true);
      expect(annotations[gen11], isNull);
      expect(annotations[john316]?.note, 'For God so loved');
      expect(memory.contains(gen11), isFalse);
      expect(memory.contains(john316), isTrue);
      expect(settings.themeMode, ThemeMode.dark);
      expect(settings.accent, AccentChoice.blue);
      expect(store.values.containsKey(SettingKeys.accent), isFalse);
      expect(reminder.enabled, isFalse);
      expect(scheduler.scheduled, isNull);
      expect(settingsReloaded, 2);
    });
  });
}
