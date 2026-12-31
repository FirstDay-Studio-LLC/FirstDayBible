// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/bible_text.dart';
import '../bible/reference.dart';
import '../reader/compare_layout.dart' show plainVerseText;
import 'annotations.dart';
import 'label.dart';
import 'labels_page.dart';
import 'verse_mark.dart';

/// Which marks [MarksPage] lists.
enum MarksFilter {
  all('All'),
  bookmarks('Bookmarks'),
  highlights('Highlights'),
  notes('Notes');

  const MarksFilter(this.label);

  final String label;

  bool matches(VerseMark m) => switch (this) {
    all => true,
    bookmarks => m.bookmarked,
    highlights => m.highlight != null,
    notes => m.hasNote,
  };
}

/// Lists bookmarks, highlights and notes in Bible order. Tapping one opens
/// its chapter.
class MarksPage extends StatefulWidget {
  const MarksPage({
    super.key,
    required this.annotations,
    required this.onOpen,
    this.bible,
  });

  final Annotations annotations;

  /// Opens a chapter in the reader.
  final ValueChanged<Passage> onOpen;

  /// Used to show each verse's text; null shows references only.
  final BibleText? bible;

  @override
  State<MarksPage> createState() => _MarksPageState();
}

class _MarksPageState extends State<MarksPage> {
  MarksFilter _filter = MarksFilter.all;

  /// When set, only verses with this label are listed.
  String? _labelId;

  bool _matches(VerseMark m) =>
      _filter.matches(m) && (_labelId == null || m.labels.contains(_labelId));

  Future<void> _manageLabels() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LabelsPage(annotations: widget.annotations),
    ),
  );

  String? _verseText(VerseMark m) {
    final bible = widget.bible;
    if (bible == null) return null;
    for (final v in bible.verses(m.ref.book, m.ref.chapter)) {
      if (v.first <= m.ref.verse && m.ref.verse <= v.last) {
        return plainVerseText(v.text);
      }
    }
    return null;
  }

  String _labelNames(VerseMark m) =>
      (m.labels.map(widget.annotations.label).nonNulls.toList()
            ..sort(compareLabels))
          .map((l) => l.name)
          .join(', ');

  void _delete(VerseMark mark) {
    widget.annotations.remove(mark.ref);
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Removed ${mark.ref.label}'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => widget.annotations.restore(mark),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bookmarks and notes'),
        actions: [
          IconButton(
            key: const ValueKey('labels-manage'),
            tooltip: 'Labels',
            icon: const Icon(Icons.label_outline),
            onPressed: _manageLabels,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.annotations,
        builder: (context, _) {
          final labels = widget.annotations.labels;
          if (_labelId != null && widget.annotations.label(_labelId!) == null) {
            _labelId = null; // The label was deleted.
          }
          final marks = widget.annotations.all.where(_matches).toList();
          return Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    for (final f in MarksFilter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(f.label),
                          selected: f == _filter,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ),
                    for (final l in labels)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          key: ValueKey('label-filter-${l.id}'),
                          avatar: const Icon(Icons.label_outline),
                          label: Text(l.name),
                          selected: l.id == _labelId,
                          onSelected: (on) =>
                              setState(() => _labelId = on ? l.id : null),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: marks.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Nothing here yet. Tap a verse while reading to '
                            'bookmark it, highlight it or add a note.',
                            style: theme.textTheme.bodyLarge,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: marks.length,
                        itemBuilder: (context, i) {
                          final m = marks[i];
                          final text = _verseText(m);
                          return ListTile(
                            leading: Icon(
                              m.bookmarked
                                  ? Icons.bookmark
                                  : m.hasNote
                                  ? Icons.sticky_note_2_outlined
                                  : m.highlight != null
                                  ? Icons.circle
                                  : Icons.label_outline,
                              color: m.highlight?.color,
                            ),
                            title: Text(m.ref.label),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (text != null)
                                  Text(
                                    text,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                if (m.labels.isNotEmpty)
                                  Text(
                                    _labelNames(m),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium,
                                  ),
                                if (m.hasNote)
                                  Text(
                                    m.note,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontStyle: FontStyle.italic,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                              ],
                            ),
                            trailing: IconButton(
                              tooltip: 'Remove',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(m),
                            ),
                            onTap: () {
                              widget.onOpen(Passage.verses(m.ref));
                              Navigator.of(context).pop();
                            },
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
