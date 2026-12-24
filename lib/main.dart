// FirstDay Bible: a free, offline Bible study and daily reading app.
// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'src/ai/ai_account.dart';
import 'src/annotations/annotations.dart';
import 'src/app.dart';
import 'src/reminder/device_reminder_scheduler.dart';
import 'src/settings/settings_store.dart';
import 'src/sword/sword_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await DeviceSettingsStore.open();
  runApp(
    FirstDayBibleApp(
      store: store,
      annotationStore: await _annotationStore(),
      reminderScheduler: DeviceReminderScheduler(),
      aiKeys: const DeviceAiKeyStore(),
      swordStore: await DeviceSwordModuleStore.openDefault(),
      swordRepository: SwordRepositoryClient.standard(),
    ),
  );
}

/// Bookmarks, highlights and notes live in the app's private support
/// folder. If it can't be found they are kept in memory for this session.
Future<AnnotationStore> _annotationStore() async {
  try {
    final dir = await getApplicationSupportDirectory();
    return FileAnnotationStore(File('${dir.path}/annotations.json'));
  } on Object {
    return MemoryAnnotationStore();
  }
}
