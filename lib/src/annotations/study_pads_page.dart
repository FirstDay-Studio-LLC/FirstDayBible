// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:material_ui/material_ui.dart';

import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../bible/reference.dart';
import '../reader/compare_layout.dart' show plainVerseText;
import 'annotations.dart';
import 'study_pad.dart';
import 'verse_actions.dart' show KeepTyped, NoteDialog;

/// Most verses whose text is shown for one study pad entry. Longer ranges
/// show the first verses and then "...".
const int maxShownPadVerses = 30;

/// The text of the verses in [entry], or null when [bible] is null or has
/// none of them. Verses are joined with their numbers, as in `16 For God
/// so loved... 17 For God did not send...`.
String? padVersesText(BibleText? bible, PadVerses entry) {
  if (bible == null) return null;
  final start = entry.start;
  final end = entry.end ?? start;
  final parts = <String>[];
  var more = false;
  final single = entry.end == null;
  for (
    var b = start.book.index;
    b <= end.book.index && b < bibleBooks.length;
    b++
  ) {
    final book = bibleBooks[b];
    final firstChapter = b == start.book.index ? start.chapter : 1;
    final lastChapter = b == end.book.index ? end.chapter : book.chapterCount;
    for (var c = firstChapter; c <= lastChapter; c++) {
      for (final v in bible.verses(book, c)) {
        if (VerseRef(book, c, v.last).compareTo(start) < 0) continue;
        if (VerseRef(book, c, v.first).compareTo(end) > 0) break;
        if (parts.length >= maxShownPadVerses) {
          more = true;
          break;
        }
        final text = plainVerseText(v.text);
        parts.add(single ? text : '${v.number} $text');
      }
      if (more) break;
    }
    if (more) break;
  }
  if (parts.isEmpty) return null;
  return more ? '${parts.join(' ')} ...' : parts.join(' ');
}

/// Asks for a study pad title. Returns it, or null when cancelled.
Future<String?> askPadTitle(
  BuildContext context, {
  required String title,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _PadTitleDialog(title: title, initial: initial),
);

/// Makes a new study pad from a title the reader types. Returns it, or
/// null when cancelled or no pad could be made.
Future<StudyPad?> createPadWithDialog(
  BuildContext context,
  Annotations annotations,
) async {
  final title = await askPadTitle(context, title: 'New study pad');
  if (title == null || !context.mounted) return null;
  final pad = annotations.createPad(title);
  if (pad == null && cleanPadTitle(title).isNotEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('You have the most study pads allowed.')),
    );
  }
  return pad;
}

/// Lets the reader pick a study pad, or make a new one, and adds [ref] to
/// it. Returns the pad it was added to, or null.
Future<StudyPad?> addVerseToPadWithDialog(
  BuildContext context,
  Annotations annotations,
  VerseRef ref,
) async {
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text('Add ${ref.label} to'),
      children: [
        for (final pad in annotations.pads)
          SimpleDialogOption(
            key: ValueKey('pick-pad-${pad.id}'),
            onPressed: () => Navigator.of(context).pop(pad.id),
            child: Text(pad.title),
          ),
        SimpleDialogOption(
          key: const ValueKey('pick-pad-new'),
          onPressed: () => Navigator.of(context).pop(''),
          child: const Row(
            children: [
              Icon(Icons.add),
              SizedBox(width: 8),
              Expanded(child: Text('New study pad')),
            ],
          ),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return null;
  final pad = choice.isEmpty
      ? await createPadWithDialog(context, annotations)
      : annotations.pad(choice);
  if (pad == null || !context.mounted) return null;
  final added = annotations.addVersesToPad(pad.id, ref);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        added
            ? 'Added ${ref.label} to "${pad.title}".'
            : '"${pad.title}" is full.',
      ),
    ),
  );
  return added ? pad : null;
}

class _PadTitleDialog extends StatefulWidget {
  const _PadTitleDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_PadTitleDialog> createState() => _PadTitleDialogState();
}

class _PadTitleDialogState extends State<_PadTitleDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_text.text);

  @override
  Widget build(BuildContext context) {
    return KeepTyped(
      text: _text,
      initial: widget.initial,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.title),
        content: TextField(
          key: const ValueKey('pad-title-field'),
          controller: _text,
          autofocus: true,
          maxLength: maxPadTitleLength,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Title'),
          onSubmitted: (_) => _save(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    );
  }
}

String _entryCount(StudyPad pad) {
  final n = pad.entries.length;
  return n == 1 ? '1 entry' : '$n entries';
}

/// Lists study pads, to make, open and delete them.
class StudyPadsPage extends StatelessWidget {
  const StudyPadsPage({
    super.key,
    required this.annotations,
    required this.onOpen,
    this.bible,
  });

  final Annotations annotations;

  /// Opens a chapter in the reader.
  final ValueChanged<Passage> onOpen;

  /// Used to show verse text in a pad; null shows references only.
  final BibleText? bible;

  Future<void> _open(BuildContext context, StudyPad pad) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => StudyPadPage(
            annotations: annotations,
            padId: pad.id,
            onOpen: onOpen,
            bible: bible,
          ),
        ),
      );

  Future<void> _create(BuildContext context) async {
    final pad = await createPadWithDialog(context, annotations);
    if (pad != null && context.mounted) await _open(context, pad);
  }

  void _delete(BuildContext context, StudyPad pad) {
    final removed = annotations.deletePad(pad.id);
    if (removed == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted "${removed.title}".'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => annotations.restorePad(removed),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Study pads')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('pad-add'),
        onPressed: () => _create(context),
        icon: const Icon(Icons.add),
        label: const Text('New study pad'),
      ),
      body: ListenableBuilder(
        listenable: annotations,
        builder: (context, _) {
          final pads = annotations.pads;
          if (pads.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No study pads yet. A study pad is a page of your own '
                  'notes with the verses they are about. Make one here, '
                  'or tap a verse and choose "Add to study pad".',
                  style: theme.textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              for (final pad in pads)
                ListTile(
                  key: ValueKey('pad-${pad.id}'),
                  leading: const Icon(Icons.description_outlined),
                  title: Text(pad.title),
                  subtitle: Text(_entryCount(pad)),
                  onTap: () => _open(context, pad),
                  trailing: IconButton(
                    tooltip: 'Delete study pad',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(context, pad),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// One study pad: its entries in order. Verse entries show their text and
/// open in the reader; text entries can be edited. Entries can be moved by
/// dragging and removed.
class StudyPadPage extends StatelessWidget {
  const StudyPadPage({
    super.key,
    required this.annotations,
    required this.padId,
    required this.onOpen,
    this.bible,
  });

  final Annotations annotations;
  final String padId;
  final ValueChanged<Passage> onOpen;
  final BibleText? bible;

  Future<void> _rename(BuildContext context, StudyPad pad) async {
    final title = await askPadTitle(
      context,
      title: 'Rename study pad',
      initial: pad.title,
    );
    if (title != null) annotations.renamePad(pad.id, title);
  }

  Future<void> _addText(BuildContext context, StudyPad pad) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => NoteDialog(title: pad.title, initial: ''),
    );
    if (text == null || !context.mounted) return;
    if (!annotations.addTextToPad(pad.id, text) && text.trim().isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('This study pad is full.')));
    }
  }

  Future<void> _editText(
    BuildContext context,
    StudyPad pad,
    PadText entry,
  ) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => NoteDialog(title: pad.title, initial: entry.text),
    );
    if (text != null) annotations.setPadText(pad.id, entry.id, text);
  }

  void _openVerses(BuildContext context, PadVerses entry) {
    onOpen(entry.passage);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: annotations,
      builder: (context, _) {
        final pad = annotations.pad(padId);
        if (pad == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('This study pad was deleted.')),
          );
        }
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(
            title: Text(pad.title),
            actions: [
              IconButton(
                key: const ValueKey('pad-rename'),
                tooltip: 'Rename',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _rename(context, pad),
              ),
            ],
          ),
          floatingActionButton: pad.isFull
              ? null
              : FloatingActionButton.extended(
                  key: const ValueKey('pad-add-text'),
                  onPressed: () => _addText(context, pad),
                  icon: const Icon(Icons.notes),
                  label: const Text('Add text'),
                ),
          body: pad.entries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'This study pad is empty. Add your own text here, or '
                      'tap a verse in the reader and choose "Add to study '
                      'pad".',
                      style: theme.textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: pad.entries.length,
                  onReorderItem: (from, to) =>
                      annotations.movePadEntry(pad.id, from, to),
                  itemBuilder: (context, i) {
                    final entry = pad.entries[i];
                    return switch (entry) {
                      PadVerses() => ListTile(
                        key: ValueKey('entry-${entry.id}'),
                        leading: const Icon(Icons.menu_book_outlined),
                        title: Text(
                          entry.passage.label,
                          style: theme.textTheme.titleSmall,
                        ),
                        subtitle: switch (padVersesText(bible, entry)) {
                          final text? => Text(text),
                          null => null,
                        },
                        onTap: () => _openVerses(context, entry),
                        trailing: _RemoveButton(
                          onPressed: () =>
                              annotations.removePadEntry(pad.id, entry.id),
                        ),
                      ),
                      PadText() => ListTile(
                        key: ValueKey('entry-${entry.id}'),
                        title: Text(entry.text),
                        onTap: () => _editText(context, pad, entry),
                        trailing: _RemoveButton(
                          onPressed: () =>
                              annotations.removePadEntry(pad.id, entry.id),
                        ),
                      ),
                    };
                  },
                ),
        );
      },
    );
  }
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Remove',
    icon: const Icon(Icons.close),
    onPressed: onPressed,
  );
}
