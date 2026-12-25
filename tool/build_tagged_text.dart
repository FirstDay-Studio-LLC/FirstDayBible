// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Builds the Strong's numbers of each bundled translation with a `strongs`
// entry in tool/bible_sources.json, from a pinned, checksummed USFM download
// (the bundled text's own ebible.org download for `"strongs": true`, or the
// download the entry names), and writes
// assets/tagged/<abbreviation>-strongs.fdt.gz (such as kjv-strongs.fdt.gz)
// in the app's `#FDTAG1` format (see lib/src/study/tagged_text_format.dart).
//
//   dart run tool/build_tagged_text.dart [--survey]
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

/// Where downloads may come from. GitHub release downloads redirect to
/// GitHub's own file host; the checksum is checked either way.
const Set<String> _allowedHosts = {'ebible.org', 'github.com'};

/// Fewer tagged verses than this means the source changed shape.
const int _minVerses = 29000;

/// Builds every translation in tool/bible_sources.json that has a
/// `strongs` entry. With `--survey`, also downloads the others and prints
/// how many Strong's-tagged words each has, without writing them.
Future<void> main(List<String> args) async {
  final survey = args.contains('--survey');
  final config = jsonDecode(
    File('tool/bible_sources.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final sources = (config['bibles']! as List<Object?>)
      .cast<Map<String, Object?>>();
  var built = 0;
  for (final bible in sources) {
    final strongs = bible['strongs'];
    final wanted = strongs != null && strongs != false;
    if (!wanted && !survey) continue;
    // `"strongs": true` uses the bundled text's own download; an object
    // names a separate download of the same translation.
    final source = strongs is Map<String, Object?>
        ? {...strongs, 'abbreviation': bible['abbreviation']}
        : bible;
    await _build(source, write: wanted);
    if (wanted) built++;
  }
  if (built == 0) throw StateError("No translation is marked for Strong's");
}

/// Where the tagged words of [abbreviation] go, such as
/// `assets/tagged/kjv-strongs.fdt.gz`.
String _outputFor(String abbreviation) =>
    'assets/tagged/${abbreviation.toLowerCase()}-strongs.fdt.gz';

Future<void> _build(Map<String, Object?> source, {required bool write}) async {
  final abbreviation = source['abbreviation']! as String;
  final url = Uri.parse(source['url']! as String);
  if (url.scheme != 'https' || !_allowedHosts.contains(url.host)) {
    throw StateError('Only https://ebible.org and github.com are allowed');
  }

  final bytes = await _download(url);
  final sum = sha256.convert(bytes).toString();
  stdout.writeln('$abbreviation sha256 $sum (${bytes.length} bytes)');
  final sameText = (source['same_text_sha256'] as List<Object?>? ?? const [])
      .contains(sum);
  if (sum != source['sha256'] && !sameText) {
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
  var words = 0;
  for (final list in verses.values) {
    words += list.length;
  }
  if (!write) {
    stdout.writeln(
      "$abbreviation survey: ${verses.length} verses with Strong's numbers, "
      '$words tagged words, ${66 - missing.length} of 66 books',
    );
    return;
  }
  if (missing.isNotEmpty) {
    throw StateError(
      "$abbreviation: no Strong's numbers in: ${missing.join(' ')}",
    );
  }
  if (verses.length < _minVerses) {
    throw StateError('$abbreviation: only ${verses.length} tagged verses');
  }

  final sorted = verses.keys.toList()..sort();
  final out = StringBuffer()
    ..writeln('$taggedTextMagic\t$abbreviation')
    ..writeln('#source\t$url')
    ..writeln('#sha256\t$sum')
    ..writeln('#licence\t${source['licence']}');
  for (final ref in sorted) {
    out.writeln(taggedTextLine(ref, verses[ref]!));
  }
  final file = out.toString();

  // Round-trip check: the app must be able to read what we wrote.
  final parsed = TaggedText.parse(file);
  if (parsed.verseCount != sorted.length) {
    throw StateError('$abbreviation: round trip lost verses');
  }

  final gz = const GZipEncoder().encode(utf8.encode(file), level: 9);
  Directory('assets/tagged').createSync(recursive: true);
  File(_outputFor(abbreviation)).writeAsBytesSync(gz);
  stdout.writeln(
    '$abbreviation: ${sorted.length} verses, $words tagged words, '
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
