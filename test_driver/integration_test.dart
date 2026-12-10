// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

// `flutter drive` host side for integration_test/store_shots_test.dart: saves
// each screenshot as $SHOTS_DIR/<name>.png.

import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() => integrationDriver(
  onScreenshot: (name, bytes, [args]) async {
    final dir = Platform.environment['SHOTS_DIR'] ?? 'build/store-shots';
    final file = File('$dir/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(bytes);
    return true;
  },
);
