// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Reads Strong's own Greek and Hebrew dictionaries (James Strong, 1890,
// public domain) from the Open Scriptures XML editions into lexicon
// entries. Used by tool/build_strongs_dictionary.dart, so this file has no
// Flutter imports.
//
// Greek (openscriptures/strongs, XML by Ulrik Petersen):
//   <entry strongs="00025"> <strongs>25</strongs>
//     <greek unicode="ἀγαπάω" translit="agapáō"/> ...
//     <strongs_derivation>from <strongsref strongs="5689"/>;</...>
//     <strongs_def> to love</strongs_def><kjv_def>:--love.</kjv_def>
//   </entry>
//
// Hebrew (openscriptures/HebrewLexicon, HebrewStrong.xml):
//   <entry id="H1"> <w pos="n-m" xlit="ʼâb">אָב</w>
//     <source>a primitive word;</source>
//     <meaning><def>father</def>, in a literal ...</meaning>
//     <usage>chief, (fore-) father(-less) ...</usage>
//   </entry>

import 'lexicon_format.dart';

final RegExp _greekEntry = RegExp(
  r'<entry strongs="(\d+)">(.*?)</entry>',
  dotAll: true,
);
final RegExp _hebrewEntry = RegExp(
  r'<entry id="H(\d+)">(.*?)</entry>',
  dotAll: true,
);

/// Longest short meaning kept; longer ones are cut at a word.
const int _maxGloss = 60;

/// The entries of Strong's Greek dictionary, in number order.
List<LexiconEntry> strongsGreekEntries(String xml) {
  final out = <LexiconEntry>[];
  for (final m in _greekEntry.allMatches(xml)) {
    final number = 'G${int.parse(m.group(1)!).toString().padLeft(4, '0')}';
    final body = m.group(2)!;
    final head = RegExp(r'<greek [^>]*/>').firstMatch(body)?.group(0) ?? '';
    final derivation = _part(body, 'strongs_derivation', _greekText);
    final meaning = _part(body, 'strongs_def', _greekText);
    var kjv = _part(body, 'kjv_def', _greekText);
    kjv = kjv.replaceFirst(RegExp(r'^[:\-\s]+'), '');
    // Text after </kjv_def>, such as "Compare G5368.", belongs to it.
    final after = body.contains('</kjv_def>')
        ? _greekText(
            body
                .substring(body.indexOf('</kjv_def>') + 10)
                .replaceAll(RegExp(r'<see [^>]*/>'), ''),
          )
        : '';
    // The XML splits Strong's one paragraph into "derivation" and
    // "definition" at odd places, so they are shown together, as printed.
    final paragraph = [
      derivation,
      meaning,
    ].where((p) => p.isNotEmpty).join(' ');
    if (paragraph.isEmpty && kjv.isEmpty) continue; // an unused number
    out.add(
      LexiconEntry(
        key: number,
        strong: number,
        lemma: _attribute(head, 'unicode'),
        transliteration: _attribute(head, 'translit'),
        morph: '',
        gloss: _shortGloss(_firstMeaning(paragraph) ?? kjv),
        definition: [
          if (paragraph.isNotEmpty) paragraph,
          if (kjv.isNotEmpty)
            'KJV: ${[kjv, after].where((s) => s.isNotEmpty).join(' ')}',
        ].join('\n'),
      ),
    );
  }
  return out;
}

/// The entries of Strong's Hebrew dictionary, in number order.
List<LexiconEntry> strongsHebrewEntries(String xml) {
  final out = <LexiconEntry>[];
  for (final m in _hebrewEntry.allMatches(xml)) {
    final number = 'H${int.parse(m.group(1)!).toString().padLeft(4, '0')}';
    final body = m.group(2)!;
    final word = RegExp(r'<w ([^>]*)>([^<]*)</w>').firstMatch(body);
    final attributes = word?.group(1) ?? '';
    final source = _part(body, 'source', _hebrewText);
    final meaningXml =
        RegExp(
          r'<meaning>(.*?)</meaning>',
          dotAll: true,
        ).firstMatch(body)?.group(1) ??
        '';
    final meaning = _hebrewText(meaningXml);
    final usage = _part(body, 'usage', _hebrewText);
    final note = _part(body, 'note', _hebrewText);
    final defs = [
      for (final d in RegExp(r'<def>(.*?)</def>').allMatches(meaningXml))
        _hebrewText(d.group(1)!),
    ];
    final kind = hebrewPartOfSpeech(_attribute(attributes, 'pos'));
    out.add(
      LexiconEntry(
        key: number,
        strong: number,
        lemma: word?.group(2)?.trim() ?? '',
        transliteration: _attribute(attributes, 'xlit'),
        morph: '',
        gloss: _shortGloss(defs.isNotEmpty ? defs.toSet().join(', ') : usage),
        definition: [
          if (kind.isNotEmpty) 'Part of speech: $kind',
          if (source.isNotEmpty) 'Origin: $source',
          if (meaning.isNotEmpty) 'Meaning: $meaning',
          if (usage.isNotEmpty) 'KJV: $usage',
          if (note.isNotEmpty) 'Note: $note',
        ].join('\n'),
      ),
    );
  }
  return out;
}

/// Spells out the part of speech codes in Strong's Hebrew dictionary, such
/// as `n-m` → `masculine noun`. Several codes are joined with "or".
String hebrewPartOfSpeech(String codes) => [
  for (final code in codes.split(' '))
    if (code.isNotEmpty) _hebrewPos[code] ?? code,
].join(' or ');

const Map<String, String> _hebrewPos = {
  'n': 'noun',
  'n-m': 'masculine noun',
  'n-f': 'feminine noun',
  'n-pr': 'proper name',
  'n-pr-m': 'name of a man',
  'n-pr-f': 'name of a woman',
  'n-pr-loc': 'name of a place',
  'np': 'proper name',
  'v': 'verb',
  'a': 'adjective',
  'a-m': 'masculine adjective',
  'a-f': 'feminine adjective',
  'adv': 'adverb',
  'prep': 'preposition',
  'conj': 'conjunction',
  'inj': 'interjection',
  'd': 'demonstrative',
  'p': 'pronoun',
  'prt': 'particle',
  'i': 'interrogative',
};

String _part(String body, String tag, String Function(String) text) {
  final m = RegExp('<$tag>(.*?)</$tag>', dotAll: true).firstMatch(body);
  return m == null ? '' : text(m.group(1)!);
}

String _attribute(String element, String name) =>
    _unescape(RegExp('\\b$name="([^"]*)"').firstMatch(element)?.group(1) ?? '')
        .trim();

String _greekText(String xml) => _plain(
  xml
      .replaceAllMapped(
        RegExp(r'<strongsref language="(\w+)" strongs="(\d+)"\s*/>'),
        (m) =>
            '${m.group(1) == 'HEBREW' ? 'H' : 'G'}'
            '${int.parse(m.group(2)!).toString().padLeft(4, '0')}',
      )
      .replaceAllMapped(
        RegExp(r'<greek [^>]*unicode="([^"]*)"[^>]*/>'),
        (m) => m.group(1)!,
      )
      .replaceAll(RegExp(r'<pronunciation [^>]*/>'), ''),
);

String _hebrewText(String xml) => _plain(
  xml.replaceAllMapped(
    RegExp(r'<w [^>]*src="H(\d+)"[^>]*>[^<]*</w>'),
    (m) => 'H${int.parse(m.group(1)!).toString().padLeft(4, '0')}',
  ),
);

String _plain(String xml) =>
    _unescape(xml.replaceAll(RegExp('<[^>]*>'), ''))
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

// The start of a part of Strong's paragraph that says where the word
// comes from rather than what it means.
final RegExp _origin = RegExp(
  r'^(of|from|perhaps|probably|apparently|akin|by|in|a (primary|primitive|'
  r'form|prolonged|strengthened|reduplicated|contracted)|the same|'
  r'contracted|prolonged|strengthened|reduplicated|middle|neuter|'
  r'feminine|masculine|plural|genitive|dative|accusative|comparative|'
  r'superlative|corresponding|compare|including|used|properly)\b',
  caseSensitive: false,
);

/// The first part of Strong's paragraph (split at `;`) that gives a
/// meaning, not the word's origin. Null if every part is about origin.
String? _firstMeaning(String paragraph) {
  for (final part in _splitOutsideBrackets(paragraph, ';')) {
    final p = part.trim();
    if (p.isEmpty || _origin.hasMatch(p)) continue;
    if (RegExp(r'[GH]\d{4}').hasMatch(p) && p.length < 40) continue;
    return p;
  }
  return null;
}

/// Splits [text] at each [separator] that is not inside brackets.
List<String> _splitOutsideBrackets(String text, String separator) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == '(') depth++;
    if (c == ')' && depth > 0) depth--;
    if (c == separator && depth == 0) {
      parts.add(text.substring(start, i));
      start = i + 1;
    }
  }
  parts.add(text.substring(start));
  return parts;
}

String _shortGloss(String text) {
  var s = _splitOutsideBrackets(text, ';').first;
  s = _splitOutsideBrackets(s, ':').first.trim();
  if (s.endsWith(',') || s.endsWith('.')) s = s.substring(0, s.length - 1);
  if (s.length <= _maxGloss) return s;
  final cut = s.lastIndexOf(' ', _maxGloss);
  return '${s.substring(0, cut > 20 ? cut : _maxGloss)}…';
}
