// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// The app's Bible dictionary file format, `#FDDICT1`. This file has no
// Flutter imports so tool/build_dictionary.dart can use it.
//
// A file is UTF-8 text, one record per line, fields separated by tabs:
//
//   #FDDICT1 <id>
//   #title   <title shown in the app>
//   #source  <url>
//   #sha256  <checksum of the download>
//   #licence <licence>
//   #credit  <credit line>
//   <term>   <body>
//
// The body is escaped with [escapeField], so paragraphs are separated by
// `\n`. Inside a paragraph, links are written in braces:
//
//   {r:Exod.4.27-Exod.4.30|27-30}   a Bible reference (OSIS) and its text
//   {t:moses|MOSES}                 another entry of the dictionary
//
// Link targets never contain a bar, and the text never contains braces;
// the build tool checks that.

import '../bible/reference.dart';
import 'cross_reference_format.dart' show osisToUsfm, parseOsisPassage;
import 'lexicon_format.dart' show escapeField, unescapeField;

export 'lexicon_format.dart' show escapeField, unescapeField;

/// First field of the first line of every dictionary file.
const String dictionaryMagic = '#FDDICT1';

/// A piece of a dictionary paragraph: plain text, a Bible reference or a
/// link to another entry.
sealed class DictionarySpan {
  const DictionarySpan(this.text);

  /// The words shown.
  final String text;
}

/// Plain text.
class DictionaryText extends DictionarySpan {
  const DictionaryText(super.text);
}

/// A Bible reference. [passage] is null when it points outside the
/// 66-book Bible (for example 1 Maccabees); it is then shown as text.
class DictionaryVerseLink extends DictionarySpan {
  const DictionaryVerseLink(super.text, this.osis, this.passage);

  final String osis;
  final Passage? passage;
}

/// A link to another entry, by its key (such as `moses`).
class DictionaryTermLink extends DictionarySpan {
  const DictionaryTermLink(super.text, this.key);

  final String key;
}

/// One dictionary entry.
class DictionaryEntry {
  const DictionaryEntry(this.term, this.body);

  /// The headword, such as `Aaron`.
  final String term;

  /// The encoded body (see the file comment), already unescaped.
  final String body;

  /// The lookup key: the headword in lower case.
  String get key => dictionaryKey(term);

  /// The body split into paragraphs of spans.
  List<List<DictionarySpan>> get paragraphs => [
    for (final p in body.split('\n'))
      if (p.trim().isNotEmpty) parseDictionaryParagraph(p),
  ];

  /// The body as plain text, without link markup.
  String get plainText =>
      paragraphs.map((p) => p.map((s) => s.text).join()).join('\n');
}

/// Normalizes a headword or link target for lookup.
String dictionaryKey(String term) =>
    term.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

final RegExp _link = RegExp(r'\{([rt]):([^|{}]*)\|([^{}]*)\}');

/// Parses one encoded paragraph.
List<DictionarySpan> parseDictionaryParagraph(String paragraph) {
  final out = <DictionarySpan>[];
  var at = 0;
  for (final m in _link.allMatches(paragraph)) {
    if (m.start > at) {
      out.add(DictionaryText(paragraph.substring(at, m.start)));
    }
    final target = m.group(2)!;
    final text = m.group(3)!;
    out.add(
      m.group(1) == 'r'
          ? DictionaryVerseLink(text, target, parseDictionaryOsis(target))
          : DictionaryTermLink(text, dictionaryKey(target)),
    );
    at = m.end;
  }
  if (at < paragraph.length) out.add(DictionaryText(paragraph.substring(at)));
  return out;
}

/// Parses an OSIS reference as used in dictionaries: a verse or verse
/// range (`Gen.1.1`, `Exod.4.27-Exod.4.30`) or a whole chapter
/// (`Gen.12`). Returns null if malformed or outside the 66 books.
Passage? parseDictionaryOsis(String osis) {
  final bits = osis.split('.');
  if (bits.length == 2 && !osis.contains('-')) {
    final code = osisToUsfm(bits[0]);
    final chapter = int.tryParse(bits[1]);
    if (code == null || chapter == null) return null;
    final passage = Passage.tryParse('$code.$chapter');
    return passage;
  }
  return parseOsisPassage(osis);
}

/// A Bible dictionary read from a `#FDDICT1` file.
class BibleDictionary {
  /// Creates an immutable [BibleDictionary] from pre-parsed [entries].
  factory BibleDictionary.fromEntries({
    required String id,
    required Map<String, String> meta,
    required List<DictionaryEntry> entries,
  }) => BibleDictionary._(
    id,
    Map<String, String>.unmodifiable(meta),
    List<DictionaryEntry>.unmodifiable(entries),
  );

  BibleDictionary._(this.id, this.meta, this.entries)
    : _keys = [for (final e in entries) e.key] {
    for (var i = 0; i < entries.length; i++) {
      _byKey.putIfAbsent(_keys[i], () => <int>[]).add(i);
    }
  }

  /// Parses a `#FDDICT1` file. Throws [FormatException] if malformed.
  factory BibleDictionary.parse(String text) {
    final lines = text.split('\n');
    final head = lines.first.split('\t');
    if (head.length != 2 || head[0] != dictionaryMagic || head[1].isEmpty) {
      throw const FormatException('Not a FirstDay dictionary file');
    }
    final meta = <String, String>{};
    final entries = <DictionaryEntry>[];
    for (final line in lines.skip(1)) {
      if (line.isEmpty) continue;
      final tab = line.indexOf('\t');
      if (tab <= 0) throw FormatException('Bad dictionary line', line);
      if (line.startsWith('#')) {
        meta[line.substring(1, tab)] = line.substring(tab + 1);
        continue;
      }
      entries.add(
        DictionaryEntry(
          line.substring(0, tab),
          unescapeField(line.substring(tab + 1)),
        ),
      );
    }
    return BibleDictionary._(head[1], meta, List.unmodifiable(entries));
  }

  /// Short id, such as `easton`.
  final String id;

  /// Title, source, checksum, licence and credit.
  final Map<String, String> meta;

  /// Every entry, in the dictionary's order.
  final List<DictionaryEntry> entries;

  /// The key of each entry, made once: a search runs at every key typed.
  final List<String> _keys;
  final Map<String, List<int>> _byKey = {};

  /// Title shown in the app.
  String get title => meta['title'] ?? id;

  /// Credit shown with the entries.
  String get credit => meta['credit'] ?? '';

  /// Entries whose headword is [term] (some headwords have more than one
  /// entry, such as two people with the same name).
  List<DictionaryEntry> lookup(String term) => [
    for (final i in _byKey[dictionaryKey(term)] ?? const <int>[]) entries[i],
  ];

  /// Entries whose headword matches [query]: exact matches first, then
  /// headwords starting with it, then headwords containing it.
  List<DictionaryEntry> search(String query, {int limit = 100}) {
    final q = dictionaryKey(query);
    if (q.isEmpty) return const [];
    final exact = <DictionaryEntry>[];
    final starts = <DictionaryEntry>[];
    final contains = <DictionaryEntry>[];
    for (final (i, e) in entries.indexed) {
      final k = _keys[i];
      if (k == q) {
        exact.add(e);
      } else if (k.startsWith(q)) {
        starts.add(e);
      } else if (k.contains(q)) {
        contains.add(e);
      }
    }
    return [...exact, ...starts, ...contains].take(limit).toList();
  }
}

/// Writes a `#FDDICT1` file. Used by the build tool and tests.
String writeDictionary({
  required String id,
  required Map<String, String> meta,
  required List<DictionaryEntry> entries,
}) {
  final out = StringBuffer()..writeln('$dictionaryMagic\t$id');
  for (final m in meta.entries) {
    out.writeln('#${m.key}\t${m.value.replaceAll(RegExp(r'[\t\r\n]+'), ' ')}');
  }
  for (final e in entries) {
    out.writeln('${e.term}\t${escapeField(e.body)}');
  }
  return out.toString();
}
