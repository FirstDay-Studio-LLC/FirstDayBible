// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../annotations/annotations.dart';
import '../annotations/verse_mark.dart';
import '../bible/reference.dart';
import '../share/share_content.dart' show plainVerseText;
import 'reader_controller.dart';

/// `3-5, 8` for verses 3, 4, 5 and 8.
String verseListLabel(Iterable<int> verses) {
  final sorted = verses.toSet().toList()..sort();
  final parts = <String>[];
  for (var i = 0; i < sorted.length; i++) {
    final first = sorted[i];
    while (i + 1 < sorted.length && sorted[i + 1] == sorted[i] + 1) {
      i++;
    }
    parts.add(sorted[i] == first ? '$first' : '$first-${sorted[i]}');
  }
  return parts.join(', ');
}

/// The selected verses as text to paste: the words, then the reference.
/// Verse numbers are included when there is more than one verse.
String selectedVersesText(ReaderController reader) {
  final selection = reader.selection;
  final bible = reader.text;
  if (selection == null || bible == null) return '';
  final picked = [
    for (final v in bible.verses(selection.book, selection.chapter))
      if (selection.verses.contains(v.first)) v,
  ];
  if (picked.isEmpty) return '';
  final text = picked
      .map(
        (v) => picked.length == 1
            ? plainVerseText(v.text)
            : '${v.number} ${plainVerseText(v.text)}',
      )
      .join(' ');
  final numbers = verseListLabel(picked.map((v) => v.first));
  return '$text\n— ${selection.book.name} ${selection.chapter}:$numbers '
      '(${reader.translationId})';
}

/// Shown under the text while several verses are being picked: copy,
/// highlight or bookmark them all at once.
class VerseSelectionBar extends StatelessWidget {
  const VerseSelectionBar({
    super.key,
    required this.reader,
    required this.annotations,
  });

  final ReaderController reader;
  final Annotations annotations;

  List<VerseRef> get _refs {
    final s = reader.selection;
    if (s == null) return const [];
    return [
      for (final v in s.verses.toList()..sort()) VerseRef(s.book, s.chapter, v),
    ];
  }

  void _copy(BuildContext context) {
    final text = selectedVersesText(reader);
    final count = _refs.length;
    reader.endSelection();
    if (text.isEmpty) return;
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(count == 1 ? 'Copied 1 verse' : 'Copied $count verses'),
      ),
    );
  }

  void _highlight(HighlightColor? color) {
    for (final ref in _refs) {
      annotations.setHighlight(ref, color);
    }
    reader.endSelection();
  }

  void _bookmark() {
    for (final ref in _refs) {
      annotations.setBookmarked(ref, bookmarked: true);
    }
    reader.endSelection();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = reader.selection;
    if (s == null) return const SizedBox.shrink();
    final any = s.verses.isNotEmpty;
    return Material(
      key: const ValueKey('verse-selection-bar'),
      color: theme.colorScheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      any
                          ? '${s.book.name} ${s.chapter}:${verseListLabel(s.verses)}'
                          : 'Tap the verses you want',
                      style: theme.textTheme.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('selection-bookmark'),
                    tooltip: 'Bookmark',
                    onPressed: any ? _bookmark : null,
                    icon: const Icon(Icons.bookmark_add_outlined),
                  ),
                  IconButton(
                    key: const ValueKey('selection-copy'),
                    tooltip: 'Copy',
                    onPressed: any ? () => _copy(context) : null,
                    icon: const Icon(Icons.copy_outlined),
                  ),
                  IconButton(
                    key: const ValueKey('selection-cancel'),
                    tooltip: 'Stop selecting',
                    onPressed: reader.endSelection,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final color in HighlightColor.values)
                      IconButton(
                        key: ValueKey('selection-highlight-${color.name}'),
                        tooltip: 'Highlight ${color.label.toLowerCase()}',
                        onPressed: any ? () => _highlight(color) : null,
                        icon: Icon(
                          Icons.circle,
                          size: 30,
                          color: any ? color.color : theme.disabledColor,
                        ),
                      ),
                    IconButton(
                      key: const ValueKey('selection-highlight-none'),
                      tooltip: 'No highlight',
                      onPressed: any ? () => _highlight(null) : null,
                      icon: const Icon(Icons.format_color_reset_outlined),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
