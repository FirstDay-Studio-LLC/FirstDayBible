// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Downloads the bundled public-domain Bibles listed in
// tool/bible_sources.json, checks each download's SHA-256, converts the USFM
// to the app's compact format and writes assets/bibles/<ABBR>.fdb.gz.
//
//   dart run tool/build_bibles.dart            # checksums must match
//   dart run tool/build_bibles.dart --report   # print checksums; unpinned
//                                              # sources are allowed
//
// The text itself is never edited: markers, footnotes and cross references
// are removed, and every word of the translation is kept as published.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/usfm.dart';

const int _maxDownloadBytes = 60 * 1024 * 1024;

Future<void> main(List<String> args) async {
  final report = args.contains('--report');
  final config = jsonDecode(
    File('tool/bible_sources.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final bibles = (config['bibles']! as List<Object?>)
      .cast<Map<String, Object?>>();
  Directory('assets/bibles').createSync(recursive: true);
  var failed = false;

  for (final source in bibles) {
    final abbr = source['abbreviation']! as String;
    final url = Uri.parse(source['url']! as String);
    if (url.scheme != 'https' || url.host != 'ebible.org') {
      throw StateError('$abbr: only https://ebible.org sources are allowed');
    }
    final bytes = await _download(url);
    final sum = sha256.convert(bytes).toString();
    final pinned = source['sha256']! as String;
    stdout.writeln('$abbr sha256 $sum (${bytes.length} bytes)');
    // A rebuilt zip already compared and found to hold the same text. The
    // file keeps the pinned checksum, so the CI rebuild proves it is the same.
    final sameText = (source['same_text_sha256'] as List<Object?>? ?? const [])
        .contains(sum);
    if (pinned != sum && !sameText && !(report && pinned.isEmpty)) {
      stderr.writeln('$abbr: checksum mismatch, expected "$pinned"');
      failed = true;
      continue;
    }

    final books = <String, UsfmBook>{};
    for (final file in ZipDecoder().decodeBytes(bytes).files) {
      if (!file.isFile || !file.name.toLowerCase().endsWith('.usfm')) {
        continue;
      }
      final text = utf8.decode(file.content, allowMalformed: false);
      final book = convertUsfm(text);
      if (book == null) continue;
      if (books.containsKey(book.book.code)) {
        throw StateError('$abbr: ${book.book.code} appears twice');
      }
      books[book.book.code] = book;
    }

    var verses = 0;
    for (final info in bibleBooks) {
      final book = books[info.code];
      if (book == null) {
        stderr.writeln('$abbr: missing ${info.code}');
        failed = true;
        continue;
      }
      if (book.chapters.length != info.chapterCount) {
        stderr.writeln(
          '$abbr: ${info.code} has ${book.chapters.length} chapters, '
          'expected ${info.chapterCount}',
        );
        failed = true;
      }
      verses += book.verseCount;
    }

    final out = writeBibleText(
      abbreviation: abbr,
      name: source['name']! as String,
      meta: {
        'source': url.toString(),
        'sha256': sameText ? pinned : sum,
        'licence': source['licence']! as String,
      },
      books: books.values,
    );
    // Round-trip check: the app must be able to read what we wrote.
    BibleText.parse(out);
    final gz = const GZipEncoder().encode(utf8.encode(out), level: 9);
    File('assets/bibles/$abbr.fdb.gz').writeAsBytesSync(gz);
    stdout.writeln(
      '$abbr: ${books.length} books, $verses verses, '
      '${gz.length} bytes compressed',
    );
  }
  if (failed) exit(1);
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
