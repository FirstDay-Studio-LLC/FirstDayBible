// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/annotations/label.dart';
import 'package:firstday_bible/src/annotations/study_pad.dart';
import 'package:firstday_bible/src/annotations/verse_mark.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/backup/backup.dart';
import 'package:firstday_bible/src/backup/backup_files.dart';
import 'package:firstday_bible/src/backup/google_drive_client.dart';
import 'package:firstday_bible/src/backup/google_drive_config.dart';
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
    final bytes = nextOpenBytes;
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

class _StubDriveAuth implements GoogleDriveAuthBridge {
  String? token;

  @override
  Future<String?> authorize({
    required String authUrl,
    required String callbackScheme,
  }) async {
    final state = Uri.parse(authUrl).queryParameters['state'];
    return '$callbackScheme:/oauth2redirect?code=stub&state=$state';
  }

  @override
  Future<String?> readRefreshToken() async => token;

  @override
  Future<void> writeRefreshToken(String value) async => token = value;

  @override
  Future<void> deleteRefreshToken() async => token = null;
}

class _StubDriveHttp implements DriveHttpClient {
  _StubDriveHttp({this.remoteBackupJson});

  String? remoteBackupJson;
  String? remoteFileId;

  @override
  Future<DriveHttpResponse> send({
    required String method,
    required Uri uri,
    Map<String, String> headers = const {},
    String? body,
  }) async {
    if (uri.host == 'oauth2.googleapis.com' && uri.path == '/token') {
      return DriveHttpResponse(
        200,
        jsonEncode({
          'access_token': 'tok',
          'refresh_token': 'ref',
          'expires_in': 3600,
        }),
      );
    }
    if (uri.host == 'oauth2.googleapis.com' && uri.path == '/revoke') {
      return const DriveHttpResponse(200, '');
    }
    if (uri.path == '/drive/v3/files') {
      final files = remoteFileId == null
          ? const <Object>[]
          : [
              {'id': remoteFileId, 'modifiedTime': '2026-12-10T18:00:00Z'},
            ];
      return DriveHttpResponse(200, jsonEncode({'files': files}));
    }
    if (uri.path.startsWith('/upload/drive/v3/files')) {
      remoteFileId ??= 'file-1';
      return DriveHttpResponse(
        200,
        jsonEncode({
          'id': remoteFileId,
          'modifiedTime': '2026-12-10T18:00:00Z',
        }),
      );
    }
    if (uri.queryParameters['alt'] == 'media' && remoteBackupJson != null) {
      return DriveHttpResponse(200, remoteBackupJson!);
    }
    return const DriveHttpResponse(404, '');
  }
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

Future<void> _tapImport(WidgetTester tester) =>
    _tapVisible(tester, find.byKey(const ValueKey('import-backup-button')));

Future<void> _tapImportAndBible(WidgetTester tester) => tapAndWaitForRealWork(
  tester,
  find.byKey(const ValueKey('import-andbible-button')),
  done: () =>
      find.byType(Dialog).evaluate().isNotEmpty ||
      find.byType(SnackBar).evaluate().isNotEmpty,
);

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

    await tester.tap(find.byKey(const ValueKey('backup-merge-button')));
    await tester.pumpAndSettle();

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

    await tester.tap(find.byKey(const ValueKey('backup-replace-button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('backup-replace-confirm-dialog')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('backup-confirm-replace-button')),
    );
    await tester.pumpAndSettle();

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

    // Invalid file shows format error.
    fileIO.nextOpenText = 'not json';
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
    await tester.tap(find.byKey(const ValueKey('backup-replace-button')));
    await tester.pumpAndSettle();

    expect(find.text('Backup restored.'), findsOneWidget);
    expect(
      find.textContaining('Saved bookmarks and notes could not be read.'),
      findsNothing,
    );
    expect(readAnnotationsFile(brokenStore.written!).marks.keys, {_john316});
  });

  testWidgets('imports synthetic AndBible .abdb with preview and notices', (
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
    await _tapImportAndBible(tester);

    expect(find.byKey(const ValueKey('backup-preview-dialog')), findsOneWidget);
    expect(find.text('AndBible backup preview'), findsOneWidget);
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

  testWidgets('refuses AndBible .abmd modules backup with clear message', (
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
    await _tapImportAndBible(tester);

    expect(find.byKey(const ValueKey('backup-preview-dialog')), findsNothing);
    expect(find.textContaining('.abmd'), findsOneWidget);
  });

  testWidgets('connects Google Drive, restores backup and disconnects', (
    tester,
  ) async {
    final driveHttp = _StubDriveHttp(
      remoteBackupJson: encodeBackup(_incomingBackup()),
    )..remoteFileId = 'file-1';
    final driveClient = GoogleDriveClient(
      config: const GoogleDriveConfig(
        clientId: '123-test.apps.googleusercontent.com',
        redirectUri: 'com.googleusercontent.apps.123-test:/oauth2redirect',
      ),
      auth: _StubDriveAuth(),
      http: driveHttp,
    );
    final annotations = MemoryAnnotationStore();
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        annotationStore: annotations,
        googleDriveClient: driveClient,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
      ),
    );
    await tester.pumpAndSettle();

    await _openBackupPage(tester);
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('drive-connect-button')),
    );
    expect(find.byKey(const ValueKey('drive-auto-switch')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('drive-restore-button')),
    );
    expect(find.text('Google Drive backup preview'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('backup-merge-button')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    final saved = readAnnotationsFile(annotations.text!);
    expect(saved.marks.keys, contains(_john316));

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('drive-disconnect-button')),
    );
    expect(find.byKey(const ValueKey('drive-connect-button')), findsOneWidget);
  });
}
