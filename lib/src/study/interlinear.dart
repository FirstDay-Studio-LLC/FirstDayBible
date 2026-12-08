// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Loading the bundled interlinears: the Greek New Testament and the Hebrew
// Old Testament. The file format is in interlinear_format.dart, which has no
// Flutter imports so the build tool can use it.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';

import 'package:flutter/services.dart';

import '../bible/books.dart';
import 'interlinear_format.dart';

export 'interlinear_format.dart';

/// Where the bundled interlinear for a testament is.
String interlinearAssetPath(Testament testament) => switch (testament) {
  Testament.old => 'assets/interlinear/hebrew-ot.fdi.gz',
  Testament.newTestament => 'assets/interlinear/greek-nt.fdi.gz',
};

/// Decodes a gzip-compressed `#FDINT1` file.
Interlinear decodeBundledInterlinear(List<int> gzipBytes) =>
    Interlinear.parse(utf8.decode(gzip.decode(gzipBytes)));

final Map<Testament, Future<Interlinear>> _bundled = {};

/// Loads a testament's bundled interlinear once, reading it off the main
/// isolate so the screen does not stutter.
Future<Interlinear> loadBundledInterlinear(
  Testament testament, {
  AssetBundle? bundle,
}) {
  if (bundle != null) return _load(bundle, testament);
  return _bundled.putIfAbsent(testament, () => _loadOnce(testament));
}

Future<Interlinear> _loadOnce(Testament testament) async {
  try {
    return await _load(rootBundle, testament);
  } catch (_) {
    unawaited(_bundled.remove(testament)); // try again next time
    rethrow;
  }
}

Future<Interlinear> _load(AssetBundle bundle, Testament testament) async {
  final data = await bundle.load(interlinearAssetPath(testament));
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return Isolate.run(() => decodeBundledInterlinear(bytes));
}

/// Loads a testament's interlinear. Tests pass a small fake; the app uses
/// the bundled files.
typedef InterlinearLoader = Future<Interlinear> Function(Testament testament);
