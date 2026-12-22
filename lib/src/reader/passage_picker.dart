// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/books.dart';

/// A book and chapter chosen in the [PassagePicker], and the verse when
/// the picker asks for one.
typedef ChapterChoice = ({BibleBook book, int chapter, int? verse});

/// The verse numbers of a chapter, in order.
typedef VerseNumbers = List<int> Function(BibleBook book, int chapter);

/// A group of books that share a colour in the book grid.
enum BookGroup {
  law('Law', Color(0xFF8C6A3A)),
  history('History', Color(0xFF7C2433)),
  wisdom('Wisdom and poetry', Color(0xFF3F6B4A)),
  majorProphets('Major prophets', Color(0xFF5B4A86)),
  minorProphets('Minor prophets', Color(0xFF4A5E78)),
  gospels('Gospels and Acts', Color(0xFFB0812A)),
  paul("Paul's letters", Color(0xFF6E7A2E)),
  letters('Other letters', Color(0xFF2F6E6A)),
  revelation('Revelation', Color(0xFF9C3F2F));

  const BookGroup(this.label, this.hue);

  final String label;

  /// The colour the group's tiles are tinted with.
  final Color hue;
}

/// Which [BookGroup] a book belongs to.
BookGroup bookGroup(BibleBook book) {
  final i = book.index;
  if (i < 5) return BookGroup.law; // Genesis to Deuteronomy
  if (i < 17) return BookGroup.history; // Joshua to Esther
  if (i < 22) return BookGroup.wisdom; // Job to Song of Solomon
  if (i < 27) return BookGroup.majorProphets; // Isaiah to Daniel
  if (i < 39) return BookGroup.minorProphets; // Hosea to Malachi
  if (i < 44) return BookGroup.gospels; // Matthew to Acts
  if (i < 57) return BookGroup.paul; // Romans to Philemon
  if (i < 65) return BookGroup.letters; // Hebrews to Jude
  return BookGroup.revelation;
}

/// Book tiles whose short name isn't simply the start of the book's name.
const _shortNames = {
  'JDG': 'Judg',
  'EST': 'Esth',
  'JOB': 'Job',
  'PSA': 'Psalm',
  'PRO': 'Prov',
  'ECC': 'Eccl',
  'SNG': 'Song',
  'EZK': 'Ezek',
  'JOL': 'Joel',
  'AMO': 'Amos',
  'OBA': 'Obad',
  'JON': 'Jonah',
  'MIC': 'Micah',
  'NAM': 'Nah',
  'ZEP': 'Zeph',
  'ZEC': 'Zech',
  'MAT': 'Matt',
  'MRK': 'Mark',
  'LUK': 'Luke',
  'JHN': 'John',
  'ACT': 'Acts',
  '1TH': '1 Thes',
  '2TH': '2 Thes',
  '1TI': '1 Tim',
  '2TI': '2 Tim',
  'TIT': 'Titus',
  'PHP': 'Phil',
  '1CO': '1 Cor',
  '2CO': '2 Cor',
  'PHM': 'Phlm',
  'JAS': 'James',
  '1PE': '1 Pet',
  '2PE': '2 Pet',
  '1JN': '1 John',
  '2JN': '2 John',
  '3JN': '3 John',
  'JUD': 'Jude',
  'EXO': 'Exod',
  'DEU': 'Deut',
  'JOS': 'Josh',
  'RUT': 'Ruth',
  '1SA': '1 Sam',
  '2SA': '2 Sam',
  '1KI': '1 Kgs',
  '2KI': '2 Kgs',
  '1CH': '1 Chr',
  '2CH': '2 Chr',
  'EZR': 'Ezra',
};

/// A short name for a book tile, as Bibles print it: `Gen`, `1 Sam`, `Mark`.
String bookShortName(BibleBook book) =>
    _shortNames[book.code] ?? book.name.substring(0, 3);

/// The index in [bibleBooks] of the book in grid cell [cell] (counted
/// across rows). Across, books go left to right then down; down, they go
/// top to bottom then right. An index past the last book is an empty cell.
int bookAtCell(
  int cell, {
  required int rows,
  required int columns,
  required bool downColumns,
}) {
  if (!downColumns) return cell;
  final row = cell ~/ columns;
  final column = cell % columns;
  return column * rows + row;
}

/// Sheet that slides up over the text: a colour-grouped grid of books, then
/// a grid of chapters. Pops with a [ChapterChoice], or null if closed.
class PassagePicker extends StatefulWidget {
  const PassagePicker({
    super.key,
    this.current,
    this.verses,
    this.downColumns = false,
  });

  /// Whether books run down each column of the grid (vertical order)
  /// instead of across each row.
  final bool downColumns;

  /// The book being read, shown outlined.
  final BibleBook? current;

  /// Lists a chapter's verses so one can be picked; null stops at the
  /// chapter.
  final VerseNumbers? verses;

  /// Opens the picker and returns the choice.
  static Future<ChapterChoice?> show(
    BuildContext context, {
    BibleBook? current,
    VerseNumbers? verses,
    bool downColumns = false,
  }) => showModalBottomSheet<ChapterChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    useSafeArea: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.92,
    ),
    builder: (_) => PassagePicker(
      current: current,
      verses: verses,
      downColumns: downColumns,
    ),
  );

  @override
  State<PassagePicker> createState() => _PassagePickerState();
}

class _PassagePickerState extends State<PassagePicker> {
  BibleBook? _book;
  int? _chapter;

  void _pickBook(BibleBook book) {
    if (book.chapterCount == 1) {
      _pickChapter(book, 1);
    } else {
      setState(() => _book = book);
    }
  }

  void _pickChapter(BibleBook book, int chapter) {
    final verses = widget.verses?.call(book, chapter) ?? const [];
    if (verses.length > 1) {
      setState(() {
        _book = book;
        _chapter = chapter;
      });
    } else {
      Navigator.of(context)
          .pop<ChapterChoice>((book: book, chapter: chapter, verse: null));
    }
  }

  /// Steps back one level: verse → chapter (or book) → book.
  void _back() => setState(() {
    if (_chapter != null) {
      _chapter = null;
      if (_book!.chapterCount == 1) _book = null;
    } else {
      _book = null;
    }
  });

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final chapter = _chapter;
    final theme = Theme.of(context);
    return PopScope(
      canPop: book == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: Row(
              children: [
                if (book != null)
                  IconButton(
                    key: const ValueKey('picker-back'),
                    tooltip: 'Books',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: _back,
                  )
                else
                  const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    book == null
                        ? 'Choose a book'
                        : chapter == null
                        ? book.name
                        : '${book.name} $chapter',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                const CloseButton(),
              ],
            ),
          ),
          Flexible(
            child: book == null
                ? _bookGrid(context)
                : chapter == null
                ? _chapterGrid(context, book)
                : _verseGrid(context, book, chapter),
          ),
        ],
      ),
    );
  }

  /// Columns in the book grid; 66 books make 11 rows.
  static const int _columns = 6;
  static const double _spacing = 6;

  /// Tiles are never shorter than this; only then does the grid scroll.
  static const double _minTileHeight = 32;

  /// Tiles are never taller than this, so big screens get a compact grid.
  static const double _maxTileHeight = 52;

  Widget _bookGrid(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    const padding = EdgeInsets.fromLTRB(8, 4, 8, 12);
    final rows = (bibleBooks.length / _columns).ceil();
    return LayoutBuilder(
      builder: (context, constraints) {
        // Fit every book on screen: share the height between the rows,
        // within the smallest and largest tile size.
        final room =
            constraints.maxHeight - padding.vertical - _spacing * (rows - 1);
        final fitted = room / rows;
        final tileHeight = fitted.clamp(_minTileHeight, _maxTileHeight);
        final tileWidth =
            (constraints.maxWidth -
                padding.horizontal -
                _spacing * (_columns - 1)) /
            _columns;
        final scrolls = fitted < _minTileHeight;
        return GridView.builder(
          key: const ValueKey('book-grid'),
          shrinkWrap: true,
          physics: scrolls
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          padding: padding,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _columns,
            mainAxisSpacing: _spacing,
            crossAxisSpacing: _spacing,
            childAspectRatio: tileWidth / tileHeight,
          ),
          itemCount: rows * _columns,
          itemBuilder: (context, i) {
            final index = bookAtCell(
              i,
              rows: rows,
              columns: _columns,
              downColumns: widget.downColumns,
            );
            if (index >= bibleBooks.length) return const SizedBox.shrink();
            final b = bibleBooks[index];
            final selected = b == widget.current;
            final tint = Color.alphaBlend(
              bookGroup(b).hue.withValues(alpha: dark ? 0.30 : 0.16),
              scheme.surfaceContainerHigh,
            );
            return Tooltip(
              message: b.name,
              excludeFromSemantics: true,
              child: Material(
                key: ValueKey('book-${b.code}'),
                color: tint,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: selected
                      ? BorderSide(color: scheme.onSurface, width: 2)
                      : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _pickBook(b),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        bookShortName(b),
                        semanticsLabel: b.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: selected
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _chapterGrid(BuildContext context, BibleBook book) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = Color.alphaBlend(
      bookGroup(book).hue.withValues(alpha: dark ? 0.30 : 0.16),
      scheme.surfaceContainerHigh,
    );
    return GridView.builder(
      key: const ValueKey('chapter-grid'),
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 1.35,
      ),
      itemCount: book.chapterCount,
      itemBuilder: (context, i) => Material(
        color: tint,
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        key: ValueKey('chapter-${i + 1}'),
        child: InkWell(
          onTap: () => _pickChapter(book, i + 1),
          child: Center(child: Text('${i + 1}')),
        ),
      ),
    );
  }

  Widget _verseGrid(BuildContext context, BibleBook book, int chapter) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = Color.alphaBlend(
      bookGroup(book).hue.withValues(alpha: dark ? 0.30 : 0.16),
      scheme.surfaceContainerHigh,
    );
    final verses = widget.verses?.call(book, chapter) ?? const [];
    return GridView.builder(
      key: const ValueKey('verse-grid'),
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 1.35,
      ),
      itemCount: verses.length,
      itemBuilder: (context, i) => Material(
        key: ValueKey('verse-${verses[i]}'),
        color: tint,
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).pop<ChapterChoice>((
            book: book,
            chapter: chapter,
            verse: verses[i],
          )),
          child: Center(child: Text('${verses[i]}')),
        ),
      ),
    );
  }
}
