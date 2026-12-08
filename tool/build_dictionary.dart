// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Downloads the public-domain Bible dictionaries listed in
// tool/dictionary_sources.json (CCEL ThML XML), checks each download's
// SHA-256, and writes assets/dictionary/<id>.fdd.gz in the app's
// `#FDDICT1` format (see lib/src/study/dictionary_format.dart).
//
//   dart run tool/build_dictionary.dart            # checksums must match
//   dart run tool/build_dictionary.dart --report   # print checksums only
//   dart run tool/build_dictionary.dart --from DIR # use downloaded files in
//                                                  # DIR (named <id>.xml);
//                                                  # still checked
//
// The wording is kept as published. Only the markup changes: paragraphs
// stay paragraphs, list items become paragraphs that start with a
// bullet, Bible references and links to other entries become
// links, and italics and page links become plain text.
//
// This tool must not import Flutter.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:firstday_bible/src/study/dictionary_format.dart';

const int _maxDownloadBytes = 30 * 1024 * 1024;
const String _allowedPrefix =
    'https://raw.githubusercontent.com/neuu-org/bible-dictionary-dataset/';

Future<void> main(List<String> args) async {
  final report = args.contains('--report');
  final fromIndex = args.indexOf('--from');
  final from = fromIndex >= 0 && fromIndex + 1 < args.length
      ? args[fromIndex + 1]
      : null;
  final config = jsonDecode(
    File('tool/dictionary_sources.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final sources = (config['dictionaries']! as List<Object?>)
      .cast<Map<String, Object?>>();
  Directory('assets/dictionary').createSync(recursive: true);
  var failed = false;

  for (final source in sources) {
    final id = source['id']! as String;
    if (!RegExp(r'^[a-z]+$').hasMatch(id)) {
      throw StateError('Bad dictionary id "$id"');
    }
    final url = source['url']! as String;
    if (!url.startsWith(_allowedPrefix)) {
      throw StateError('$id: source not allowed: $url');
    }
    final bytes = from == null
        ? await _download(Uri.parse(url))
        : File('$from/$id.xml').readAsBytesSync();
    final sum = sha256.convert(bytes).toString();
    stdout.writeln('$id sha256 $sum (${bytes.length} bytes)');
    if (report) continue;
    if (sum != source['sha256']) {
      stderr.writeln('$id: checksum mismatch, expected "${source['sha256']}"');
      failed = true;
      continue;
    }

    final result = convertThmlDictionary(utf8.decode(bytes));
    final file = writeDictionary(
      id: id,
      meta: {
        'title': source['title']! as String,
        'source': url,
        'sha256': sum,
        'licence': source['licence']! as String,
        'credit': source['credit']! as String,
      },
      entries: result.entries,
    );
    // Round-trip check: the app must read back exactly what we wrote.
    final parsed = BibleDictionary.parse(file);
    if (parsed.entries.length != result.entries.length) {
      throw StateError('$id: round trip lost entries');
    }
    for (var i = 0; i < parsed.entries.length; i++) {
      if (parsed.entries[i].body != result.entries[i].body ||
          parsed.entries[i].term != result.entries[i].term) {
        throw StateError('$id: round trip changed ${result.entries[i].term}');
      }
    }
    final gz = const GZipEncoder().encode(utf8.encode(file), level: 9);
    File('assets/dictionary/$id.fdd.gz').writeAsBytesSync(gz);
    stdout.writeln(
      '$id: ${result.entries.length} entries, ${result.verseLinks} Bible '
      'references (${result.otherBooks} outside the 66 books), '
      '${result.termLinks} entry links (${result.unresolved} unresolved, '
      'kept as text), ${gz.length} bytes compressed',
    );
  }
  if (failed) exit(1);
}

/// What [convertThmlDictionary] produced.
class ConvertedDictionary {
  ConvertedDictionary(this.entries);

  final List<DictionaryEntry> entries;
  int verseLinks = 0;
  int otherBooks = 0;
  int termLinks = 0;
  int unresolved = 0;
}

final RegExp _entry = RegExp(
  r'<term[^>]*>(.*?)</term>\s*<def[^>]*>(.*?)</def>',
  dotAll: true,
);
// Paragraphs, and list items (Smith's lists the different people of one
// name as a list), in the order they appear.
final RegExp _paragraph = RegExp(r'<(p|li)\b[^>]*>(.*?)</\1>', dotAll: true);
final RegExp _scripRef = RegExp(
  r'<scripRef\b([^>]*)>(.*?)</scripRef>',
  dotAll: true,
);
final RegExp _anchor = RegExp(r'<a\b([^>]*)>(.*?)</a>', dotAll: true);
final RegExp _tag = RegExp(r'<[^>]*>');

/// Converts a CCEL ThML dictionary into entries. Throws [FormatException]
/// if the text contains characters the format reserves.
ConvertedDictionary convertThmlDictionary(String xml) {
  final start = xml.indexOf('<ThML.body');
  if (start < 0) throw const FormatException('Not a ThML file');
  final body = xml.substring(start);

  final raw = <(String, String)>[];
  for (final m in _entry.allMatches(body)) {
    final term = _plain(m.group(1)!);
    if (term.isEmpty) throw const FormatException('Empty headword');
    raw.add((term, m.group(2)!));
  }
  if (raw.isEmpty) throw const FormatException('No entries found');

  // Links name their target loosely ("abrahams bosom" for "Abraham's
  // Bosom"), so match on letters and digits only.
  final byLoose = <String, String>{};
  for (final (term, _) in raw) {
    byLoose.putIfAbsent(_loose(term), () => term);
  }

  final entries = <DictionaryEntry>[];
  final result = ConvertedDictionary(entries);
  for (final (term, def) in raw) {
    final paragraphs = <String>[];
    for (final p in _paragraph.allMatches(def)) {
      final html = p.group(2)!;
      final bullet = p.group(1) == 'li' ? '• ' : '';
      // A few entries hold plain-text tables drawn with bars; keep each
      // table row on its own line.
      final rows = html.replaceAll(_tag, '').trimLeft().startsWith('|')
          ? html.split('\n')
          : [html];
      for (final row in rows) {
        final text = _paragraphText(row, byLoose, result).trim();
        if (text.isNotEmpty) paragraphs.add('$bullet$text');
      }
    }
    if (paragraphs.isEmpty) {
      final text = _paragraphText(def, byLoose, result).trim();
      if (text.isNotEmpty) paragraphs.add(text);
    }
    if (paragraphs.isEmpty) continue;
    entries.add(DictionaryEntry(term, paragraphs.join('\n')));
  }
  return result;
}

String _paragraphText(
  String html,
  Map<String, String> byLoose,
  ConvertedDictionary result,
) {
  final out = StringBuffer();
  var at = 0;
  final links = [..._scripRef.allMatches(html), ..._anchor.allMatches(html)]
    ..sort((a, b) => a.start.compareTo(b.start));
  for (final m in links) {
    if (m.start < at) continue; // nested; already written
    out.write(_plain(html.substring(at, m.start)));
    final attrs = m.group(1)!;
    final label = _plain(m.group(2)!);
    if (m.pattern == _scripRef) {
      final osis = RegExp(r'osisRef="Bible:([^"\s]+)').firstMatch(attrs);
      if (osis == null || label.isEmpty) {
        out.write(label);
      } else {
        result.verseLinks++;
        if (parseDictionaryOsis(osis.group(1)!) == null) result.otherBooks++;
        out.write('{r:${osis.group(1)!}|$label}');
      }
    } else {
      final href = RegExp(r'href="[^"]*\?term=([^"&]+)"').firstMatch(attrs);
      final target = href == null
          ? null
          : byLoose[_loose(Uri.decodeQueryComponent(href.group(1)!))];
      if (href != null) result.termLinks++;
      if (target == null || label.isEmpty) {
        if (href != null) result.unresolved++;
        out.write(label);
      } else {
        out.write('{t:$target|$label}');
      }
    }
    at = m.end;
  }
  out.write(_plain(html.substring(at)));
  return out.toString();
}

String _loose(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

/// Removes tags, decodes entities and folds whitespace. Fails on the
/// characters the file format reserves.
String _plain(String html) {
  final text = _decode(html.replaceAll(_tag, ''))
      .replaceAll(RegExp(r'\s+'), ' ');
  if (text.contains(RegExp(r'[{}]'))) {
    throw FormatException('Reserved character in text', text);
  }
  return text;
}

String _decode(String s) => s.replaceAllMapped(
  RegExp(r'&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos);'),
  (m) {
    final e = m.group(1)!;
    return switch (e) {
      'amp' => '&',
      'lt' => '<',
      'gt' => '>',
      'quot' => '"',
      'apos' => "'",
      _ when e.startsWith('#x') => String.fromCharCode(
        int.parse(e.substring(2), radix: 16),
      ),
      _ => String.fromCharCode(int.parse(e.substring(1))),
    };
  },
);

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
