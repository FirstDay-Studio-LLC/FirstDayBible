// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Loading the bundled Greek New Testament interlinear. The file format is in
// interlinear_format.dart, which has no Flutter imports so the build tool
// can use it.

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';

import 'package:flutter/services.dart';

import 'interlinear_format.dart';

export 'interlinear_format.dart';

/// Where the bundled interlinear is.
const String interlinearAssetPath = 'assets/interlinear/greek-nt.fdi.gz';

/// Decodes a gzip-compressed `#FDINT1` file.
GreekInterlinear decodeBundledInterlinear(List<int> gzipBytes) =>
    GreekInterlinear.parse(utf8.decode(gzip.decode(gzipBytes)));

Future<GreekInterlinear>? _bundled;

/// Loads the bundled interlinear once, reading it off the main isolate so
/// the screen does not stutter.
Future<GreekInterlinear> loadBundledInterlinear({AssetBundle? bundle}) {
  if (bundle != null) return _load(bundle);
  return _bundled ??= _loadOnce();
}

Future<GreekInterlinear> _loadOnce() async {
  try {
    return await _load(rootBundle);
  } catch (_) {
    _bundled = null; // try again next time
    rethrow;
  }
}

Future<GreekInterlinear> _load(AssetBundle bundle) async {
  final data = await bundle.load(interlinearAssetPath);
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return Isolate.run(() => decodeBundledInterlinear(bytes));
}

/// Loads the interlinear. Tests pass a small fake; the app uses the bundled
/// file.
typedef InterlinearLoader = Future<GreekInterlinear> Function();
