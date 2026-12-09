// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Builds the King James Version's Strong's numbers from the same pinned,
// checksummed ebible.org USFM download as the bundled KJV (the KJV entry in
// tool/bible_sources.json) and writes assets/tagged/kjv-strongs.fdt.gz in
// the app's `#FDTAG1` format (see lib/src/study/tagged_text_format.dart).
//
//   dart run tool/build_tagged_text.dart
//
// The output file is not committed: CI builds it, and release builds run
// this tool first.
//
// This tool must not import Flutter.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/study/tagged_text_format.dart';

const int _maxDownloadBytes = 60 * 1024 * 1024;
const String _output = 'assets/tagged/kjv-strongs.fdt.gz';
const String _abbreviation = 'KJV';

/// Fewer tagged verses than this means the source changed shape.
const int _minVerses = 30000;

Future<void> main(List<String> args) async {
  final config = jsonDecode(
    File('tool/bible_sources.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final source = (config['bibles']! as List<Object?>)
      .cast<Map<String, Object?>>()
      .singleWhere((b) => b['abbreviation'] == _abbreviation);
  final url = Uri.parse(source['url']! as String);
  if (url.scheme != 'https' || url.host != 'ebible.org') {
    throw StateError('Only https://ebible.org sources are allowed');
  }

  final bytes = await _download(url);
  final sum = sha256.convert(bytes).toString();
  stdout.writeln('$_abbreviation sha256 $sum (${bytes.length} bytes)');
  if (sum != source['sha256']) {
    stderr.writeln('Checksum mismatch, expected "${source['sha256']}"');
    exit(1);
  }

  final verses = <VerseRef, List<TaggedWord>>{};
  final booksSeen = <String>{};
  for (final file in ZipDecoder().decodeBytes(bytes).files) {
    if (!file.isFile || !file.name.toLowerCase().endsWith('.usfm')) continue;
    final book = taggedWordsInUsfmBook(utf8.decode(file.content));
    if (book == null) continue;
    for (final ref in book.keys) {
      booksSeen.add(ref.book.code);
    }
    verses.addAll(book);
  }
  final missing = [
    for (final b in bibleBooks)
      if (!booksSeen.contains(b.code)) b.code,
  ];
  if (missing.isNotEmpty) {
    throw StateError("No Strong's numbers in: ${missing.join(' ')}");
  }
  if (verses.length < _minVerses) {
    throw StateError('Only ${verses.length} tagged verses');
  }

  final sorted = verses.keys.toList()..sort();
  final out = StringBuffer()
    ..writeln('$taggedTextMagic\t$_abbreviation')
    ..writeln('#source\t$url')
    ..writeln('#sha256\t$sum')
    ..writeln('#licence\t${source['licence']}');
  var words = 0;
  for (final ref in sorted) {
    out.writeln(taggedTextLine(ref, verses[ref]!));
    words += verses[ref]!.length;
  }
  final file = out.toString();

  // Round-trip check: the app must be able to read what we wrote.
  final parsed = TaggedText.parse(file);
  if (parsed.verseCount != sorted.length) {
    throw StateError('Round trip lost verses');
  }

  final gz = const GZipEncoder().encode(utf8.encode(file), level: 9);
  Directory('assets/tagged').createSync(recursive: true);
  File(_output).writeAsBytesSync(gz);
  stdout.writeln(
    '${sorted.length} verses, $words tagged words, '
    '${gz.length} bytes compressed',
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
