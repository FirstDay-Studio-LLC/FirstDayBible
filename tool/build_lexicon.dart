// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Downloads STEPBible Data's brief Greek and Hebrew lexicons (TBESG and
// TBESH, CC BY 4.0) listed in tool/lexicon_sources.json, checks each
// download's SHA-256, and writes assets/lexicon/<language>.fdl.gz in the
// app's `#FDLEX1` format (see lib/src/study/lexicon.dart).
//
//   dart run tool/build_lexicon.dart            # checksums must match
//   dart run tool/build_lexicon.dart --report   # print checksums only
//   dart run tool/build_lexicon.dart --from DIR # use downloaded files in DIR
//                                               # (named greek.txt and
//                                               # hebrew.txt); still checked
//
// The definitions are kept as published; only their HTML tags are turned
// into plain text.
//
// This tool must not import Flutter, so the format helpers it shares with
// the app live in lib/src/study/lexicon_format.dart.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:firstday_bible/src/study/lexicon_format.dart';

const int _maxDownloadBytes = 20 * 1024 * 1024;
const String _allowedPrefix =
    'https://raw.githubusercontent.com/STEPBible/STEPBible-Data/';

final RegExp _entryLine = RegExp(r'^[GH]\d{4}[A-Za-z]?\t');

Future<void> main(List<String> args) async {
  final report = args.contains('--report');
  final fromIndex = args.indexOf('--from');
  final from = fromIndex >= 0 && fromIndex + 1 < args.length
      ? args[fromIndex + 1]
      : null;
  final config = jsonDecode(
    File('tool/lexicon_sources.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final sources = (config['lexicons']! as List<Object?>)
      .cast<Map<String, Object?>>();
  Directory('assets/lexicon').createSync(recursive: true);
  var failed = false;

  for (final source in sources) {
    final language = source['language']! as String;
    final prefix = switch (language) {
      'greek' => 'G',
      'hebrew' => 'H',
      _ => throw StateError('Unknown language $language'),
    };
    final url = source['url']! as String;
    if (!url.startsWith(_allowedPrefix)) {
      throw StateError('$language: only STEPBible Data sources are allowed');
    }
    final bytes = from == null
        ? await _download(Uri.parse(url))
        : File('$from/$language.txt').readAsBytesSync();
    final sum = sha256.convert(bytes).toString();
    stdout.writeln('$language sha256 $sum (${bytes.length} bytes)');
    if (report) continue;
    if (sum != source['sha256']) {
      stderr.writeln(
        '$language: checksum mismatch, expected '
        '"${source['sha256']}"',
      );
      failed = true;
      continue;
    }

    final out = StringBuffer()
      ..writeln('#FDLEX1\t$language')
      ..writeln('#source\t$url')
      ..writeln('#sha256\t$sum')
      ..writeln('#licence\t${config['licence']}')
      ..writeln('#credit\t${config['credit']}');
    final keys = <String>{};
    var count = 0;
    final text = utf8.decode(bytes).replaceFirst('﻿', '');
    for (final line in const LineSplitter().convert(text)) {
      if (!_entryLine.hasMatch(line)) continue;
      final f = line.split('\t');
      if (f.length < 8) {
        throw FormatException('$language: short line: ${f.first}');
      }
      final key = f[1].split(' ').first.trim();
      final strong = f[0].trim();
      if (normalizeStrong(key) != key ||
          normalizeStrong(strong) != strong ||
          !key.startsWith(prefix)) {
        throw FormatException('$language: bad number "$key" / "$strong"');
      }
      if (!keys.add(key)) throw FormatException('$language: $key twice');
      final fields = [
        key,
        strong,
        _clean(f[3]),
        _clean(f[4]),
        _clean(f[5]),
        _clean(lexiconHtmlToText(f[6])),
        escapeField(lexiconHtmlToText(f[7])),
      ];
      out.writeln(fields.join('\t'));
      count++;
    }
    final file = out.toString();
    // Round-trip check: the app must be able to read what we wrote.
    final parsed = Lexicon.parse(file);
    if (parsed.entries.length != count) {
      throw StateError('$language: round trip lost entries');
    }
    final gz = const GZipEncoder().encode(utf8.encode(file), level: 9);
    File('assets/lexicon/$language.fdl.gz').writeAsBytesSync(gz);
    stdout.writeln('$language: $count entries, ${gz.length} bytes compressed');
  }
  if (failed) exit(1);
}

String _clean(String field) =>
    field.replaceAll(RegExp(r'[\t\r\n]+'), ' ').trim();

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
