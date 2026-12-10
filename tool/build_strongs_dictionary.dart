// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Downloads Strong's own Greek and Hebrew dictionaries (1890, public
// domain) listed in tool/strongs_dictionary_sources.json, checks each
// download's SHA-256, and writes assets/lexicon/strongs-<language>.fdl.gz in
// the app's `#FDLEX1` lexicon format (see lib/src/study/lexicon_format.dart),
// so the app can show either STEPBible's brief lexicon or Strong's own
// definitions.
//
//   dart run tool/build_strongs_dictionary.dart            # checksums must match
//   dart run tool/build_strongs_dictionary.dart --from DIR # use files in DIR
//                                                          # (greek.xml and
//                                                          # hebrew.xml); still
//                                                          # checked
//
// Changes: the XML markup is turned into plain text; numbers it links to
// are written as Strong's numbers (such as G5689); the Hebrew part of
// speech codes are spelled out.
//
// This tool must not import Flutter.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:firstday_bible/src/study/lexicon_format.dart';
import 'package:firstday_bible/src/study/strongs_dictionary_format.dart';

const int _maxDownloadBytes = 20 * 1024 * 1024;
const Set<String> _allowedPrefixes = {
  'https://raw.githubusercontent.com/openscriptures/strongs/',
  'https://raw.githubusercontent.com/openscriptures/HebrewLexicon/',
};

Future<void> main(List<String> args) async {
  final fromIndex = args.indexOf('--from');
  final from = fromIndex >= 0 && fromIndex + 1 < args.length
      ? args[fromIndex + 1]
      : null;
  final config = jsonDecode(
    File('tool/strongs_dictionary_sources.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final sources = (config['dictionaries']! as List<Object?>)
      .cast<Map<String, Object?>>();
  Directory('assets/lexicon').createSync(recursive: true);

  for (final source in sources) {
    final language = LexiconLanguage.values.singleWhere(
      (l) => l.id == source['language'],
    );
    final url = source['url']! as String;
    if (!_allowedPrefixes.any(url.startsWith)) {
      throw StateError('${language.id}: only Open Scriptures sources');
    }
    final bytes = from == null
        ? await _download(Uri.parse(url))
        : File('$from/${language.id}.xml').readAsBytesSync();
    final sum = sha256.convert(bytes).toString();
    stdout.writeln('${language.id} sha256 $sum (${bytes.length} bytes)');
    if (sum != source['sha256']) {
      stderr.writeln('Checksum mismatch, expected "${source['sha256']}"');
      exit(1);
    }
    final xml = utf8.decode(bytes);
    final entries = switch (language) {
      LexiconLanguage.greek => strongsGreekEntries(xml),
      LexiconLanguage.hebrew => strongsHebrewEntries(xml),
    };
    final minimum = language == LexiconLanguage.greek ? 5500 : 8600;
    if (entries.length < minimum) {
      throw StateError('${language.id}: only ${entries.length} entries');
    }

    final out = StringBuffer()
      ..writeln('#FDLEX1\t${language.id}')
      ..writeln('#source\t$url')
      ..writeln('#sha256\t$sum')
      ..writeln('#licence\t${source['licence']}')
      ..writeln('#credit\t${source['credit']}');
    for (final e in entries) {
      out.writeln(
        [
          e.key,
          e.strong,
          _clean(e.lemma),
          _clean(e.transliteration),
          '',
          _clean(e.gloss),
          escapeField(e.definition),
        ].join('\t'),
      );
    }
    final file = out.toString();
    // Round-trip check: the app must be able to read what we wrote.
    final parsed = Lexicon.parse(file);
    if (parsed.entries.length != entries.length) {
      throw StateError('${language.id}: round trip lost entries');
    }
    final gz = const GZipEncoder().encode(utf8.encode(file), level: 9);
    File(StrongsDictionary.strongs.assetPath(language)).writeAsBytesSync(gz);
    stdout.writeln(
      '${language.id}: ${entries.length} entries, '
      '${gz.length} bytes compressed',
    );
  }
}

String _clean(String field) => field
    .replaceAll(RegExp(r'[\t\r\n]+'), ' ')
    .replaceAll(RegExp(' +'), ' ')
    .trim();

Future<List<int>> _download(Uri url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  try {
    final request = await client.getUrl(url);
    final response = await request.close();
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytes.add(chunk);
      if (bytes.length > _maxDownloadBytes) {
        throw HttpException('Download too large', uri: url);
      }
    }
    return bytes.takeBytes();
  } finally {
    client.close();
  }
}
