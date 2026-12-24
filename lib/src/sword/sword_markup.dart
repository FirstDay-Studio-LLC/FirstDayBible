// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import '../bible/bible_text.dart';
import '../bible/reference.dart';
import '../study/dictionary_format.dart' show parseDictionaryOsis;
import '../study/lexicon_format.dart' show normalizeStrong;
import '../study/tagged_text_format.dart' show TaggedWord, maxStrongsPerWord;

/// A verse of a downloaded or imported Bible. Its Strong's numbers and notes
/// are read from [markup] only when they are asked for, so opening a Bible
/// stays quick.
class SwordVerse extends Verse {
  SwordVerse(super.number, super.text, this.markup);

  final String markup;

  late final ({List<TaggedWord> words, List<VerseNote> notes}) _extras =
      SwordMarkup.extractExtras(markup, text);

  @override
  List<TaggedWord> get words => _extras.words;

  @override
  List<VerseNote> get notes => _extras.notes;
}

/// Clean-room plain-text converter for SWORD module markup (OSIS, ThML, GBF,
/// and plain text). Extracts readable verse text or commentary prose without
/// exposing raw XML tags or entity codes.
class SwordMarkup {
  const SwordMarkup._();

  static final RegExp _noteBlock = RegExp(
    r'<(note|rf|scripRef|footnote)\b[^>]*>.*?</\1>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _gbfNote = RegExp(r'<RF[^>]*>.*?<Rf>', dotAll: true);
  static final RegExp _headingBlock = RegExp(
    r'<(title|h[1-6])\b[^>]*>(.*?)</\1>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _blockBreak = RegExp(
    r'</?(?:p|br|lb|l|lg|div|tr|li|blockquote)\b[^>]*\/?>',
    caseSensitive: false,
  );
  static final RegExp _gbfBreaks = RegExp(
    r'<CM>|<CL>|<CI>',
    caseSensitive: false,
  );
  static final RegExp _anyTag = RegExp(r'<[^>]+>');
  static final RegExp _entity = RegExp(r'&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);');

  /// Extracts a clean verse string and any leading canonical/section titles
  /// from raw SWORD verse markup.
  static ({List<String> headings, String text}) extractVerse(String raw) {
    if (raw.isEmpty) return (headings: const [], text: '');
    final headings = <String>[];
    var work = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    work = work.replaceAll(_noteBlock, '').replaceAll(_gbfNote, '');
    work = work.replaceAllMapped(_headingBlock, (m) {
      final inner = _oneLine(m.group(2) ?? '');
      if (inner.isNotEmpty) headings.add(inner);
      return '';
    });
    return (headings: headings, text: _layOut(work));
  }

  /// The text of [markup] on one line, without tags.
  static String _oneLine(String markup) =>
      decodeEntities(markup.replaceAll(_anyTag, ''))
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

  static final RegExp _attribute = RegExp(
    r'([A-Za-z:]+)\s*=\s*(?:"([^"]*)"|'
    "'([^']*)')",
  );

  static Map<String, String> _attributes(String tag) => {
    for (final m in _attribute.allMatches(tag))
      m[1]!.toLowerCase(): decodeEntities(m[2] ?? m[3] ?? ''),
  };

  /// Turns verse markup (with notes and headings taken out) into text, with
  /// a [paragraphBreak] where a paragraph starts and a [lineBreak] where a
  /// line of poetry does.
  static String _layOut(String markup) {
    // Line ends and other control characters in the file are only spaces.
    final marked = markup
        .replaceAll(_space, ' ')
        .replaceAllMapped(_gbfBreaks, (m) {
          return m[0]!.toUpperCase() == '<CM>' ? paragraphBreak : lineBreak;
        })
        .replaceAllMapped(_paragraphMark, (_) => paragraphBreak)
        .replaceAllMapped(_blockBreak, (m) => _breakFor(m[0]!))
        .replaceAll(_anyTag, '');
    return decodeEntities(marked)
        .replaceAll(RegExp('[ \u00A0]+'), ' ')
        .replaceAllMapped(_breakRun, (m) {
          final run = m[0]!;
          // The indent of the last line opened in the run.
          final last = run.lastIndexOf(_oneBreak);
          final indent = run.substring(last + 1).replaceAll(' ', '');
          return (run.contains(paragraphBreak) ? paragraphBreak : lineBreak) +
              indent;
        })
        .replaceAll(RegExp('^ +| +\$'), '');
  }

  static String _breakFor(String tag) {
    final name = _tagName.firstMatch(tag)?[1]!.toLowerCase();
    final type = _attributes(tag)['type'] ?? '';
    switch (name) {
      case 'l':
        final level = int.tryParse(_attributes(tag)['level'] ?? '') ?? 1;
        final closes = tag.startsWith('</') || tag.contains('eID=');
        return closes || level <= 1
            ? lineBreak
            : lineBreak + _indent * (level.clamp(1, 5) - 1);
      case 'br':
      case 'li':
      case 'tr':
        return lineBreak;
      case 'lb':
        return type.contains('paragraph') ? paragraphBreak : lineBreak;
      default:
        return paragraphBreak;
    }
  }

  static const String _indent = '\u2003';
  static final RegExp _space = RegExp(r'[\t\n\u2028\u2029]+');
  static final RegExp _tagName = RegExp(r'^</?([A-Za-z0-9]+)');
  static final RegExp _paragraphMark = RegExp(
    r'<milestone\b[^>]*type="x-(?:extra-)?p"[^>]*>|¶',
    caseSensitive: false,
  );
  static final RegExp _oneBreak = RegExp('[$paragraphBreak$lineBreak]');
  static final RegExp _breakRun = RegExp(
    '[ ]*[$paragraphBreak$lineBreak][ $_indent$paragraphBreak$lineBreak]*',
  );

  /// The break a verse's text starts with, with any indent, or nothing.
  static String leadingBreak(String text) => _leading.firstMatch(text)![0]!;

  /// The break a verse's text ends with, with any indent, or nothing.
  static String trailingBreak(String text) => _trailing.firstMatch(text)![0]!;

  static final RegExp _leading = RegExp(
    '^[$paragraphBreak$lineBreak$_indent]*',
  );
  static final RegExp _trailing = RegExp(
    '[$paragraphBreak$lineBreak$_indent]*\$',
  );

  static final RegExp _extrasTag = RegExp(
    r'<(note|footnote|scripRef)\b([^>]*)>(.*?)</\1>'
    r'|<RF[^>]*>(.*?)<Rf>'
    r'|<w\b([^>]*[^/])>(.*?)</w>'
    r'|<sync\b([^>]*)/?>'
    r'|<W([GH]\d+[a-z]?)>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _strongNumber = RegExp(
    r'(?:^|\s)(?:x-)?strongs?:([GH]\d+[A-Za-z]?)',
    caseSensitive: false,
  );
  static final RegExp _reference = RegExp(
    r'\bosisRef="([^"]+)"',
    caseSensitive: false,
  );
  static final RegExp _lastWord = RegExp(
    r"([\p{L}\p{N}'’\-]+)[^\p{L}\p{N}]*$",
    unicode: true,
  );

  /// Whether a verse's markup has Strong's numbers.
  static bool hasStrongs(String raw) => _anyStrong.hasMatch(raw);

  static final RegExp _anyStrong = RegExp(
    r'strongs?:[GH]\d|<sync\b[^>]*strong|<W[GH]\d',
    caseSensitive: false,
  );

  /// Whether a verse's markup may hold anything [extractExtras] reads.
  static bool hasExtras(String raw) => _extrasTag.hasMatch(raw);

  /// Reads the Strong's-tagged words and the notes of a verse whose clean
  /// text (from [extractVerse]) is [text].
  static ({List<TaggedWord> words, List<VerseNote> notes}) extractExtras(
    String raw,
    String text,
  ) {
    var work = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    work = work.replaceAll(_headingBlock, '');
    final words = <TaggedWord>[];
    final found =
        <({String label, String text, bool cross, List<Passage> to})>[];

    // The text up to the last word that got a number.
    String? lastTagged;

    // A note leaves [_noteMark] behind, to find its place in the text.
    String readTags(String markup) => markup.replaceAllMapped(_extrasTag, (m) {
      if (m[1] != null || m[4] != null) {
        final note = _readNote(
          m[2] ?? '',
          m[3] ?? m[4] ?? '',
          crossTag: m[1]?.toLowerCase() == 'scripref',
        );
        if (note == null) return '';
        found.add(note);
        return _noteMark;
      }
      if (m[6] case final inner?) {
        final before = readTags(inner);
        final attributes = _attributes(m[5]!);
        final strongs = _strongsIn(
          attributes['savlm'] ?? attributes['lemma'] ?? '',
        );
        final word = _oneLine(before.replaceAll(_noteMark, ''));
        if (strongs.isNotEmpty && word.isNotEmpty) {
          words.add(TaggedWord(word, strongs));
        }
        return before;
      }
      // ThML and GBF put the number after the word it belongs to.
      String? strong = m[8];
      if (m[7] case final sync?) {
        final attributes = _attributes(sync);
        if ((attributes['type'] ?? '').toLowerCase() == 'strongs') {
          strong = attributes['value'];
        }
      }
      final number = strong == null ? null : normalizeStrong(strong);
      if (number != null) {
        final before = _oneLine(
          markup.substring(0, m.start).replaceAll(_noteBlock, ''),
        );
        final word = _lastWord.firstMatch(before)?[1];
        if (word != null) {
          if (before == lastTagged && words.isNotEmpty) {
            // Several numbers on the same word.
            final joined = words.removeLast();
            words.add(TaggedWord(joined.text, [...joined.strongs, number]));
          } else {
            words.add(TaggedWord(word, [number]));
          }
          lastTagged = before;
        }
      }
      return '';
    });

    final marked = _layOut(readTags(work));
    // Walk the text and the marked text together: they are the same but for
    // the marks and any space beside them.
    final notes = <VerseNote>[];
    var at = leadingBreak(text).length;
    var crossCount = 0;
    var noteCount = 0;
    for (var i = 0; i < marked.length && notes.length < found.length; i++) {
      final c = marked[i];
      if (c == _noteMark) {
        final note = found[notes.length];
        final fallback = note.cross
            ? String.fromCharCode(0x61 + crossCount++ % 26)
            : '${++noteCount}';
        notes.add(
          VerseNote(
            offset: at,
            label: note.label.isEmpty ? fallback : note.label,
            text: note.text,
            isCrossReference: note.cross,
            passages: note.to,
          ),
        );
      } else if (at < text.length && text[at] == c) {
        at++;
      }
    }
    return (words: List.unmodifiable(words), notes: List.unmodifiable(notes));
  }

  static const String _noteMark = '\uE000';

  static List<String> _strongsIn(String lemma) {
    final out = <String>[];
    for (final m in _strongNumber.allMatches(lemma)) {
      final n = normalizeStrong(m[1]!);
      if (n != null && !out.contains(n)) out.add(n);
      if (out.length == maxStrongsPerWord) break;
    }
    return out;
  }

  static ({String label, String text, bool cross, List<Passage> to})? _readNote(
    String attributes,
    String body, {
    required bool crossTag,
  }) {
    final values = _attributes(attributes);
    // Strong's and grammar notes that some modules carry are not for readers.
    if ((values['type'] ?? '').toLowerCase().contains('strongs')) return null;
    final text = _oneLine(body);
    if (text.isEmpty) return null;
    final passages = <Passage>[
      for (final m in _reference.allMatches(body))
        // `Bible:Gen.1.1` and `Gen.1.1!a` both mean Genesis 1:1.
        for (final ref in m[1]!.split(RegExp(r'\s+')))
          ?parseDictionaryOsis(ref.replaceAll(RegExp(r'^[^:]*:|![^-]*'), '')),
    ];
    final label = decodeEntities(values['n'] ?? '').trim();
    return (
      label: label.length > 3 ? '' : label,
      text: text,
      cross:
          crossTag || (values['type'] ?? '').toLowerCase().contains('crossref'),
      to: passages,
    );
  }

  /// Extracts readable multi-paragraph prose for commentaries and dictionary
  /// entries.
  static String extractProse(String raw) {
    if (raw.isEmpty) return '';
    var work = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    work = work.replaceAllMapped(_headingBlock, (m) {
      final inner = decodeEntities((m.group(2) ?? '').replaceAll(_anyTag, ''))
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      return inner.isEmpty ? '' : '\n\n$inner\n\n';
    });
    work = work
        .replaceAll(_gbfBreaks, '\n')
        .replaceAll(_blockBreak, '\n')
        .replaceAll(_anyTag, '');
    work = decodeEntities(work);
    final lines = <String>[
      for (final line in work.split('\n'))
        line.replaceAll(RegExp(r'[ \t]+'), ' ').trim(),
    ];
    return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  /// Decodes standard XML and numeric character entities.
  static String decodeEntities(String text) {
    if (!text.contains('&')) return text;
    return text.replaceAllMapped(_entity, (m) {
      final token = m.group(1)!;
      switch (token.toLowerCase()) {
        case 'amp':
          return '&';
        case 'lt':
          return '<';
        case 'gt':
          return '>';
        case 'quot':
          return '"';
        case 'apos':
          return "'";
        case 'nbsp':
          return ' ';
        case 'mdash':
          return '—';
        case 'ndash':
          return '–';
        case 'lsquo':
          return '‘';
        case 'rsquo':
          return '’';
        case 'ldquo':
          return '“';
        case 'rdquo':
          return '”';
      }
      if (token.startsWith('#x') || token.startsWith('#X')) {
        final cp = int.tryParse(token.substring(2), radix: 16);
        if (cp != null && cp > 0 && cp <= 0x10FFFF) {
          return String.fromCharCode(cp);
        }
      } else if (token.startsWith('#')) {
        final cp = int.tryParse(token.substring(1));
        if (cp != null && cp > 0 && cp <= 0x10FFFF) {
          return String.fromCharCode(cp);
        }
      }
      return m.group(0)!;
    });
  }
}
