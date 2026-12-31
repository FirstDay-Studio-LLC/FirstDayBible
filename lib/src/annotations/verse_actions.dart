// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:material_ui/material_ui.dart';

import '../bible/reference.dart';
import 'annotations.dart';
import 'labels_page.dart';
import 'study_pads_page.dart';
import 'verse_mark.dart';

/// The sheet shown when a verse is tapped: bookmark, highlight color,
/// note and labels. Changes are saved as they are made.
class VerseActionsSheet extends StatelessWidget {
  const VerseActionsSheet({
    super.key,
    required this.ref,
    required this.annotations,
    this.onCopy,
    this.onSelectMore,
    this.onReadAloud,
    this.onMemorize,
    this.onShare,
    this.onCrossReferences,
    this.onCommentaries,
    this.onCompare,
    this.onAskAi,
    this.onWords,
    this.word,
    this.onWord,
    this.reader,
    this.isJumpMarked,
    this.onClearJumpMark,
  });

  final VerseRef ref;
  final Annotations annotations;

  /// Copies the verse text to the clipboard; hidden when null.
  final VoidCallback? onCopy;

  /// Starts picking more verses with this one; hidden when null.
  final VoidCallback? onSelectMore;

  /// Starts reading aloud from [ref]; the item is hidden when null.
  final VoidCallback? onReadAloud;

  /// Opens memorizing practice for [ref]; the item is hidden when null.
  final VoidCallback? onMemorize;

  /// Opens the share-as-image screen for [ref]; hidden when null.
  final VoidCallback? onShare;

  /// Opens the cross references for [ref]; hidden when null.
  final VoidCallback? onCrossReferences;

  /// Opens installed commentaries for [ref]; hidden when null.
  final VoidCallback? onCommentaries;

  /// Opens the verse in every translation; hidden when null.
  final VoidCallback? onCompare;

  /// Asks the reader's own AI about the verse; hidden when null.
  final VoidCallback? onAskAi;

  /// Opens the verse's words with their Strong's numbers; hidden when null.
  final VoidCallback? onWords;

  /// The word that was tapped to open the sheet, or null.
  final String? word;

  /// Opens the Hebrew or Greek behind [word]; hidden when null.
  final VoidCallback? onWord;

  /// Tells the sheet when [isJumpMarked] may have changed, or null.
  final Listenable? reader;

  /// Whether [ref] is marked because the reader jumped to it, such as from
  /// a search result, a bookmark or a link. That mark is not saved.
  final bool Function()? isJumpMarked;

  /// Removes the jump mark; "No highlight" calls it when [isJumpMarked].
  final VoidCallback? onClearJumpMark;

  /// Opens the sheet for [ref].
  static Future<void> show(
    BuildContext context, {
    required VerseRef ref,
    required Annotations annotations,
    VoidCallback? onCopy,
    VoidCallback? onSelectMore,
    VoidCallback? onReadAloud,
    VoidCallback? onMemorize,
    VoidCallback? onShare,
    VoidCallback? onCrossReferences,
    VoidCallback? onCommentaries,
    VoidCallback? onCompare,
    VoidCallback? onAskAi,
    VoidCallback? onWords,
    String? word,
    VoidCallback? onWord,
    Listenable? reader,
    bool Function()? isJumpMarked,
    VoidCallback? onClearJumpMark,
  }) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => VerseActionsSheet(
      ref: ref,
      annotations: annotations,
      onCopy: onCopy,
      onSelectMore: onSelectMore,
      onReadAloud: onReadAloud,
      onMemorize: onMemorize,
      onShare: onShare,
      onCrossReferences: onCrossReferences,
      onCommentaries: onCommentaries,
      onCompare: onCompare,
      onAskAi: onAskAi,
      onWords: onWords,
      word: word,
      onWord: onWord,
      reader: reader,
      isJumpMarked: isJumpMarked,
      onClearJumpMark: onClearJumpMark,
    ),
  );

  Future<void> _editNote(BuildContext context, String current) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => NoteDialog(title: ref.label, initial: current),
    );
    if (note != null) annotations.setNote(ref, note);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reader = this.reader;
    return ListenableBuilder(
      listenable: reader == null
          ? annotations
          : Listenable.merge([annotations, reader]),
      builder: (context, _) {
        final mark = annotations[ref];
        final saved = mark?.highlight != null;
        final jumpMarked =
            onClearJumpMark != null && (isJumpMarked?.call() ?? false);
        final bookmarked = mark?.bookmarked ?? false;
        final note = mark?.note ?? '';
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          ref.label,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      if (onCopy case final copy?)
                        TextButton.icon(
                          key: const ValueKey('copy-verse'),
                          style: TextButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.copy_outlined, size: 18),
                          label: const Text('Copy'),
                          onPressed: () {
                            Navigator.of(context).pop();
                            copy();
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  key: const ValueKey('bookmark-toggle'),
                  leading: Icon(
                    bookmarked ? Icons.bookmark : Icons.bookmark_border,
                  ),
                  title: Text(bookmarked ? 'Remove bookmark' : 'Bookmark'),
                  onTap: () =>
                      annotations.setBookmarked(ref, bookmarked: !bookmarked),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                  child: Text('Highlight', style: theme.textTheme.titleSmall),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 4,
                    children: [
                      for (final color in HighlightColor.values)
                        _ColorButton(
                          color: color,
                          selected: mark?.highlight == color,
                          onTap: () => annotations.setHighlight(
                            ref,
                            mark?.highlight == color ? null : color,
                          ),
                        ),
                      IconButton(
                        key: const ValueKey('highlight-none'),
                        tooltip: 'No highlight',
                        // Also removes the mark left by jumping to the
                        // verse, which looks like a highlight.
                        onPressed: !saved && !jumpMarked
                            ? null
                            : () {
                                if (saved) annotations.setHighlight(ref, null);
                                if (jumpMarked) onClearJumpMark?.call();
                              },
                        icon: const Icon(Icons.format_color_reset_outlined),
                      ),
                    ],
                  ),
                ),
                ListTile(
                  key: const ValueKey('note-edit'),
                  leading: const Icon(Icons.sticky_note_2_outlined),
                  title: Text(note.isEmpty ? 'Add a note' : 'Note'),
                  subtitle: note.isEmpty
                      ? null
                      : Text(
                          note,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                  onTap: () => _editNote(context, note),
                ),
                if (onSelectMore case final selectMore?)
                  ListTile(
                    key: const ValueKey('select-verses'),
                    leading: const Icon(Icons.checklist),
                    title: const Text('Select more verses'),
                    subtitle: const Text(
                      'Copy, highlight or bookmark together',
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      selectMore();
                    },
                  ),
                if ((word, onWord) case (final w?, final open?))
                  ListTile(
                    key: const ValueKey('verse-word'),
                    leading: const Icon(Icons.translate),
                    title: Text('Original word for "${plainWord(w)}"'),
                    onTap: () {
                      Navigator.of(context).pop();
                      open();
                    },
                  ),
                if (onCrossReferences != null ||
                    onCommentaries != null ||
                    onCompare != null ||
                    onAskAi != null ||
                    onWords != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                    child: Text('Study', style: theme.textTheme.titleSmall),
                  ),
                if (onCrossReferences case final crossReferences?)
                  ListTile(
                    key: const ValueKey('cross-references'),
                    leading: const Icon(Icons.call_split),
                    title: const Text('Cross references'),
                    onTap: () {
                      Navigator.of(context).pop();
                      crossReferences();
                    },
                  ),
                if (onCommentaries case final commentaries?)
                  ListTile(
                    key: const ValueKey('verse-commentaries'),
                    leading: const Icon(Icons.comment_outlined),
                    title: const Text('Commentaries'),
                    onTap: () {
                      Navigator.of(context).pop();
                      commentaries();
                    },
                  ),
                if (onCompare case final compare?)
                  ListTile(
                    key: const ValueKey('verse-compare'),
                    leading: const Icon(Icons.library_books_outlined),
                    title: const Text('Compare translations'),
                    onTap: () {
                      Navigator.of(context).pop();
                      compare();
                    },
                  ),
                if (onWords case final words?)
                  ListTile(
                    key: const ValueKey('verse-words'),
                    leading: const Icon(Icons.translate),
                    title: const Text("Original words (Strong's)"),
                    onTap: () {
                      Navigator.of(context).pop();
                      words();
                    },
                  ),
                if (onAskAi case final ask?)
                  ListTile(
                    key: const ValueKey('verse-ai'),
                    leading: const Icon(Icons.auto_awesome),
                    title: const Text('Ask my AI'),
                    onTap: () {
                      Navigator.of(context).pop();
                      ask();
                    },
                  ),
                if (onReadAloud != null ||
                    onMemorize != null ||
                    onShare != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                    child: Text('More', style: theme.textTheme.titleSmall),
                  ),
                if (onShare case final share?)
                  ListTile(
                    key: const ValueKey('share-verse'),
                    leading: const Icon(Icons.share_outlined),
                    title: const Text('Share as image'),
                    onTap: () {
                      Navigator.of(context).pop();
                      share();
                    },
                  ),
                if (onReadAloud case final readAloud?)
                  ListTile(
                    key: const ValueKey('read-aloud-from-here'),
                    leading: const Icon(Icons.volume_up_outlined),
                    title: const Text('Read aloud from here'),
                    onTap: () {
                      Navigator.of(context).pop();
                      readAloud();
                    },
                  ),
                if (onMemorize case final memorize?)
                  ListTile(
                    key: const ValueKey('memorize-verse'),
                    leading: const Icon(Icons.psychology_outlined),
                    title: const Text('Memorize this verse'),
                    onTap: () {
                      Navigator.of(context).pop();
                      memorize();
                    },
                  ),
                ListTile(
                  key: const ValueKey('pad-add-verse'),
                  leading: const Icon(Icons.post_add),
                  title: const Text('Add to study pad'),
                  onTap: () =>
                      addVerseToPadWithDialog(context, annotations, ref),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                  child: Text('Labels', style: theme.textTheme.titleSmall),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final label in annotations.labels)
                        FilterChip(
                          key: ValueKey('label-chip-${label.id}'),
                          label: Text(label.name),
                          selected: mark?.labels.contains(label.id) ?? false,
                          onSelected: (on) =>
                              annotations.setLabel(ref, label.id, on: on),
                        ),
                      ActionChip(
                        key: const ValueKey('label-new'),
                        avatar: const Icon(Icons.add),
                        label: const Text('New label'),
                        onPressed: () async {
                          final label = await createLabelWithDialog(
                            context,
                            annotations,
                          );
                          if (label != null) {
                            annotations.setLabel(ref, label.id, on: true);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ColorButton extends StatelessWidget {
  const _ColorButton({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final HighlightColor color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: ValueKey('highlight-${color.name}'),
      tooltip: color.label,
      isSelected: selected,
      onPressed: onTap,
      icon: Icon(Icons.circle, color: color.color, size: 32),
      selectedIcon: Icon(Icons.check_circle, color: color.color, size: 32),
    );
  }
}

/// Asks before a tap beside the dialog [child], or the back button, throws
/// away what was typed in [text]. Its own buttons close it straight away.
class KeepTyped extends StatelessWidget {
  const KeepTyped({
    super.key,
    required this.text,
    required this.initial,
    required this.child,
  });

  final TextEditingController text;

  /// What [text] held when the dialog opened.
  final String initial;
  final Widget child;

  Future<void> _ask(BuildContext context) async {
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Leave without saving?'),
        content: const Text('What you typed will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text("Don't save"),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep editing'),
          ),
        ],
      ),
    );
    if ((leave ?? false) && (route?.isCurrent ?? false)) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: text,
    builder: (context, child) => PopScope<Object?>(
      canPop: text.text == initial,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_ask(context));
      },
      child: child!,
    ),
    child: child,
  );
}

/// A dialog to write or change a note. Returns the new text, or null when
/// cancelled.
class NoteDialog extends StatefulWidget {
  const NoteDialog({super.key, required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<NoteDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeepTyped(
      text: _text,
      initial: widget.initial,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.title),
        content: TextField(
          key: const ValueKey('note-field'),
          controller: _text,
          autofocus: true,
          minLines: 3,
          maxLines: 10,
          maxLength: maxNoteLength,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          buildCounter: (
            _, {
            required currentLength,
            required isFocused,
            maxLength,
          }) => null,
          decoration: const InputDecoration(
            hintText: 'Write a note',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          if (widget.initial.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(context).pop(''),
              child: const Text('Delete'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_text.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

/// [word] without the punctuation around it, such as `God` for `God,`.
String plainWord(String word) => word.trim().replaceAll(
  RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true),
  '',
);
