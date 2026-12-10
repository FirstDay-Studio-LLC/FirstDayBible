// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Loading the bundled translations' Strong's-tagged words. The file format
// is in tagged_text_format.dart, which has no Flutter imports so the build
// tool can use it.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/foundation.dart' show FlutterError, compute;
import 'package:flutter/services.dart';

import '../bible/bundled_bibles.dart';
import 'tagged_text_format.dart';

export 'tagged_text_format.dart';

/// The bundled translations whose Strong's numbers are built into the app
/// (each with a `strongs` entry in tool/bible_sources.json). The WEB and
/// ASV are left out on purpose: eBible.org's Strong's numbers for them are
/// matched by machine and too often wrong.
const Set<BundledBible> biblesWithStrongs = {
  BundledBible.kjv,
  BundledBible.bsb,
};

/// Where the build tool puts [bible]'s tagged words in the app's assets,
/// such as `assets/tagged/kjv-strongs.fdt.gz`.
String strongsAsset(BundledBible bible) =>
    'assets/tagged/${bible.abbreviation.toLowerCase()}-strongs.fdt.gz';

/// Credit shown under a translation's tagged words.
String strongsCredit(BundledBible bible) => switch (bible) {
  BundledBible.bsb =>
    "Berean Standard Bible with Strong's numbers from the Berean "
        'translation tables (public domain).',
  _ => "${bible.name} with Strong's numbers from eBible.org (public domain).",
};

/// Loads a translation's tagged words, or returns null when this build of
/// the app does not include them. Tests pass a small fake.
typedef TaggedTextLoader = Future<TaggedText?> Function(BundledBible bible);

/// Decodes a gzip-compressed `#FDTAG1` file.
TaggedText decodeTaggedText(List<int> gzipBytes) =>
    TaggedText.parse(utf8.decode(gzip.decode(gzipBytes)));

final Map<BundledBible, Future<TaggedText?>> _bundled = {};

/// Loads [bible]'s bundled tagged words once and keeps them. Returns null
/// when the translation has none, or the file is not in the app (it is
/// built by tool/build_tagged_text.dart, which release builds run first).
Future<TaggedText?> loadBundledStrongs(BundledBible bible) {
  if (!biblesWithStrongs.contains(bible)) return Future.value();
  return _bundled.putIfAbsent(bible, () => _loadOnce(bible));
}

Future<TaggedText?> _loadOnce(BundledBible bible) async {
  try {
    return await _loadBundled(rootBundle, bible);
  } catch (_) {
    unawaited(_bundled.remove(bible)); // try again next time
    rethrow;
  }
}

Future<TaggedText?> _loadBundled(AssetBundle bundle, BundledBible bible) async {
  final ByteData data;
  try {
    data = await bundle.load(strongsAsset(bible));
  } on FlutterError {
    return null;
  }
  // Reading a whole Bible's tags takes a moment: do it off the UI thread.
  return compute(
    decodeTaggedText,
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}
