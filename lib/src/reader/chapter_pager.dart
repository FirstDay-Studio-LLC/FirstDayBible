// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

/// How far past the top or end of a chapter the reader has to pull before
/// the previous or next chapter opens.
const double chapterPullDistance = 80;

/// How fast a sideways swipe has to be to change chapter, in logical
/// pixels per second.
const double chapterSwipeSpeed = 350;

/// Wraps a chapter view so the reader can move between chapters without
/// the buttons at the end:
///
/// * pulling past the end of a chapter opens the next one, and pulling
///   past the top opens the previous one (at its end), crossing into the
///   next or previous book;
/// * when [swipe] is on, swiping left opens the next chapter and swiping
///   right the previous one.
class ChapterPager extends StatefulWidget {
  const ChapterPager({
    super.key,
    required this.child,
    this.onPrevious,
    this.onSwipePrevious,
    this.onNext,
    this.swipe = true,
    this.pull = true,
  });

  final Widget child;

  /// Opens the previous chapter at its end when pulled past the top; null at
  /// Genesis 1.
  final VoidCallback? onPrevious;

  /// Opens the previous chapter when swiped right; falls back to [onPrevious].
  final VoidCallback? onSwipePrevious;

  /// Opens the next chapter; null at Revelation 22.
  final VoidCallback? onNext;

  /// Whether a sideways swipe changes chapter.
  final bool swipe;

  /// Whether pulling past the top or end changes chapter; off where the
  /// text already scrolls on into the next chapter.
  final bool pull;

  @override
  State<ChapterPager> createState() => _ChapterPagerState();
}

class _ChapterPagerState extends State<ChapterPager> {
  /// How far the current drag has pulled past the top (negative) or the
  /// end (positive) where the list doesn't bounce.
  double _pulled = 0;

  /// Whether the current drag already changed chapter.
  bool _done = false;

  void _go(VoidCallback? action) {
    if (_done || action == null) return;
    _done = true;
    action();
  }

  bool _onScroll(ScrollNotification n) {
    if (!widget.pull) return false;
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    switch (n) {
      case ScrollStartNotification():
        _pulled = 0;
        _done = false;
      // Lists that stop at the ends (Android) report the pull here.
      case OverscrollNotification(:final overscroll, dragDetails: _?):
        _pulled += overscroll;
        if (_pulled <= -chapterPullDistance) _go(widget.onPrevious);
        if (_pulled >= chapterPullDistance) _go(widget.onNext);
      // Lists that bounce (iOS) scroll past their ends. Only a drag by the
      // reader counts, not the bounce back.
      case ScrollUpdateNotification(:final metrics, dragDetails: _?):
        if (metrics.pixels <= metrics.minScrollExtent - chapterPullDistance) {
          _go(widget.onPrevious);
        }
        if (metrics.pixels >= metrics.maxScrollExtent + chapterPullDistance) {
          _go(widget.onNext);
        }
      default:
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    Widget child = NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: widget.child,
    );
    if (widget.swipe) {
      child = GestureDetector(
        key: const ValueKey('chapter-swipe'),
        onHorizontalDragEnd: (details) {
          final speed = details.primaryVelocity ?? 0;
          if (speed <= -chapterSwipeSpeed) widget.onNext?.call();
          if (speed >= chapterSwipeSpeed) {
            (widget.onSwipePrevious ?? widget.onPrevious)?.call();
          }
        },
        child: child,
      );
    }
    return child;
  }
}
