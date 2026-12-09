// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Loading the Strong's-tagged King James Version words. The file format is
// in tagged_text_format.dart, which has no Flutter imports so the build tool
// can use it.

import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';

import 'tagged_text_format.dart';

export 'tagged_text_format.dart';

/// Where the build tool puts the tagged KJV words in the app's assets.
const String kjvStrongsAsset = 'assets/tagged/kjv-strongs.fdt.gz';

/// Loads the tagged words, or returns null when this build of the app does
/// not include them. Tests pass a small fake.
typedef TaggedTextLoader = Future<TaggedText?> Function();

/// Decodes a gzip-compressed `#FDTAG1` file.
TaggedText decodeTaggedText(List<int> gzipBytes) =>
    TaggedText.parse(utf8.decode(gzip.decode(gzipBytes)));

Future<TaggedText?>? _bundled;

/// Loads the bundled tagged KJV once and keeps it. Returns null when the
/// file is not in the app (it is built by tool/build_tagged_text.dart,
/// which release builds run first).
Future<TaggedText?> loadBundledKjvStrongs() =>
    _bundled ??= _loadBundled(rootBundle);

Future<TaggedText?> _loadBundled(AssetBundle bundle) async {
  final ByteData data;
  try {
    data = await bundle.load(kjvStrongsAsset);
  } on FlutterError {
    return null;
  }
  return decodeTaggedText(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}
