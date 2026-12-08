// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Downloads OpenBible.info's cross references (CC BY 4.0) listed in
// tool/cross_reference_sources.json, checks the download's SHA-256, and
// writes assets/crossrefs/openbible.fdx.gz in the app's `#FDXREF1` format
// (see lib/src/study/cross_reference_format.dart).
//
//   dart run tool/build_cross_references.dart          # checksum must match
//   dart run tool/build_cross_references.dart --report # print checksum only
//   dart run tool/build_cross_references.dart --from FILE
//                                   # use a downloaded zip; still checked
//
// The output file is not committed: CI builds it before building the app.
//
// This tool must not import Flutter, so the format helpers it shares with
// the app live in lib/src/study/cross_reference_format.dart.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/study/cross_reference_format.dart';

const int _maxDownloadBytes = 20 * 1024 * 1024;
const int _maxTextBytes = 64 * 1024 * 1024;
const String _allowedPrefix = 'https://a.openbible.info/data/';
const String _output = 'assets/crossrefs/openbible.fdx.gz';

/// More dropped references than this means the source changed shape.
const int _maxDropped = 2000;

Future<void> main(List<String> args) async {
  final report = args.contains('--report');
  final fromIndex = args.indexOf('--from');
  final from = fromIndex >= 0 && fromIndex + 1 < args.length
      ? args[fromIndex + 1]
      : null;
  final config = jsonDecode(
    File('tool/cross_reference_sources.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final url = config['url']! as String;
  if (!url.startsWith(_allowedPrefix)) {
    throw StateError('Only OpenBible.info sources are allowed');
  }
  final minVotes = config['minVotes']! as int;

  final bytes = from == null
      ? await _download(Uri.parse(url))
      : File(from).readAsBytesSync();
  final sum = sha256.convert(bytes).toString();
  stdout.writeln('cross references sha256 $sum (${bytes.length} bytes)');
  if (report) return;
  if (sum != config['sha256']) {
    stderr.writeln('Checksum mismatch, expected "${config['sha256']}"');
    exit(1);
  }

  ArchiveFile? textFile;
  for (final file in ZipDecoder().decodeBytes(bytes).files) {
    if (file.isFile && file.name.toLowerCase().endsWith('.txt')) {
      if (textFile != null) throw const FormatException('Two text files');
      textFile = file;
    }
  }
  if (textFile == null) throw const FormatException('No text file in zip');
  if (textFile.size > _maxTextBytes) {
    throw const FormatException('Text file too large');
  }
  final text = utf8.decode(textFile.content);

  // verse code -> (verse, [(passage, votes, order)])
  final byVerse = <String, (VerseRef, List<(Passage, int, int)>)>{};
  var kept = 0;
  var lowVotes = 0;
  var dropped = 0;
  var order = 0;
  for (final line in const LineSplitter().convert(text)) {
    if (line.isEmpty || line.startsWith('From Verse')) continue;
    final f = line.split('\t');
    if (f.length < 3) throw FormatException('Short line: $line');
    final votes = int.tryParse(f[2].trim());
    if (votes == null) throw FormatException('Bad votes: $line');
    if (votes < minVotes) {
      lowVotes++;
      continue;
    }
    final verse = parseOsisVerse(f[0]);
    final target = parseOsisPassage(f[1]);
    if (verse == null || target == null) {
      dropped++;
      if (dropped <= 20) stdout.writeln('dropped: $line');
      continue;
    }
    byVerse.putIfAbsent(verse.code, () => (verse, [])).$2.add((
      target,
      votes,
      order++,
    ));
    kept++;
  }
  if (dropped > _maxDropped) {
    throw StateError('$dropped references dropped; check the source format');
  }

  final verses = byVerse.values.toList()..sort((a, b) => a.$1.compareTo(b.$1));
  final out = StringBuffer()
    ..writeln(crossReferenceMagic)
    ..writeln('#source\t$url')
    ..writeln('#sha256\t$sum')
    ..writeln('#licence\t${config['licence']}')
    ..writeln('#credit\t${config['credit']}');
  for (final (verse, targets) in verses) {
    // Most votes first; equal votes keep the source's order.
    targets.sort((a, b) {
      final byVotes = b.$2.compareTo(a.$2);
      return byVotes != 0 ? byVotes : a.$3.compareTo(b.$3);
    });
    final seen = <String>{};
    out.writeln(
      crossReferenceLine(verse, [
        for (final t in targets)
          if (seen.add(t.$1.code)) t.$1,
      ]),
    );
  }
  final file = out.toString();

  // Round-trip check: the app must be able to read what we wrote.
  final parsed = CrossReferences.parse(file);
  if (parsed.verseCount != verses.length) {
    throw StateError('Round trip lost verses');
  }
  for (final (verse, _) in verses.take(50)) {
    if (parsed.forVerse(verse).isEmpty) {
      throw StateError('Round trip lost ${verse.code}');
    }
  }

  final gz = const GZipEncoder().encode(utf8.encode(file), level: 9);
  Directory('assets/crossrefs').createSync(recursive: true);
  File(_output).writeAsBytesSync(gz);
  stdout.writeln(
    '${verses.length} verses, $kept references kept, $lowVotes under '
    '$minVotes votes, $dropped dropped, ${gz.length} bytes compressed',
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
