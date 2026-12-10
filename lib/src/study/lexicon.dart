// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Loading the bundled Greek and Hebrew lexicons. The file format and search
// are in lexicon_format.dart, which has no Flutter imports so the build tool
// can use it.

import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/services.dart';

import 'lexicon_format.dart';

export 'lexicon_format.dart';

/// Decodes a gzip-compressed `#FDLEX1` file.
Lexicon decodeBundledLexicon(List<int> gzipBytes) =>
    Lexicon.parse(utf8.decode(gzip.decode(gzipBytes)));

/// Loads a bundled lexicon from the app's assets: STEPBible's brief
/// lexicon unless another [dictionary] is asked for.
Future<Lexicon> loadBundledLexicon(
  LexiconLanguage language, {
  StrongsDictionary dictionary = StrongsDictionary.brief,
  AssetBundle? bundle,
}) async {
  final data = await (bundle ?? rootBundle).load(
    dictionary.assetPath(language),
  );
  return decodeBundledLexicon(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

/// Loads one lexicon. Tests pass a small fake; the app uses the bundled
/// files.
typedef LexiconLoader = Future<Lexicon> Function(LexiconLanguage language);

/// Loads one language of one dictionary. Tests pass a small fake; the app
/// uses the bundled files.
typedef StrongsDictionaryLoader = Future<Lexicon> Function(
  StrongsDictionary dictionary,
  LexiconLanguage language,
);

/// Loads a bundled dictionary, keeping each one once it has been read.
Future<Lexicon> loadBundledStrongsDictionary(
  StrongsDictionary dictionary,
  LexiconLanguage language,
) => _dictionaries[(dictionary, language)] ??= loadBundledLexicon(
  language,
  dictionary: dictionary,
);

final Map<(StrongsDictionary, LexiconLanguage), Future<Lexicon>> _dictionaries =
    {};
