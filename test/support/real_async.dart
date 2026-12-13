// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';
import 'dart:typed_data';

import 'package:firstday_bible/src/backup/backup_files.dart';
import 'package:flutter_test/flutter_test.dart';

/// Taps [finder] and lets real file and isolate work run (which the widget
/// tester's fake clock would otherwise hold back) until [done] is true or
/// five seconds pass.
Future<void> tapAndWaitForRealWork(
  WidgetTester tester,
  Finder finder, {
  required bool Function() done,
}) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    await tester.tap(finder);
    for (var i = 0; i < 250 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

/// Writes [bytes] to a new file under the system temp folder, as the phone
/// does when the reader picks a file, and returns it as a [PickedFile].
PickedFile pickedFileFor(Uint8List bytes) {
  final dir = Directory.systemTemp.createTempSync('fdb-picked-');
  final file = File('${dir.path}/picked.bin')..writeAsBytesSync(bytes);
  return PickedFile(path: file.path, size: bytes.length);
}
