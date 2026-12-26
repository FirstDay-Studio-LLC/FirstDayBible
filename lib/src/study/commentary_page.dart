// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../backup/kjv_ordinals.dart' show verseRefToKjvOrdinal;
import '../bible/books.dart';
import '../bible/reference.dart';
import '../sword/sword_reader.dart';
import '../sword/sword_repository.dart';

/// Displays commentary entries from installed SWORD commentary modules for a
/// single verse (and optional chapter introduction).
class CommentaryPage extends StatefulWidget {
  const CommentaryPage({
    super.key,
    required this.swordStore,
    this.initialVerse,
    this.only,
    this.onOpenDownloads,
  });

  final SwordModuleStore swordStore;
  final VerseRef? initialVerse;

  /// The id of the one commentary to show; null shows them all.
  final String? only;
  final VoidCallback? onOpenDownloads;

  @override
  State<CommentaryPage> createState() => _CommentaryPageState();
}

class _CommentaryPageState extends State<CommentaryPage> {
  static final VerseRef _defaultVerse = VerseRef(bibleBooks.first, 1, 1);

  late VerseRef _verse = widget.initialVerse ?? _defaultVerse;
  late Future<List<SwordCommentary>> _future = _loadAll();

  @override
  void initState() {
    super.initState();
    widget.swordStore.addListener(_reload);
  }

  @override
  void dispose() {
    widget.swordStore.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = _loadAll();
    });
  }

  Future<List<SwordCommentary>> _loadAll() async {
    final configs = widget.swordStore.installedCommentaries;
    final out = <SwordCommentary>[];
    final failed = <String>[];
    for (final conf in configs) {
      if (widget.only != null && widget.only != conf.id) continue;
      try {
        out.add(
          await widget.swordStore.loadCommentaryChapter(
            conf.id,
            _verse.book,
            _verse.chapter,
          ),
        );
      } on Object {
        // A damaged commentary doesn't block the others.
        failed.add(conf.title);
      }
    }
    _unread = failed;
    return out;
  }

  /// Commentaries that couldn't be opened.
  List<String> _unread = const [];

  String get _unreadMessage =>
      '${_unread.join(', ')} could not be opened. Uninstall it and download '
      'it again.';

  bool get _hasNextVerse =>
      verseRefToKjvOrdinal(
        VerseRef(_verse.book, _verse.chapter, _verse.verse + 1),
      ) !=
      null;

  void _stepVerse(int delta) {
    final next = _verse.verse + delta;
    if (next < 1 || (delta > 0 && !_hasNextVerse)) return;
    if (next == _verse.verse) return;
    setState(() => _verse = VerseRef(_verse.book, _verse.chapter, next));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('Commentaries · ${_verse.label}'),
        actions: [
          IconButton(
            key: const ValueKey('commentary-prev-verse'),
            tooltip: 'Previous verse',
            icon: const Icon(Icons.chevron_left),
            onPressed: _verse.verse > 1 ? () => _stepVerse(-1) : null,
          ),
          IconButton(
            key: const ValueKey('commentary-next-verse'),
            tooltip: 'Next verse',
            icon: const Icon(Icons.chevron_right),
            onPressed: _hasNextVerse ? () => _stepVerse(1) : null,
          ),
        ],
      ),
      body: FutureBuilder<List<SwordCommentary>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final commentaries = snapshot.data ?? const <SwordCommentary>[];
          if (commentaries.isEmpty && _unread.isNotEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_unreadMessage, textAlign: TextAlign.center),
              ),
            );
          }
          if (commentaries.isEmpty) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.comment_outlined,
                      size: 48,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No commentaries installed yet.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Download openly licensed SWORD commentaries in '
                      'Manage Modules or import a modules backup in '
                      'Backup and restore.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (widget.onOpenDownloads case final openDownloads?) ...[
                      const SizedBox(height: 16),
                      FilledButton.tonalIcon(
                        key: const ValueKey('commentary-open-downloads'),
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('Browse commentaries'),
                        onPressed: () {
                          Navigator.of(context).pop();
                          openDownloads();
                        },
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          final entries = <({SwordCommentary module, String body})>[];
          for (final mod in commentaries) {
            final verseNote = mod.noteCovering(_verse);
            final chNote = mod.noteForChapter(_verse.book, _verse.chapter);
            final parts = <String>[
              if (chNote != null && chNote.isNotEmpty)
                'Chapter ${_verse.chapter}: $chNote',
              if (verseNote != null)
                verseNote.verse == _verse.verse
                    ? verseNote.note
                    : 'From verse ${verseNote.verse}: ${verseNote.note}',
            ];
            if (parts.isNotEmpty) {
              entries.add((module: mod, body: parts.join('\n\n')));
            }
          }

          if (entries.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'None of your installed commentaries have notes for '
                  '${_verse.label}.'
                  '${_unread.isEmpty ? '' : '\n\n$_unreadMessage'}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_unread.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(_unreadMessage),
                ),
              for (final item in entries)
                Card.outlined(
                  key: ValueKey('commentary-${item.module.id}'),
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.module.title,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.module.id} · ${item.module.licence}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Divider(height: 20),
                        SelectableText(
                          item.body,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
