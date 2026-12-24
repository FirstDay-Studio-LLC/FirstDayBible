// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/bible_text.dart';
import '../bible/reference.dart';
import '../search/search_page.dart' show verseTextAt;

/// Shows what a footnote or cross-reference mark in the text says. Tapping
/// a passage it points to opens it.
Future<void> showVerseNote(
  BuildContext context, {
  required VerseRef verse,
  required VerseNote note,
  required BibleText bible,
  required ValueChanged<Passage> onOpen,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  constraints: BoxConstraints(
    maxWidth: 640,
    maxHeight: MediaQuery.sizeOf(context).height * 0.6,
  ),
  builder: (context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ListView(
        key: const ValueKey('verse-note'),
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              note.isCrossReference
                  ? 'Cross references: ${verse.label}'
                  : 'Footnote: ${verse.label}',
              style: theme.textTheme.titleMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(note.text, style: theme.textTheme.bodyLarge),
          ),
          for (final (i, passage) in note.passages.indexed)
            ListTile(
              key: ValueKey('note-passage-$i'),
              title: Text(passage.label),
              subtitle: switch (passage.start) {
                final start? => Text(
                  verseTextAt(bible, start.book, start.chapter, start.verse),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                null => null,
              },
              onTap: () {
                Navigator.of(context).pop();
                onOpen(passage);
              },
            ),
        ],
      ),
    );
  },
);
