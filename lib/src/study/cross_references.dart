// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Loading the cross references. The file format is in
// cross_reference_format.dart, which has no Flutter imports so the build
// tool can use it.

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';

import 'cross_reference_format.dart';

export 'cross_reference_format.dart';

/// Where the build tool puts the cross references in the app's assets.
const String crossReferenceAsset = 'assets/crossrefs/openbible.fdx.gz';

/// Loads the cross references, or returns null when this build of the app
/// does not include them. Tests pass a small fake.
typedef CrossReferenceLoader = Future<CrossReferences?> Function();

/// Decodes a gzip-compressed `#FDXREF1` file.
CrossReferences decodeCrossReferences(List<int> gzipBytes) =>
    CrossReferences.parse(utf8.decode(gzip.decode(gzipBytes)));

Future<CrossReferences?>? _bundled;

/// Loads the bundled cross references once and keeps them. Returns null
/// when the file is not in the app (it is built by
/// tool/build_cross_references.dart, which release builds run first).
Future<CrossReferences?> loadBundledCrossReferences() =>
    _bundled ??= _loadOnce();

Future<CrossReferences?> _loadOnce() async {
  try {
    return await _loadBundled(rootBundle);
  } catch (_) {
    _bundled = null; // try again next time
    rethrow;
  }
}

Future<CrossReferences?> _loadBundled(AssetBundle bundle) async {
  final ByteData data;
  try {
    data = await bundle.load(crossReferenceAsset);
  } on FlutterError {
    return null;
  }
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return Isolate.run(() => decodeCrossReferences(bytes));
}
