// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../annotations/annotations.dart';
import '../annotations/verse_actions.dart' show NoteDialog;
import '../bible/reference.dart';
import '../sword/sword_conf.dart';
import '../sword/sword_repository.dart';

/// What the reader's study materials have on one verse: commentaries, their
/// own note, other translations, cross references and the original words.
class VerseStudySheet extends StatefulWidget {
  const VerseStudySheet({
    super.key,
    required this.verse,
    required this.annotations,
    required this.store,
    required this.onCommentary,
    required this.onCompare,
    required this.onCrossReferences,
    required this.onWords,
    this.onAskAi,
  });

  final VerseRef verse;
  final Annotations annotations;
  final SwordModuleStore? store;

  /// Opens one commentary at the verse, or with null all of them.
  final ValueChanged<String?>? onCommentary;
  final VoidCallback onCompare;
  final VoidCallback onCrossReferences;
  final VoidCallback onWords;

  /// Asks the reader's own AI; null hides it.
  final VoidCallback? onAskAi;

  /// Opens the sheet. Choosing something closes it first.
  static Future<void> show(
    BuildContext context, {
    required VerseRef verse,
    required Annotations annotations,
    required SwordModuleStore? store,
    required ValueChanged<String?>? onCommentary,
    required VoidCallback onCompare,
    required VoidCallback onCrossReferences,
    required VoidCallback onWords,
    VoidCallback? onAskAi,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: BoxConstraints(
      maxWidth: 640,
      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
    ),
    builder: (_) => VerseStudySheet(
      verse: verse,
      annotations: annotations,
      store: store,
      onCommentary: onCommentary,
      onCompare: onCompare,
      onCrossReferences: onCrossReferences,
      onWords: onWords,
      onAskAi: onAskAi,
    ),
  );

  @override
  State<VerseStudySheet> createState() => _VerseStudySheetState();
}

class _VerseStudySheetState extends State<VerseStudySheet> {
  late final List<SwordConf> _installed =
      widget.store?.installedCommentaries ?? const [];

  /// Commentaries found to say something about the verse, so far.
  final List<SwordConf> _found = [];
  late bool _searching = _installed.isNotEmpty;

  @override
  void initState() {
    super.initState();
    unawaited(_search());
  }

  Future<void> _search() async {
    final ref = widget.verse;
    for (final conf in _installed) {
      var has = false;
      try {
        final notes = await widget.store!.loadCommentaryChapter(
          conf.id,
          ref.book,
          ref.chapter,
        );
        has =
            notes.noteCovering(ref) != null ||
            notes.noteForChapter(ref.book, ref.chapter) != null;
      } on Object {
        // A damaged commentary doesn't hide the others.
      }
      if (!mounted) return;
      if (has) setState(() => _found.add(conf));
    }
    if (mounted) setState(() => _searching = false);
  }

  Future<void> _editNote() async {
    final ref = widget.verse;
    final note = await showDialog<String>(
      context: context,
      builder: (_) => NoteDialog(
        title: ref.label,
        initial: widget.annotations[ref]?.note ?? '',
      ),
    );
    if (note != null) widget.annotations.setNote(ref, note);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void choose(VoidCallback open) {
      Navigator.of(context).pop();
      open();
    }

    Widget commentary(SwordConf conf) => ListTile(
      key: ValueKey('study-commentary-${conf.id}'),
      leading: const Icon(Icons.comment_outlined),
      title: Text(conf.id),
      subtitle: Text(conf.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(conf.languageCode, style: theme.textTheme.bodySmall),
      onTap: widget.onCommentary == null
          ? null
          : () => choose(() => widget.onCommentary!(conf.id)),
    );

    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Study ${widget.verse.label}',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                const CloseButton(),
              ],
            ),
          ),
          const TabBar(
            tabs: [
              Tab(key: ValueKey('study-this-verse'), text: 'This verse'),
              Tab(key: ValueKey('study-all'), text: 'All commentaries'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                ListenableBuilder(
                  listenable: widget.annotations,
                  builder: (context, _) {
                    final note = widget.annotations[widget.verse]?.note ?? '';
                    return ListView(
                      children: [
                        for (final conf in _found) commentary(conf),
                        if (_searching)
                          const LinearProgressIndicator(
                            semanticsLabel: 'Looking in your commentaries',
                          ),
                        ListTile(
                          key: const ValueKey('study-note'),
                          leading: const Icon(Icons.sticky_note_2_outlined),
                          title: const Text('My note'),
                          subtitle: Text(
                            note.isEmpty ? 'Add a note' : note,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: _editNote,
                        ),
                        ListTile(
                          key: const ValueKey('study-compare'),
                          leading: const Icon(Icons.library_books_outlined),
                          title: const Text('Compare translations'),
                          onTap: () => choose(widget.onCompare),
                        ),
                        ListTile(
                          key: const ValueKey('study-cross-references'),
                          leading: const Icon(Icons.call_split),
                          title: const Text('Cross references'),
                          onTap: () => choose(widget.onCrossReferences),
                        ),
                        ListTile(
                          key: const ValueKey('study-words'),
                          leading: const Icon(Icons.translate),
                          title: const Text("Original words (Strong's)"),
                          onTap: () => choose(widget.onWords),
                        ),
                        if (widget.onAskAi case final ask?)
                          ListTile(
                            key: const ValueKey('study-ai'),
                            leading: const Icon(Icons.auto_awesome),
                            title: const Text('Ask my AI'),
                            onTap: () => choose(ask),
                          ),
                      ],
                    );
                  },
                ),
                ListView(
                  children: [
                    for (final conf in _installed) commentary(conf),
                    if (_installed.isEmpty && widget.onCommentary != null)
                      ListTile(
                        key: const ValueKey('study-get-commentaries'),
                        leading: const Icon(Icons.download_outlined),
                        title: const Text('No commentaries installed yet'),
                        subtitle: const Text('See how to add some'),
                        onTap: () => choose(() => widget.onCommentary!(null)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
