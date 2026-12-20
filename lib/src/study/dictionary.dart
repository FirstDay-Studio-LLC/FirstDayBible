// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Loading the bundled Bible dictionaries. The file format is in
// dictionary_format.dart, which has no Flutter imports so the build tool
// can use it.

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';

import 'package:flutter/services.dart';

import '../documents/study_data.dart';
import 'dictionary_format.dart';

export 'dictionary_format.dart';

/// The Bible dictionaries the app offers, in order. They are downloads; see
/// study_data.dart.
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
    await StudyDataStore.instance.load();
    final loaded = await _load(null);
    // Keep looking for the others while some are not downloaded yet.
    if (loaded.length < bundledDictionaryIds.length) _bundled = null;
    return loaded;
  } catch (_) {
    _bundled = null; // try again next time
    rethrow;
  }
}

/// Loads the dictionaries that are on this device. Easton's and Smith's are
/// downloads, so with neither downloaded this throws
/// [StudyDataNotInstalled] naming both.
Future<List<BibleDictionary>> _load(AssetBundle? bundle) async {
  final ids = [
    for (final id in bundledDictionaryIds)
      if (bundle != null || _isOnDevice(id)) id,
  ];
  if (ids.isEmpty) {
    throw StudyDataNotInstalled([
      for (final id in bundledDictionaryIds) ?StudyData.forDocument(id),
    ]);
  }
  return [
    for (final id in ids) await loadBundledDictionary(id, bundle: bundle),
  ];
}

bool _isOnDevice(String id) {
  final data = StudyData.forDocument(id);
  return data == null || StudyDataStore.instance.isInstalled(data);
}

/// Forgets the loaded dictionaries, so a new download is picked up.
void reloadBundledDictionaries() => _bundled = null;

/// Loads one bundled dictionary off the main isolate so the screen doesn't
/// stutter.
Future<BibleDictionary> loadBundledDictionary(
  String id, {
  AssetBundle? bundle,
}) async {
  final bytes = await loadStudyData(dictionaryAsset(id), bundle: bundle);
  return Isolate.run(() => decodeBundledDictionary(bytes));
}
