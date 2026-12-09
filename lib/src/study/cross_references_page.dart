// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/bible_text.dart';
import '../bible/reference.dart';
import '../search/search_page.dart' show verseTextAt;
import 'cross_references.dart';

/// How many cross references are listed before "Show all".
const int crossReferencesShownFirst = 25;

/// The cross references for one verse, most relevant first, each with the
/// start of its text in the translation being read. Tapping one opens it
/// in the reader.
class CrossReferencesPage extends StatefulWidget {
  const CrossReferencesPage({
    super.key,
    required this.verse,
    required this.bible,
    required this.onOpen,
    this.loader,
    this.popOnOpen = true,
  });

  final VerseRef verse;

  /// Whether opening a cross reference closes this page first. The study
  /// pane on tablets keeps it open beside the text.
  final bool popOnOpen;

  /// The translation the previews are shown in.
  final BibleText bible;

  /// Opens a passage in the reader.
  final ValueChanged<Passage> onOpen;

  /// Loads the cross references; null uses the bundled file.
  final CrossReferenceLoader? loader;

  @override
  State<CrossReferencesPage> createState() => _CrossReferencesPageState();
}

class _CrossReferencesPageState extends State<CrossReferencesPage> {
  late final Future<CrossReferences?> _refs =
      (widget.loader ?? loadBundledCrossReferences)();
  bool _showAll = false;

  void _open(Passage passage) {
    if (widget.popOnOpen) Navigator.of(context).pop();
    widget.onOpen(passage);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Cross references: ${widget.verse.label}')),
      body: FutureBuilder<CrossReferences?>(
        future: _refs,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _Message(
              key: ValueKey('xref-error'),
              text: 'The cross references could not be read.',
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final refs = snapshot.data;
          if (refs == null) {
            return const _Message(
              key: ValueKey('xref-missing'),
              text:
                  'Cross references are not included in this build of '
                  'the app.',
            );
          }
          return _list(context, refs);
        },
      ),
    );
  }

  Widget _list(BuildContext context, CrossReferences refs) {
    final theme = Theme.of(context);
    final passages = refs.forVerse(widget.verse);
    final shown = _showAll || passages.length <= crossReferencesShownFirst
        ? passages
        : passages.take(crossReferencesShownFirst).toList();
    final credit = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Text(
        'Cross references from OpenBible.info, CC BY 4.0. '
        'Most relevant first.',
        key: const ValueKey('xref-credit'),
        style: theme.textTheme.bodySmall,
      ),
    );
    if (passages.isEmpty) {
      return ListView(
        children: [
          const _Message(
            key: ValueKey('xref-none'),
            text: 'No cross references for this verse.',
          ),
          credit,
        ],
      );
    }
    return ListView.builder(
      key: const ValueKey('xref-list'),
      itemCount: shown.length + 2,
      itemBuilder: (context, i) {
        if (i == shown.length) {
          if (shown.length == passages.length) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton(
              key: const ValueKey('xref-show-all'),
              onPressed: () => setState(() => _showAll = true),
              child: Text('Show all ${passages.length}'),
            ),
          );
        }
        if (i == shown.length + 1) return credit;
        final passage = shown[i];
        return ListTile(
          key: ValueKey('xref-${passage.code}'),
          title: Text(passage.label),
          subtitle: Text(
            _preview(passage),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => _open(passage),
        );
      },
    );
  }

  /// The first verse's text, with "…" when the passage goes on.
  String _preview(Passage passage) {
    final start = passage.start!;
    final text = verseTextAt(
      widget.bible,
      start.book,
      start.chapter,
      start.verse,
    );
    final end = passage.end;
    return end == null || end == start ? text : '$text …';
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(child: Text(text, textAlign: TextAlign.center)),
  );
}
