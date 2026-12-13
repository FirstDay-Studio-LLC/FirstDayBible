// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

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
    work = work.replaceAll(_noteBlock, '');
    work = work.replaceAllMapped(_headingBlock, (m) {
      final inner = decodeEntities((m.group(2) ?? '').replaceAll(_anyTag, ''))
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (inner.isNotEmpty) headings.add(inner);
      return '';
    });
    work = work
        .replaceAll(_gbfBreaks, ' ')
        .replaceAll(_blockBreak, ' ')
        .replaceAll(_anyTag, '');
    final clean = decodeEntities(work).replaceAll(RegExp(r'\s+'), ' ').trim();
    return (headings: headings, text: clean);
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
    return lines
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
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
