// FirstDay Bible: a free, offline Bible study and daily reading app.
// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import 'src/app.dart';
import 'src/settings/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await DeviceSettingsStore.open();
  runApp(FirstDayBibleApp(store: store));
}
