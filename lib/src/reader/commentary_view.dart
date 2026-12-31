// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/books.dart';
import '../layout.dart';
import '../sword/sword_reader.dart';
import '../sword/sword_repository.dart';
import 'reader_controller.dart';

/// A commentary in a window: its notes on the chapter [controller] is at,
/// scrolled to the one about its verse.
class CommentaryView extends StatefulWidget {
  const CommentaryView({
    super.key,
    required this.controller,
    required this.store,
    required this.id,
    required this.textSize,
  });

  final ReaderController controller;
  final SwordModuleStore store;
  final String id;
  final double textSize;

  @override
  State<CommentaryView> createState() => _CommentaryViewState();
}

class _CommentaryViewState extends State<CommentaryView> {
  final GlobalKey _target = GlobalKey(debugLabel: 'commentary note');
  final ScrollController _scroll = ScrollController();
  (BibleBook, int)? _place;
  int? _verse;
  bool _loading = true;
  bool _failed = false;

  /// The chapter's notes: the verse (0 for the chapter's own) and the text.
  List<(int, String)> _notes = const [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_moved);
    _moved();
  }

  @override
  void didUpdateWidget(CommentaryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_moved);
    widget.controller.addListener(_moved);
    _moved();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_moved);
    _scroll.dispose();
    super.dispose();
  }

  void _moved() {
    final c = widget.controller;
    final place = (c.book, c.chapter);
    if (place != _place) {
      _place = place;
      _verse = c.focusStart;
      _loading = true;
      if (mounted) setState(() {});
      unawaited(_load(place));
    } else if (c.focusStart != _verse) {
      setState(() => _verse = c.focusStart);
      // No verse is the top of the chapter.
      if (_verse == null && _scroll.hasClients) _scroll.jumpTo(0);
      _scrollToNote();
    }
  }

  Future<void> _load((BibleBook, int) place) async {
    var notes = const <(int, String)>[];
    var failed = false;
    try {
      final (book, chapter) = place;
      final found = await widget.store.loadCommentaryChapter(
        widget.id,
        book,
        chapter,
      );
      notes = _ordered(found, book, chapter);
    } on Object {
      failed = true;
    }
    if (!mounted || place != _place) return;
    setState(() {
      _notes = notes;
      _failed = failed;
      _loading = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _scrollToNote();
  }

  static List<(int, String)> _ordered(
    SwordCommentary c,
    BibleBook book,
    int chapter,
  ) => [
    if (c.noteForChapter(book, chapter) case final note? when note.isNotEmpty)
      (0, note),
    ...[
      for (final MapEntry(key: ref, value: note) in c.verseNotes.entries)
        if (ref.book == book && ref.chapter == chapter && note.isNotEmpty)
          (ref.verse, note),
    ]..sort((a, b) => a.$1.compareTo(b.$1)),
  ];

  /// The note on the verse, or the last one before it, since one note often
  /// covers several verses.
  int get _current {
    final verse = _verse;
    if (verse == null) return -1;
    return _notes.lastIndexWhere((n) => n.$1 <= verse);
  }

  void _scrollToNote() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = _target.currentContext;
    if (!mounted || target == null || !target.mounted) return;
    unawaited(Scrollable.ensureVisible(target));
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    final (book, chapter) = _place!;
    if (_notes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _failed
                ? "${widget.id} couldn't be opened."
                : '${widget.id} has nothing on ${book.name} $chapter.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final current = _current;
    return SingleChildScrollView(
      key: const ValueKey('commentary-scroll'),
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: MaxWidth(
        maxWidth: readingWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (verse, note)) in _notes.indexed)
              Padding(
                key: i == current ? _target : null,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      verse == 0
                          ? '${book.name} $chapter'
                          : '${book.name} $chapter:$verse',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      note,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: widget.textSize,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
