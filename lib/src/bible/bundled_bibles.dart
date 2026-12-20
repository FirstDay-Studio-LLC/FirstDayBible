// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/services.dart';

import 'bible_text.dart';

/// A translation bundled with the app. Only the KJV, ASV and BSB ship in the
/// app; every other translation (such as the WEB) is a download from
/// Download Documents.
enum BundledBible {
  bsb('BSB', 'Berean Standard Bible'),
  kjv('KJV', 'King James Version'),
  asv('ASV', 'American Standard Version (1901)');

  const BundledBible(this.abbreviation, this.name);

  final String abbreviation;
  final String name;

  /// Asset path of the compressed text, built by tool/build_bibles.dart.
  String get assetPath => 'assets/bibles/$abbreviation.fdb.gz';
}

/// The translation used until the reader picks another.
const BundledBible defaultBible = BundledBible.kjv;

/// Decodes a gzip-compressed `#FDB1` file.
BibleText decodeBundledBible(List<int> gzipBytes) =>
    BibleText.parse(utf8.decode(gzip.decode(gzipBytes)));

/// Loads a bundled translation from the app's assets.
Future<BibleText> loadBundledBible(
  BundledBible bible, {
  AssetBundle? bundle,
}) async {
  final data = await (bundle ?? rootBundle).load(bible.assetPath);
  return decodeBundledBible(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}
