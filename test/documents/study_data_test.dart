// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/documents/study_data.dart';
import 'package:firstday_bible/src/documents/study_data_prompt.dart';
import 'package:firstday_bible/src/study/interlinear.dart';
import 'package:firstday_bible/src/study/interlinear_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('every study data file matches its pinned checksum and size', () {
    for (final d in StudyData.values) {
      final bytes = File(d.assetPath).readAsBytesSync();
      expect(sha256.convert(bytes).toString(), d.sha256, reason: d.name);
      expect(bytes.length, d.bytes, reason: d.name);
    }
  });

  test('only one Greek and one Hebrew dictionary ship in the app', () {
    expect(bundledStudyData, {StudyData.briefGreek, StudyData.briefHebrew});
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final d in StudyData.values) {
      final listed =
          pubspec.contains('- ${d.assetPath}\n') ||
          pubspec.contains(
            '- ${d.assetPath.substring(0, d.assetPath.lastIndexOf('/') + 1)}\n',
          );
      expect(listed, d.bundled, reason: '${d.assetPath} in pubspec.yaml');
    }
  });

  test(
    'downloads come from the study-data release under checksummed names',
    () {
      expect(
        StudyData.greekNt.downloadUri.toString(),
        'https://github.com/FirstDay-Studio-LLC/FirstDayBible/releases/'
        'download/study-data/greek-nt-c70f19a57d36.fdi.gz',
      );
      expect(
        StudyData.strongsHebrew.releaseName,
        'strongs-hebrew-f28974849cb4.fdl.gz',
      );
      expect(StudyData.forDocument('easton'), StudyData.easton);
      expect(
        StudyData.forAsset('assets/dictionary/smith.fdd.gz'),
        StudyData.smith,
      );
    },
  );

  group('StudyDataStore', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('study-data'));
    tearDown(() => dir.deleteSync(recursive: true));

    StudyDataStore store(Future<Uint8List> Function(Uri) get) =>
        StudyDataStore(directory: () async => dir, httpGet: get);

    test('downloads, checks, keeps and removes a file', () async {
      final requested = <Uri>[];
      final s = store((uri) async {
        requested.add(uri);
        return File(StudyData.strongsGreek.assetPath).readAsBytesSync();
      });
      await s.load();
      expect(s.isInstalled(StudyData.strongsGreek), isFalse);
      expect(s.isInstalled(StudyData.briefGreek), isTrue);
      await expectLater(
        s.read(StudyData.strongsGreek),
        throwsA(isA<StudyDataNotInstalled>()),
      );

      await s.download(StudyData.strongsGreek);
      expect(requested, [StudyData.strongsGreek.downloadUri]);
      expect(s.isInstalled(StudyData.strongsGreek), isTrue);
      expect(
        (await s.read(StudyData.strongsGreek)).length,
        StudyData.strongsGreek.bytes,
      );

      // A new store finds the file downloaded before.
      final again = store((_) async => throw StateError('no network'));
      await again.load();
      expect(again.isInstalled(StudyData.strongsGreek), isTrue);

      await s.remove(StudyData.strongsGreek);
      expect(s.isInstalled(StudyData.strongsGreek), isFalse);
      expect(File('${dir.path}/strongs-greek.fdl.gz').existsSync(), isFalse);
    });

    test('keeps an older download that is the same, drops another', () async {
      const same = StudyData.strongsGreek;
      File(same.assetPath).copySync('${dir.path}/${same.fileName}');
      final old = File('${dir.path}/${StudyData.easton.fileName}')
        ..writeAsStringSync('an older dictionary');
      final s = store((_) async => throw StateError('no network'));
      await s.load();
      expect(s.isInstalled(same), isTrue);
      expect((await s.read(same)).length, same.bytes);
      expect(s.isInstalled(StudyData.easton), isFalse);
      expect(old.existsSync(), isFalse);
    });

    test('a download that fails its checksum is not kept', () async {
      final s = store((_) async => Uint8List.fromList([1, 2, 3]));
      await expectLater(
        s.download(StudyData.easton),
        throwsA(isA<StudyDataChecksumMismatch>()),
      );
      expect(s.isInstalled(StudyData.easton), isFalse);
      expect(dir.listSync(), isEmpty);
    });

    test('downloadAll tries every file even when one fails', () async {
      final s = store((uri) async {
        if (uri == StudyData.easton.downloadUri) throw StateError('offline');
        return File(StudyData.smith.assetPath).readAsBytesSync();
      });
      await expectLater(
        s.downloadAll([StudyData.easton, StudyData.smith]),
        throwsA(isA<StateError>()),
      );
      expect(s.isInstalled(StudyData.easton), isFalse);
      expect(s.isInstalled(StudyData.smith), isTrue);
    });
  });

  testWidgets('the error view offers the download and retries after it', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('study-data');
    addTearDown(() => dir.deleteSync(recursive: true));
    final bytes = File(StudyData.smith.assetPath).readAsBytesSync();
    final s = StudyDataStore(
      directory: () async => dir,
      httpGet: (_) async => bytes,
    );
    var retried = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudyDataErrorView(
            error: const StudyDataNotInstalled([StudyData.smith]),
            message: 'Could not be read.',
            onInstalled: () => retried++,
            store: s,
          ),
        ),
      ),
    );
    expect(
      find.textContaining("Smith's Bible Dictionary is a free download"),
      findsOneWidget,
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('download-study-data')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(s.isInstalled(StudyData.smith), isTrue);
    expect(retried, 1);

    await tester.pumpWidget(
      const MaterialApp(
        home: StudyDataErrorView(
          error: FormatException('bad'),
          message: 'Could not be read.',
          onInstalled: _noop,
        ),
      ),
    );
    expect(find.text('Could not be read.'), findsOneWidget);
  });

  testWidgets('the word-by-word page reads the text again after a download', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('study-data');
    addTearDown(() => dir.deleteSync(recursive: true));
    final bytes = File(StudyData.greekNt.assetPath).readAsBytesSync();
    final before = StudyDataStore.instance;
    addTearDown(() => StudyDataStore.instance = before);
    StudyDataStore.instance = StudyDataStore(
      directory: () async => dir,
      httpGet: (_) async => bytes,
    );
    var loads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: InterlinearPage(
          book: bibleBooks.firstWhere((b) => b.code == 'JHN'),
          chapter: 3,
          loader: (_) => ++loads == 1
              ? Future.error(const StudyDataNotInstalled([StudyData.greekNt]))
              : Completer<Interlinear>().future,
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('download-study-data')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    expect(loads, 2);
    expect(find.textContaining('Could not download'), findsNothing);
  });
}

void _noop() {}
