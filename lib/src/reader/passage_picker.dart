// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/books.dart';

/// A book and chapter chosen in the [PassagePicker].
typedef ChapterChoice = ({BibleBook book, int chapter});

/// Full-screen picker: choose a book, then a chapter. Pops with a
/// [ChapterChoice], or null if cancelled.
class PassagePicker extends StatefulWidget {
  const PassagePicker({super.key, this.current});

  /// The book being read, shown selected.
  final BibleBook? current;

  /// Opens the picker and returns the choice.
  static Future<ChapterChoice?> show(
    BuildContext context, {
    BibleBook? current,
  }) => Navigator.of(context).push<ChapterChoice>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PassagePicker(current: current),
    ),
  );

  @override
  State<PassagePicker> createState() => _PassagePickerState();
}

class _PassagePickerState extends State<PassagePicker> {
  BibleBook? _book;

  void _pickBook(BibleBook book) {
    if (book.chapterCount == 1) {
      Navigator.of(context).pop<ChapterChoice>((book: book, chapter: 1));
    } else {
      setState(() => _book = book);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return PopScope(
      canPop: book == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _book = null);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: book == null
              ? const CloseButton()
              : BackButton(onPressed: () => setState(() => _book = null)),
          title: Text(book?.name ?? 'Choose a book'),
        ),
        body: book == null ? _bookList(context) : _chapterGrid(context, book),
      ),
    );
  }

  Widget _bookList(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final children = <Widget>[];
    for (final testament in Testament.values) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            testament == Testament.old ? 'Old Testament' : 'New Testament',
            style: textTheme.titleSmall?.copyWith(color: scheme.primary),
          ),
        ),
      );
      for (final b in bibleBooks.where((b) => b.testament == testament)) {
        children.add(
          ListTile(
            title: Text(b.name),
            selected: b == widget.current,
            trailing: Text('${b.chapterCount}'),
            onTap: () => _pickBook(b),
          ),
        );
      }
    }
    return ListView(children: children);
  }

  Widget _chapterGrid(BuildContext context, BibleBook book) {
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 64,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: book.chapterCount,
      itemBuilder: (context, i) => FilledButton.tonal(
        style: FilledButton.styleFrom(padding: EdgeInsets.zero),
        onPressed: () =>
            Navigator.of(context)
                .pop<ChapterChoice>((book: book, chapter: i + 1)),
        child: Text('${i + 1}'),
      ),
    );
  }
}
