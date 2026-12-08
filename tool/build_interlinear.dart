// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Downloads STEPBible Data's Translators Amalgamated Greek NT (TAGNT, CC BY
// 4.0) listed in tool/interlinear_sources.json, or with --hebrew its
// Translators Amalgamated Hebrew OT (TAHOT, CC BY 4.0) listed in
// tool/hebrew_interlinear_sources.json, checks each download's SHA-256, and
// writes assets/interlinear/greek-nt.fdi.gz or hebrew-ot.fdi.gz in the
// app's `#FDINT1` format (see lib/src/study/interlinear_format.dart).
//
//   dart run tool/build_interlinear.dart            # checksums must match
//   dart run tool/build_interlinear.dart --hebrew   # the Old Testament
//   dart run tool/build_interlinear.dart --report   # print checksums only
//   dart run tool/build_interlinear.dart --from DIR # use files already
//                                                   # downloaded to DIR
//                                                   # (named 1.txt, 2.txt,
//                                                   # ... in list order);
//                                                   # still checked
//
// The words, glosses and grammar are kept as published; only the columns
// the app shows are kept.
//
// This tool must not import Flutter.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:firstday_bible/src/study/interlinear_format.dart';

const int _maxDownloadBytes = 40 * 1024 * 1024;
const String _allowedPrefix =
    'https://raw.githubusercontent.com/STEPBible/STEPBible-Data/';

Future<void> main(List<String> args) async {
  final report = args.contains('--report');
  final hebrew = args.contains('--hebrew');
  final id = hebrew ? 'hebrew-ot' : 'greek-nt';
  final parseWord = hebrew ? parseTahotWord : parseTagntWord;
  final bookCodes = hebrew ? tahotBooks.values : tagntBooks.values;
  final fromIndex = args.indexOf('--from');
  final from = fromIndex >= 0 && fromIndex + 1 < args.length
      ? args[fromIndex + 1]
      : null;
  final config = jsonDecode(
    File(
      hebrew
          ? 'tool/hebrew_interlinear_sources.json'
          : 'tool/interlinear_sources.json',
    ).readAsStringSync(),
  ) as Map<String, Object?>;
  final sources = (config['files']! as List<Object?>)
      .cast<Map<String, Object?>>();

  // book -> chapter -> verse -> words, in the order first seen.
  final books = <String, Map<int, Map<int, List<InterlinearWord>>>>{};
  final header = StringBuffer()..writeln('#FDINT1\t$id');
  var failed = false;
  var words = 0;
  for (var i = 0; i < sources.length; i++) {
    final source = sources[i];
    final url = source['url']! as String;
    if (!url.startsWith(_allowedPrefix)) {
      throw StateError('Only STEPBible Data sources are allowed: $url');
    }
    final bytes = from == null
        ? await _download(Uri.parse(url))
        : File('$from/${i + 1}.txt').readAsBytesSync();
    final sum = sha256.convert(bytes).toString();
    stdout.writeln('${source['name']} sha256 $sum (${bytes.length} bytes)');
    if (report) continue;
    if (sum != source['sha256']) {
      stderr.writeln(
        '${source['name']}: checksum mismatch, expected "${source['sha256']}"',
      );
      failed = true;
      continue;
    }
    header
      ..writeln('#source\t$url')
      ..writeln('#sha256\t$sum');
    final text = utf8.decode(bytes).replaceFirst('﻿', '');
    for (final line in const LineSplitter().convert(text)) {
      final parsed = parseWord(line);
      if (parsed == null) continue;
      books
          .putIfAbsent(parsed.book, () => {})
          .putIfAbsent(parsed.chapter, () => {})
          .putIfAbsent(parsed.verse, () => [])
          .add(parsed.word);
      words++;
    }
  }
  if (report) return;
  if (failed) exit(1);
  header
    ..writeln('#licence\t${config['licence']}')
    ..writeln('#credit\t${config['credit']}')
    ..writeln('#changes\t${config['changes']}');

  final missing = bookCodes.where((b) => !books.containsKey(b));
  if (missing.isNotEmpty) throw StateError('Books missing: $missing');

  final out = StringBuffer()..write(header);
  var chapters = 0;
  for (final book in bookCodes) {
    final byChapter = books[book]!;
    for (final chapter in byChapter.keys.toList()..sort()) {
      out.writeln('@$book\t$chapter');
      chapters++;
      final byVerse = byChapter[chapter]!;
      for (final verse in byVerse.keys.toList()..sort()) {
        out.writeln('=$verse');
        for (final word in byVerse[verse]!) {
          final line = interlinearWordLine(word);
          if (line.contains('\n') || line.split('\t').length != 6) {
            throw StateError('Bad field in $book $chapter:$verse');
          }
          out.writeln(line);
        }
      }
    }
  }
  final file = out.toString();
  // Round-trip check: the app must be able to read what we wrote.
  final parsed = Interlinear.parse(file);
  if (parsed.chapterCount != chapters) {
    throw StateError('Round trip lost chapters');
  }
  Directory('assets/interlinear').createSync(recursive: true);
  final gz = const GZipEncoder().encode(utf8.encode(file), level: 9);
  File('assets/interlinear/$id.fdi.gz').writeAsBytesSync(gz);
  stdout.writeln(
    '$id: $chapters chapters, $words words, ${gz.length} bytes '
    'compressed',
  );
}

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
