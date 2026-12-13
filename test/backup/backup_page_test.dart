// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/annotations/label.dart';
import 'package:firstday_bible/src/annotations/study_pad.dart';
import 'package:firstday_bible/src/annotations/verse_mark.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/backup/andbible_import.dart'
    show unknownBackupArchiveMessage;
import 'package:firstday_bible/src/backup/backup.dart';
import 'package:firstday_bible/src/backup/backup_files.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/memorize/memory_verses.dart';
import 'package:firstday_bible/src/plans/plan_progress.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../plans/fake_plans.dart';
import '../reader/fake_bible.dart';
import '../support/real_async.dart';

class _FakeBackupFileIO implements BackupFileIO {
  String? savedFileName;
  String? savedContent;
  bool saveResult = true;

  String? sharedFileName;
  String? sharedContent;

  String? nextOpenText;
  Uint8List? nextOpenBytes;
  Exception? openError;

  @override
  Future<bool> saveTextFile(
    String content, {
    required String fileName,
    Rect? origin,
  }) async {
    savedFileName = fileName;
    savedContent = content;
    return saveResult;
  }

  @override
  Future<void> shareTextFile(
    String content, {
    required String fileName,
    Rect? origin,
  }) async {
    sharedFileName = fileName;
    sharedContent = content;
  }

  @override
  Future<String?> openTextFile({int maxBytes = maxBackupFileLength}) async {
    if (openError != null) throw openError!;
    return nextOpenText;
  }

  @override
  Future<Uint8List?> openBinaryFile({
    int maxBytes = maxBackupFileLength,
  }) async {
    if (openError != null) throw openError!;
    return nextOpenBytes;
  }

  @override
  Future<PickedFile?> openBinaryFileToDisk({
    int maxBytes = maxModuleArchiveBytes,
  }) async {
    if (openError != null) throw openError!;
    final text = nextOpenText;
    final bytes = text == null
        ? nextOpenBytes
        : Uint8List.fromList(utf8.encode(text));
    return bytes == null ? null : pickedFileFor(bytes);
  }

  @override
  Future<int?> freeSpaceBytes() async => null;
}

class _FailingAnnotationStore implements AnnotationStore {
  String? written;

  @override
  Future<String?> read() async => throw const FormatException('corrupt');

  @override
  Future<void> write(String text) async => written = text;
}

final VerseRef _john316 = VerseRef(bookByCode('JHN')!, 3, 16);
final VerseRef _gen11 = VerseRef(bookByCode('GEN')!, 1, 1);
final DateTime _day1 = DateTime.utc(2026, 12, 1, 9);
final DateTime _day2 = DateTime.utc(2026, 12, 2, 9);

Backup _incomingBackup() => Backup(
  created: _day2,
  marks: {
    _john316: VerseMark(
      ref: _john316,
      bookmarked: true,
      highlight: HighlightColor.yellow,
      note: 'Restored note',
      labels: const ['love'],
      created: _day2,
    ),
  },
  labels: [Label(id: 'love', name: 'Love')],
  pads: [StudyPad(id: 'pad1', title: 'Sermon', created: _day2)],
  memory: [MemoryVerse(_john316, practiceCount: 4)],
  plans: [PlanProgress(planId: 'nt-90', startDate: _day2)],
  readingDates: [_day2],
  settings: {
    SettingKeys.themeMode: 'dark',
    SettingKeys.book: 'JHN',
    SettingKeys.chapter: 3,
  },
);

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Taps the one import button. Telling the file's kind runs on a background
/// isolate, so the test waits in real time for a dialog or a message.
Future<void> _tapImport(WidgetTester tester) async {
  final button = find.byKey(const ValueKey('import-backup-button'));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tapAndWaitForRealWork(
    tester,
    button,
    done: () =>
        find.byType(Dialog).evaluate().isNotEmpty ||
        find.byType(SnackBar).evaluate().isNotEmpty,
  );
}

/// Taps [finder] after an import started real file work, so what it starts
/// finishes in real time.
Future<void> _tapAfterImport(
  WidgetTester tester,
  Finder finder,
  bool Function() done,
) => tapAndWaitForRealWork(tester, finder, done: done);

Uint8List _fixture(String name) =>
    File('test/backup/fixtures/$name').readAsBytesSync();

Future<void> _openBackupPage(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('menu-button')));
  await tester.pumpAndSettle();
  await _tapVisible(tester, find.byKey(const ValueKey('backup-tile')));
}

void main() {
  testWidgets('saves and shares a valid backup file from the menu', (
    tester,
  ) async {
    final fileIO = _FakeBackupFileIO();
    final annotations = MemoryAnnotationStore(
      encodeAnnotations([
        VerseMark(ref: _gen11, bookmarked: true, created: _day1),
      ]),
    );
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore({SettingKeys.textSize: 22}),
        annotationStore: annotations,
        backupFileIO: fileIO,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();

    await _openBackupPage(tester);
    expect(find.text('Backup and restore'), findsOneWidget);
    expect(find.text('Bookmarks'), findsOneWidget);

    await _tapVisible(tester, find.text('Save backup file'));
    expect(fileIO.savedFileName, endsWith('.fdbak.json'));
    final parsed = readBackup(fileIO.savedContent!);
    expect(parsed.marks[_gen11]?.bookmarked, isTrue);
    expect(parsed.settings[SettingKeys.textSize], 22);
    expect(find.text('Backup saved.'), findsOneWidget);

    await _tapVisible(tester, find.text('Share backup'));
    expect(fileIO.sharedFileName, endsWith('.fdbak.json'));
    expect(readBackup(fileIO.sharedContent!).marks.keys, {_gen11});
  });

  testWidgets('import previews a backup and merges with current data', (
    tester,
  ) async {
    final fileIO = _FakeBackupFileIO()
      ..nextOpenText = encodeBackup(_incomingBackup());
    final annotations = MemoryAnnotationStore(
      encodeAnnotations([
        VerseMark(ref: _gen11, bookmarked: true, created: _day1),
      ]),
    );
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore({SettingKeys.themeMode: 'light'}),
        annotationStore: annotations,
        backupFileIO: fileIO,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();

    await _openBackupPage(tester);
    await _tapImport(tester);

    expect(find.byKey(const ValueKey('backup-preview-dialog')), findsOneWidget);
    expect(find.text('Backup preview'), findsOneWidget);

    await _tapAfterImport(
      tester,
      find.byKey(const ValueKey('backup-merge-button')),
      () => find.text('Backup merged.').evaluate().isNotEmpty,
    );

    expect(find.text('Backup merged.'), findsOneWidget);
    final saved = readAnnotationsFile(annotations.text!);
    expect(saved.marks.keys, {_gen11, _john316});
    expect(saved.pads.single.title, 'Sermon');
  });

  testWidgets('import replace confirms, overwrites data and reloads theme', (
    tester,
  ) async {
    final fileIO = _FakeBackupFileIO()
      ..nextOpenText = encodeBackup(_incomingBackup());
    final store = MemorySettingsStore({SettingKeys.themeMode: 'light'});
    final annotations = MemoryAnnotationStore(
      encodeAnnotations([
        VerseMark(ref: _gen11, bookmarked: true, created: _day1),
      ]),
    );
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: store,
        annotationStore: annotations,
        backupFileIO: fileIO,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();

    await _openBackupPage(tester);
    await _tapImport(tester);

    await _tapAfterImport(
      tester,
      find.byKey(const ValueKey('backup-replace-button')),
      () => find
          .byKey(const ValueKey('backup-replace-confirm-dialog'))
          .evaluate()
          .isNotEmpty,
    );

    expect(
      find.byKey(const ValueKey('backup-replace-confirm-dialog')),
      findsOneWidget,
    );
    await _tapAfterImport(
      tester,
      find.byKey(const ValueKey('backup-confirm-replace-button')),
      () => find.text('Backup restored.').evaluate().isNotEmpty,
    );

    expect(find.text('Backup restored.'), findsOneWidget);
    final saved = readAnnotationsFile(annotations.text!);
    expect(saved.marks.keys, {_john316});
    final context = tester.element(find.byType(Scaffold).last);
    expect(Theme.of(context).brightness, Brightness.dark);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('John 3'), findsOneWidget);
  });

  testWidgets('invalid, oversize and cancelled imports show clear feedback', (
    tester,
  ) async {
    final fileIO = _FakeBackupFileIO();
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        backupFileIO: fileIO,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();
    await _openBackupPage(tester);

    // Cancelled picker does nothing.
    fileIO.nextOpenText = null;
    await _tapImport(tester);
    expect(find.byKey(const ValueKey('backup-preview-dialog')), findsNothing);

    // A file that is no kind of backup says so.
    fileIO.nextOpenText = 'not json';
    await _tapImport(tester);
    expect(find.text(unknownBackupArchiveMessage), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // A broken FirstDay backup shows its format error.
    fileIO.nextOpenText = '{not json';
    await _tapImport(tester);
    expect(find.text('Not a FirstDay Bible backup file'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Oversize file shows size error.
    fileIO
      ..nextOpenText = null
      ..openError = const FormatException('Backup file is too large');
    await _tapImport(tester);
    expect(find.text('Backup file is too large'), findsOneWidget);
  });

  testWidgets('importing a backup recovers from a corrupt annotations file', (
    tester,
  ) async {
    final fileIO = _FakeBackupFileIO()
      ..nextOpenText = encodeBackup(_incomingBackup());
    final brokenStore = _FailingAnnotationStore();
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        annotationStore: brokenStore,
        backupFileIO: fileIO,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();

    await _openBackupPage(tester);
    expect(
      find.textContaining('Saved bookmarks and notes could not be read.'),
      findsOneWidget,
    );

    await _tapImport(tester);
    await _tapAfterImport(
      tester,
      find.byKey(const ValueKey('backup-replace-button')),
      () => find.text('Backup restored.').evaluate().isNotEmpty,
    );

    expect(find.text('Backup restored.'), findsOneWidget);
    expect(
      find.textContaining('Saved bookmarks and notes could not be read.'),
      findsNothing,
    );
    expect(readAnnotationsFile(brokenStore.written!).marks.keys, {_john316});
  });

  testWidgets('one import button and no other app named on the page', (
    tester,
  ) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        backupFileIO: _FakeBackupFileIO(),
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();
    await _openBackupPage(tester);

    expect(find.byKey(const ValueKey('import-backup-button')), findsOneWidget);
    expect(find.text('Import backup or modules'), findsOneWidget);
    expect(find.byKey(const ValueKey('import-andbible-button')), findsNothing);
    expect(find.textContaining('AndBible'), findsNothing);
    expect(find.textContaining('.abdb'), findsNothing);
    expect(find.textContaining('.abmd'), findsNothing);
  });

  testWidgets('imports a notes backup archive with preview and notices', (
    tester,
  ) async {
    final fileIO = _FakeBackupFileIO()
      ..nextOpenBytes = _fixture('synthetic_andbible.abdb.zip');
    final annotations = MemoryAnnotationStore();
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        annotationStore: annotations,
        backupFileIO: fileIO,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();

    await _openBackupPage(tester);
    await _tapImport(tester);

    expect(find.byKey(const ValueKey('backup-preview-dialog')), findsOneWidget);
    expect(find.text('Backup preview'), findsOneWidget);
    expect(find.textContaining('AndBible'), findsNothing);
    expect(find.byKey(const ValueKey('backup-import-notices')), findsOneWidget);
    expect(find.textContaining('y1_mcheyne'), findsOneWidget);

    // The import started real file work, so the merge finishes in real time.
    await tapAndWaitForRealWork(
      tester,
      find.byKey(const ValueKey('backup-merge-button')),
      done: () => find.text('Backup merged.').evaluate().isNotEmpty,
    );

    expect(find.text('Backup merged.'), findsOneWidget);
    final saved = readAnnotationsFile(annotations.text!);
    expect(saved.marks.keys, containsAll([_gen11, _john316]));
    expect(saved.pads.single.title, 'Promises');
  });

  testWidgets('the same button previews a modules backup archive', (
    tester,
  ) async {
    final fileIO = _FakeBackupFileIO()
      ..nextOpenBytes = _fixture('synthetic_andbible.abmd.zip');
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        backupFileIO: fileIO,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();

    await _openBackupPage(tester);
    await _tapImport(tester);

    expect(find.byKey(const ValueKey('backup-preview-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('abmd-preview-dialog')), findsOneWidget);
    expect(find.text('Modules in this backup'), findsOneWidget);
    expect(find.textContaining('AndBible'), findsNothing);
  });

  testWidgets('has no Google Drive backup and clears what it saved', (
    tester,
  ) async {
    final store = MemorySettingsStore({
      'drive_backup_enabled': 1,
      'drive_backup_file_id': 'file-1',
      'drive_backup_last_time': '2026-12-01T09:00:00Z',
      SettingKeys.themeMode: 'dark',
    });
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: store,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();

    expect(store.values.keys, isNot(contains('drive_backup_enabled')));
    expect(store.values.keys, isNot(contains('drive_backup_file_id')));
    expect(store.values.keys, isNot(contains('drive_backup_last_time')));
    expect(store.values[SettingKeys.themeMode], 'dark');

    await _openBackupPage(tester);
    expect(find.byKey(const ValueKey('google-drive-section')), findsNothing);
    expect(find.textContaining('Google Drive'), findsNothing);
  });
}
