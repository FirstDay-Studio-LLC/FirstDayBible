// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Loading the bundled Bible dictionaries. The file format is in
// dictionary_format.dart, which has no Flutter imports so the build tool
// can use it.

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';

import 'package:flutter/services.dart';

import 'dictionary_format.dart';

export 'dictionary_format.dart';

/// The dictionaries bundled with the app, in the order they are offered.
const List<String> bundledDictionaryIds = ['easton', 'smith'];

/// Where the build tool puts a dictionary in the app's assets.
String dictionaryAsset(String id) => 'assets/dictionary/$id.fdd.gz';

/// Loads the bundled dictionaries. Tests pass a small fake.
typedef DictionaryLoader = Future<List<BibleDictionary>> Function();

/// Decodes a gzip-compressed `#FDDICT1` file.
BibleDictionary decodeBundledDictionary(List<int> gzipBytes) =>
    BibleDictionary.parse(utf8.decode(gzip.decode(gzipBytes)));

Future<List<BibleDictionary>>? _bundled;

/// Loads the bundled dictionaries once and keeps them.
Future<List<BibleDictionary>> loadBundledDictionaries() =>
    _bundled ??= _loadOnce();

Future<List<BibleDictionary>> _loadOnce() async {
  try {
    return await _load(rootBundle);
  } catch (_) {
    _bundled = null; // try again next time
    rethrow;
  }
}

Future<List<BibleDictionary>> _load(AssetBundle bundle) async => [
  for (final id in bundledDictionaryIds)
    await loadBundledDictionary(id, bundle: bundle),
];

/// Loads one bundled dictionary off the main isolate so the screen doesn't
/// stutter.
Future<BibleDictionary> loadBundledDictionary(
  String id, {
  AssetBundle? bundle,
}) async {
  final data = await (bundle ?? rootBundle).load(dictionaryAsset(id));
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return Isolate.run(() => decodeBundledDictionary(bytes));
}
