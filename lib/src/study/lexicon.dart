// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Loading the bundled Greek and Hebrew lexicons. The file format and search
// are in lexicon_format.dart, which has no Flutter imports so the build tool
// can use it.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';

import 'package:flutter/services.dart';

import 'lexicon_format.dart';

export 'lexicon_format.dart';

/// Decodes a gzip-compressed `#FDLEX1` file.
Lexicon decodeBundledLexicon(List<int> gzipBytes) =>
    Lexicon.parse(utf8.decode(gzip.decode(gzipBytes)));

/// Loads a bundled lexicon from the app's assets off the main isolate:
/// STEPBible's brief lexicon unless another [dictionary] is asked for.
Future<Lexicon> loadBundledLexicon(
  LexiconLanguage language, {
  StrongsDictionary dictionary = StrongsDictionary.brief,
  AssetBundle? bundle,
}) async {
  final data = await (bundle ?? rootBundle).load(
    dictionary.assetPath(language),
  );
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return Isolate.run(() => decodeBundledLexicon(bytes));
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
) {
  final key = (dictionary, language);
  return _dictionaries.putIfAbsent(key, () => _loadOnce(dictionary, language));
}

Future<Lexicon> _loadOnce(
  StrongsDictionary dictionary,
  LexiconLanguage language,
) async {
  try {
    return await loadBundledLexicon(language, dictionary: dictionary);
  } catch (_) {
    unawaited(_dictionaries.remove((dictionary, language)));
    rethrow;
  }
}

final Map<(StrongsDictionary, LexiconLanguage), Future<Lexicon>> _dictionaries =
    {};
