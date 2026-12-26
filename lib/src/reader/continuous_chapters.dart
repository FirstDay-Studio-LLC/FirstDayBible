// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/books.dart';
import '../layout.dart';
import 'reader_page.dart' show ClearMarkOnEmptyTap;

/// A chapter: its book and number.
typedef ChapterRef = (BibleBook, int);

/// Every chapter of the Bible in order.
final List<ChapterRef> allChapters = [
  for (final book in bibleBooks)
    for (var c = 1; c <= book.chapterCount; c++) (book, c),
];

/// How far below the top of the text a chapter has to reach to count as
/// the one being read.
const double visibleChapterProbe = 8;

/// The Bible text as one long scroll: the chapter [anchor] opens at the
/// top, and the reader can scroll up into the chapters before it and down
/// into the ones after it, across books, without stopping at the end of a
/// chapter. Chapters are built only as they come near the screen.
///
/// [onVisible] is called with the chapter at the top of the screen each
/// time that changes, so the title and saved place can follow.
class ContinuousChapters extends StatefulWidget {
  const ContinuousChapters({
    super.key,
    required this.anchor,
    required this.hasText,
    required this.buildChapter,
    required this.footer,
    this.margin = 20,
    this.onVisible,
    this.onClearFocus,
  });

  /// The chapter shown at the top when the view opens.
  final ChapterRef anchor;

  /// Whether a chapter has any text; chapters without (such as the Old
  /// Testament in a New Testament module) are left out.
  final bool Function(BibleBook book, int chapter) hasText;

  /// Builds a chapter's text, without its own scrolling.
  final Widget Function(BibleBook book, int chapter) buildChapter;

  /// Small text at the very end, such as the translation's name.
  final String footer;

  /// Empty space on each side of the text.
  final double margin;

  final ValueChanged<ChapterRef>? onVisible;

  /// Called when the reader taps space that holds no verse.
  final VoidCallback? onClearFocus;

  @override
  State<ContinuousChapters> createState() => _ContinuousChaptersState();
}

class _ContinuousChaptersState extends State<ContinuousChapters> {
  final Key _center = UniqueKey();
  final Map<int, GlobalKey> _keys = {};
  late List<ChapterRef> _chapters;
  late int _anchor;
  late int _visible;

  @override
  void initState() {
    super.initState();
    final (book, chapter) = widget.anchor;
    _chapters = [
      for (final c in allChapters)
        if (c == widget.anchor || widget.hasText(c.$1, c.$2)) c,
    ];
    _anchor = _chapters.indexWhere((c) => c.$1 == book && c.$2 == chapter);
    if (_anchor < 0) _anchor = 0;
    _visible = _anchor;
  }

  /// Works out which chapter is at the top of the text.
  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n is! ScrollUpdateNotification && n is! ScrollEndNotification) {
      return false;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    for (final MapEntry(key: index, value: key) in _keys.entries) {
      final child = key.currentContext?.findRenderObject();
      if (child is! RenderBox || !child.attached || !child.hasSize) continue;
      final y = child.localToGlobal(Offset.zero).dy - top;
      if (y <= visibleChapterProbe &&
          y + child.size.height > visibleChapterProbe) {
        // Also when scrolling stops: a tap on a verse further down may have
        // moved the title on to its chapter.
        if (index != _visible || n is ScrollEndNotification) {
          _visible = index;
          widget.onVisible?.call(_chapters[index]);
        }
        break;
      }
    }
    return false;
  }

  Widget _slot(int index) {
    final (book, chapter) = _chapters[index];
    return KeyedSubtree(
      key: _keys[index] ??= GlobalKey(debugLabel: '${book.code} $chapter'),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: widget.margin),
        child: MaxWidth(
          maxWidth: readingWidth,
          child: widget.buildChapter(book, chapter),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ClearMarkOnEmptyTap(
        onClear: widget.onClearFocus,
        child: CustomScrollView(
          key: const ValueKey('chapter-scroll'),
          center: _center,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverList.builder(
              itemCount: _anchor,
              itemBuilder: (context, i) => _slot(_anchor - 1 - i),
            ),
            SliverPadding(
              key: _center,
              padding: const EdgeInsets.only(top: 4),
              sliver: SliverList.builder(
                itemCount: _chapters.length - _anchor,
                itemBuilder: (context, i) => _slot(_anchor + i),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                child: Text(
                  widget.footer,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The heading above a chapter in the continuous scroll: the book's name
/// where a book starts, and the chapter number.
class ChapterHeading extends StatelessWidget {
  const ChapterHeading({super.key, required this.book, required this.chapter});

  final BibleBook book;
  final int chapter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Semantics(
      header: true,
      label: '${book.name} chapter $chapter',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (chapter == 1)
              Text(
                book.name,
                style: theme.textTheme.headlineSmall?.copyWith(color: color),
              ),
            if (book.chapterCount > 1)
              Text(
                'Chapter $chapter',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
