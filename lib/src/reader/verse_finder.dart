// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../bible/reference.dart';
import 'reader_controller.dart';

/// Text that belongs to a verse, so the verse at the top of the screen can be
/// found.
class VerseSpan extends TextSpan {
  const VerseSpan(this.verse, {super.children});

  final VerseRef verse;
}

/// Lets [controller] ask which verse of the text in [child] is on screen
/// ([ReaderController.currentVerse]). The text is only searched when asked.
class VerseFinder extends StatefulWidget {
  const VerseFinder({super.key, required this.controller, required this.child});

  final ReaderController controller;
  final Widget child;

  @override
  State<VerseFinder> createState() => _VerseFinderState();
}

class _VerseFinderState extends State<VerseFinder> {
  @override
  void initState() {
    super.initState();
    widget.controller.verseFinder = _visibleVerses;
  }

  @override
  void didUpdateWidget(VerseFinder oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.controller.verseFinder = _visibleVerses;
  }

  @override
  void dispose() {
    if (widget.controller.verseFinder == _visibleVerses) {
      widget.controller.verseFinder = null;
    }
    super.dispose();
  }

  /// Every verse with text on screen, from the top down.
  List<VerseRef> _visibleVerses() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return const [];
    final view = box.localToGlobal(Offset.zero) & box.size;
    final found = <(double, List<VerseRef>)>[];
    void visit(RenderObject object) {
      if (object is RenderParagraph && object.hasSize) {
        final area = object.localToGlobal(Offset.zero) & object.size;
        // A sliver of a line at the top doesn't count as being read.
        if (area.bottom > view.top + 8 && area.top < view.bottom) {
          final top = (view.top + 8 - area.top).clamp(0.0, area.height);
          final bottom = (view.bottom - area.top).clamp(0.0, area.height);
          final first = object.getPositionForOffset(Offset(0, top)).offset;
          final last = object
              .getPositionForOffset(Offset(area.width, bottom))
              .offset;
          final verses = <VerseRef>[];
          _collect(object.text, 0, first, last, verses);
          if (verses.isNotEmpty) found.add((area.top, verses));
        }
        return;
      }
      object.visitChildren(visit);
    }

    visit(box);
    found.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, verses) in found) ...verses];
  }

  /// Adds the verses with text from [first] to [last] to [out]. Returns where
  /// [span], which starts at [start], ends.
  int _collect(
    InlineSpan span,
    int start,
    int first,
    int last,
    List<VerseRef> out,
  ) {
    if (span is! TextSpan) return start + 1;
    var at = start + (span.text?.length ?? 0);
    for (final child in span.children ?? const <InlineSpan>[]) {
      at = _collect(child, at, first, last, out);
    }
    if (span is VerseSpan && at > first && start <= last) out.add(span.verse);
    return at;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
