// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../annotations/annotations.dart';
import '../annotations/verse_actions.dart';
import '../annotations/verse_mark.dart';

import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../bible/bundled_bibles.dart';
import '../bible/reference.dart';
import '../search/search_page.dart';
import '../settings/app_settings.dart';
import '../share/share_page.dart';
import '../study/cross_references.dart' show CrossReferenceLoader;
import '../study/cross_references_page.dart';
import '../study/interlinear.dart' show InterlinearLoader;
import 'chapter_layout.dart';
import 'compare_layout.dart';
import 'passage_picker.dart';
import 'read_aloud.dart';
import 'reader_controller.dart';

/// The Read section: one chapter of one translation, with a book and
/// chapter picker, a translation menu and previous/next chapter buttons.
class ReaderPage extends StatelessWidget {
  const ReaderPage({
    super.key,
    required this.controller,
    required this.settings,
    required this.annotations,
    required this.readAloud,
    this.onMemorize,
    this.onOriginal,
    this.interlinearLoader,
    this.crossReferenceLoader,
  });

  /// Loads the cross references; null uses the bundled file.
  final CrossReferenceLoader? crossReferenceLoader;

  /// Loads the interlinears for a search by Strong's number; null uses the
  /// bundled files.
  final InterlinearLoader? interlinearLoader;

  final ReaderController controller;

  /// Reads the chapter aloud and marks the verse being read.
  final ReadAloud readAloud;

  /// Opens memorizing practice for a verse; null hides the choice.
  final ValueChanged<VerseRef>? onMemorize;

  /// Opens a chapter in Hebrew (Old Testament) or Greek (New Testament);
  /// null hides the button.
  final void Function(BibleBook book, int chapter)? onOriginal;

  /// Bookmarks, highlights and notes shown on the text.
  final Annotations annotations;

  /// Supplies the Bible text size.
  final AppSettings settings;

  Future<void> _pickPassage(BuildContext context) async {
    final choice = await PassagePicker.show(context, current: controller.book);
    if (choice != null) controller.goTo(choice.book, choice.chapter);
  }

  Future<void> _openSearch(BuildContext context) async {
    final bible = controller.text;
    if (bible == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchPage(
          bible: bible,
          currentBook: controller.book,
          onOpen: controller.openPassage,
          interlinearLoader: interlinearLoader,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        settings,
        annotations,
        readAloud,
      ]),
      builder: (context, _) {
        final title = '${controller.book.name} ${controller.chapter}';
        return Scaffold(
          appBar: AppBar(
            title: TextButton.icon(
              key: const ValueKey('passage-button'),
              onPressed: () => _pickPassage(context),
              icon: const Icon(Icons.arrow_drop_down),
              iconAlignment: IconAlignment.end,
              label: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            actions: [
              IconButton(
                key: const ValueKey('read-aloud-button'),
                tooltip: readAloud.isActive ? 'Stop reading' : 'Read aloud',
                icon: Icon(
                  readAloud.isActive
                      ? Icons.volume_off_outlined
                      : Icons.volume_up_outlined,
                ),
                onPressed: readAloud.isActive
                    ? readAloud.stop
                    : controller.items.isEmpty
                    ? null
                    : readAloud.start,
              ),
              if (onOriginal != null)
                IconButton(
                  key: const ValueKey('original-button'),
                  tooltip: controller.book.testament == Testament.old
                      ? 'Hebrew interlinear'
                      : 'Greek interlinear',
                  icon: const Icon(Icons.translate),
                  onPressed: () =>
                      onOriginal!(controller.book, controller.chapter),
                ),
              IconButton(
                key: const ValueKey('search-button'),
                tooltip: 'Search',
                icon: const Icon(Icons.search),
                onPressed: controller.text == null
                    ? null
                    : () => _openSearch(context),
              ),
              // Values are BundledBible indexes; -1 turns split view off.
              // (A null value would count as closing the menu.)
              PopupMenuButton<int>(
                key: const ValueKey('compare-menu'),
                tooltip: 'Split view',
                icon: Icon(
                  controller.compareWith == null
                      ? Icons.vertical_split_outlined
                      : Icons.vertical_split,
                ),
                onSelected: (i) => controller.setCompareWith(
                  i < 0 ? null : BundledBible.values[i],
                ),
                itemBuilder: (context) => [
                  CheckedPopupMenuItem<int>(
                    value: -1,
                    checked: controller.compareWith == null,
                    child: const Text('One translation'),
                  ),
                  for (final bible in BundledBible.values)
                    if (bible != controller.translation)
                      CheckedPopupMenuItem<int>(
                        value: bible.index,
                        checked: controller.compareWith == bible,
                        child: Text('Compare with ${bible.abbreviation}'),
                      ),
                ],
              ),
              PopupMenuButton<BundledBible>(
                key: const ValueKey('translation-menu'),
                tooltip: 'Translation',
                initialValue: controller.translation,
                onSelected: controller.setTranslation,
                itemBuilder: (context) => [
                  for (final bible in BundledBible.values)
                    PopupMenuItem(
                      value: bible,
                      child: Text('${bible.abbreviation}: ${bible.name}'),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    controller.translation.abbreviation,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
            ],
          ),
          body: _body(context),
          bottomNavigationBar: readAloud.isActive
              ? ReadAloudBar(readAloud: readAloud, settings: settings)
              : null,
        );
      },
    );
  }

  void _shareVerse(BuildContext context, VerseRef ref) {
    final bible = controller.text;
    if (bible == null) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SharePreviewPage.verse(bible: bible, ref: ref),
        ),
      ),
    );
  }

  void _openCrossReferences(BuildContext context, VerseRef ref) {
    final bible = controller.text;
    if (bible == null) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CrossReferencesPage(
            verse: ref,
            bible: bible,
            onOpen: controller.openPassage,
            loader: crossReferenceLoader,
          ),
        ),
      ),
    );
  }

  /// The verse being read aloud, or else the verses the reader was asked
  /// to show, or null.
  (int, int)? get _focus {
    final reading = readAloud.verse;
    if (reading != null &&
        readAloud.book == controller.book &&
        readAloud.chapter == controller.chapter) {
      return (reading, reading);
    }
    final start = controller.focusStart;
    return start == null ? null : (start, controller.focusEnd ?? start);
  }

  Widget _body(BuildContext context) {
    if (controller.error != null || controller.compareError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "This Bible couldn't be opened.",
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: controller.retry,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    final compareWith = controller.compareWith;
    if (controller.text == null ||
        (compareWith != null && controller.compareText == null)) {
      return const Center(child: CircularProgressIndicator());
    }
    if (compareWith != null) {
      return CompareView(
        key: ValueKey(
          '${controller.translation.abbreviation} '
          '${compareWith.abbreviation} '
          '${controller.book.code} ${controller.chapter}',
        ),
        leftTitle: controller.translation.abbreviation,
        rightTitle: compareWith.abbreviation,
        rows: pairVerses(controller.items, controller.compareItems),
        footer: '${controller.translation.name} · ${compareWith.name}',
        textSize: settings.textSize,
        focus: _focus,
        focusRequest: controller.focusRequest,
        onPrevious: controller.hasPrevious ? controller.previous : null,
        onNext: controller.hasNext ? controller.next : null,
      );
    }
    return ChapterView(
      key: ValueKey(
        '${controller.translation.abbreviation} '
        '${controller.book.code} ${controller.chapter}',
      ),
      blocks: layoutChapter(controller.items),
      footer: controller.translation.name,
      textSize: settings.textSize,
      marks: annotations.inChapter(controller.book, controller.chapter),
      focus: _focus,
      focusRequest: controller.focusRequest,
      onVerseTap: (number) => showVerseActions(
        context,
        ref: VerseRef(controller.book, controller.chapter, verseStart(number)),
        annotations: annotations,
        onReadAloud: () => readAloud.start(fromVerse: verseStart(number)),
        onMemorize: onMemorize == null
            ? null
            : () => onMemorize!(
                VerseRef(
                  controller.book,
                  controller.chapter,
                  verseStart(number),
                ),
              ),
        onShare: () => _shareVerse(
          context,
          VerseRef(controller.book, controller.chapter, verseStart(number)),
        ),
        onCrossReferences: () => _openCrossReferences(
          context,
          VerseRef(controller.book, controller.chapter, verseStart(number)),
        ),
      ),
      onPrevious: controller.hasPrevious ? controller.previous : null,
      onNext: controller.hasNext ? controller.next : null,
    );
  }
}

/// Controls shown while a chapter is read aloud: what is being read,
/// pause or go on, speed, and stop.
class ReadAloudBar extends StatelessWidget {
  const ReadAloudBar({
    super.key,
    required this.readAloud,
    required this.settings,
  });

  final ReadAloud readAloud;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = readAloud.book;
    final verse = readAloud.verse;
    final where = book == null
        ? ''
        : '${book.name} ${readAloud.chapter}${verse == null ? '' : ':$verse'}';
    final playing = readAloud.state == ReadAloudState.playing;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  playing ? 'Reading $where' : 'Paused at $where',
                  key: const ValueKey('read-aloud-status'),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              PopupMenuButton<ReadAloudSpeed>(
                key: const ValueKey('read-aloud-speed'),
                tooltip: 'Reading speed',
                initialValue: settings.readAloudSpeed,
                onSelected: (speed) => settings.readAloudSpeed = speed,
                itemBuilder: (context) => [
                  for (final speed in ReadAloudSpeed.values)
                    CheckedPopupMenuItem(
                      value: speed,
                      checked: speed == settings.readAloudSpeed,
                      child: Text(speed.label),
                    ),
                ],
                icon: const Icon(Icons.speed),
              ),
              IconButton(
                key: const ValueKey('read-aloud-pause'),
                tooltip: playing ? 'Pause' : 'Go on reading',
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                onPressed: playing ? readAloud.pause : readAloud.resume,
              ),
              IconButton(
                key: const ValueKey('read-aloud-stop'),
                tooltip: 'Stop reading',
                icon: const Icon(Icons.stop),
                onPressed: readAloud.stop,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a laid-out chapter, with previous and next buttons at the end.
/// Highlights, bookmarks and notes from [marks] are drawn on their verses,
/// and tapping a verse calls [onVerseTap] with its number.
class ChapterView extends StatefulWidget {
  const ChapterView({
    super.key,
    required this.blocks,
    required this.footer,
    this.textSize = defaultTextSize,
    this.marks = const {},
    this.focus,
    this.focusRequest = 0,
    this.onVerseTap,
    this.onPrevious,
    this.onNext,
  });

  final List<ChapterBlock> blocks;

  /// First and last verse to scroll to and mark, or null.
  final (int, int)? focus;

  /// Changes each time the reader is asked to show [focus] again.
  final int focusRequest;

  /// Small text under the chapter, such as the translation's name.
  final String footer;

  /// Size of the Bible text in logical pixels.
  final double textSize;

  /// Marks on this chapter's verses, by verse number.
  final Map<int, VerseMark> marks;

  /// Called with the verse number (such as `16`) when a verse is tapped.
  final ValueChanged<String>? onVerseTap;

  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  State<ChapterView> createState() => _ChapterViewState();
}

class _ChapterViewState extends State<ChapterView> with _ScrollToFocus {
  final Map<String, TapGestureRecognizer> _taps = {};

  @override
  void initState() {
    super.initState();
    scrollToFocusAfterLayout();
  }

  @override
  void didUpdateWidget(ChapterView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusRequest != oldWidget.focusRequest ||
        widget.focus != oldWidget.focus) {
      scrollToFocusAfterLayout();
    }
  }

  TapGestureRecognizer? _tapFor(String? verse) {
    if (verse == null || widget.onVerseTap == null) return null;
    return _taps[verse] ??= TapGestureRecognizer()
      ..onTap = () => widget.onVerseTap?.call(verse);
  }

  @override
  void dispose() {
    for (final r in _taps.values) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyLarge!.copyWith(
      fontSize: widget.textSize,
      height: 1.6,
    );
    final numberStyle = body.copyWith(
      fontSize: (widget.textSize * 2 / 3).roundToDouble(),
      fontWeight: FontWeight.bold,
      color: theme.colorScheme.primary,
    );
    final blocks = widget.blocks;

    VerseMark? markOf(String? verse) =>
        verse == null ? null : widget.marks[verseStart(verse)];

    final focus = widget.focus;
    bool inFocus(String? verse) =>
        verse != null && focus != null && overlapsFocus(verse, focus);
    // The first verse number in the focus gets the anchor to scroll to.
    var anchored = false;
    final focusColor = theme.colorScheme.secondaryContainer;

    InlineSpan numberSpan(String number) {
      final mark = markOf(number);
      final icons = [
        if (mark?.bookmarked ?? false) (Icons.bookmark, 'bookmarked'),
        if (mark?.hasNote ?? false) (Icons.sticky_note_2_outlined, 'note'),
      ];
      final anchor = !anchored && inFocus(number);
      if (anchor) anchored = true;
      return TextSpan(
        recognizer: _tapFor(number),
        children: [
          if (anchor) WidgetSpan(child: SizedBox.shrink(key: focusAnchor)),
          for (final (icon, label) in icons)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Icon(
                  icon,
                  size: numberStyle.fontSize,
                  color: theme.colorScheme.primary,
                  semanticLabel: label,
                ),
              ),
            ),
          TextSpan(
            text: '$number ',
            style: numberStyle,
            semanticsLabel: 'verse $number ',
          ),
        ],
      );
    }

    Widget blockWidget(ChapterBlock block) => switch (block) {
      final HeadingBlock h => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(
          h.text,
          style: h.isPsalmTitle
              ? body.copyWith(fontStyle: FontStyle.italic)
              : theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
        ),
      ),
      final ParagraphBlock p => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text.rich(
          TextSpan(
            style: body,
            children: [
              for (final piece in p.pieces)
                switch (piece) {
                  VerseNumberPiece(:final number) => numberSpan(number),
                  TextPiece(:final text, :final verse) => TextSpan(
                    text: text,
                    recognizer: _tapFor(verse),
                    style: switch (markOf(verse)?.highlight) {
                      final c? => TextStyle(backgroundColor: c.background),
                      null when inFocus(verse) => TextStyle(
                        backgroundColor: focusColor,
                      ),
                      null => null,
                    },
                  ),
                },
            ],
          ),
        ),
      ),
    };

    // A chapter is short enough (Psalm 119 is the longest) to build all at
    // once, which lets the reader scroll straight to any verse.
    return SingleChildScrollView(
      key: const ValueKey('chapter-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final block in blocks) blockWidget(block),
          ChapterEnd(
            footer: widget.footer,
            onPrevious: widget.onPrevious,
            onNext: widget.onNext,
          ),
        ],
      ),
    );
  }
}

/// Two translations of a chapter side by side, verse by verse, with
/// previous and next buttons at the end.
class CompareView extends StatefulWidget {
  const CompareView({
    super.key,
    required this.leftTitle,
    required this.rightTitle,
    required this.rows,
    required this.footer,
    this.textSize = defaultTextSize,
    this.focus,
    this.focusRequest = 0,
    this.onPrevious,
    this.onNext,
  });

  /// Short names of the two translations, shown above each column.
  final String leftTitle;
  final String rightTitle;

  final List<CompareRow> rows;

  /// Small text under the chapter, such as the translations' names.
  final String footer;

  /// Size of the Bible text in logical pixels.
  final double textSize;

  /// First and last verse to scroll to and mark, or null.
  final (int, int)? focus;

  /// Changes each time the reader is asked to show [focus] again.
  final int focusRequest;

  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  State<CompareView> createState() => _CompareViewState();
}

class _CompareViewState extends State<CompareView> with _ScrollToFocus {
  @override
  void initState() {
    super.initState();
    scrollToFocusAfterLayout();
  }

  @override
  void didUpdateWidget(CompareView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusRequest != oldWidget.focusRequest ||
        widget.focus != oldWidget.focus) {
      scrollToFocusAfterLayout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final CompareView(
      :leftTitle,
      :rightTitle,
      :rows,
      :footer,
      :textSize,
      :focus,
      :onPrevious,
      :onNext,
    ) = widget;
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyLarge!.copyWith(
      fontSize: textSize,
      height: 1.5,
    );
    final numberStyle = body.copyWith(
      fontSize: (textSize * 2 / 3).roundToDouble(),
      fontWeight: FontWeight.bold,
      color: theme.colorScheme.primary,
    );
    final titleStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.bold,
      color: theme.colorScheme.primary,
    );

    Widget side(List<Verse> verses, CompareRow row) {
      if (verses.isEmpty) {
        return Text(
          '—',
          style: body.copyWith(color: theme.colorScheme.onSurfaceVariant),
          semanticsLabel: 'not in this translation',
        );
      }
      final showNumbers = verses.length > 1 || verses.first.number != row.label;
      return Text.rich(
        TextSpan(
          style: body,
          children: [
            for (final v in verses) ...[
              if (showNumbers)
                TextSpan(
                  text: '${v.number} ',
                  style: numberStyle,
                  semanticsLabel: 'verse ${v.number} ',
                ),
              TextSpan(text: '${plainVerseText(v.text)} '),
            ],
          ],
        ),
      );
    }

    var anchored = false;

    Widget rowWidget(CompareRow row) {
      final focused = focus != null && overlapsFocus(row.label, focus);
      final anchor = focused && !anchored;
      if (anchor) anchored = true;
      return DecoratedBox(
        key: anchor ? focusAnchor : null,
        decoration: BoxDecoration(
          color: focused ? theme.colorScheme.secondaryContainer : null,
          border: Border(
            top: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  row.label,
                  style: numberStyle,
                  semanticsLabel: 'verse ${row.label}',
                ),
              ),
              Expanded(child: side(row.left, row)),
              const SizedBox(width: 12),
              Expanded(child: side(row.right, row)),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      key: const ValueKey('compare-scroll'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                const SizedBox(width: 32),
                Expanded(child: Text(leftTitle, style: titleStyle)),
                const SizedBox(width: 12),
                Expanded(child: Text(rightTitle, style: titleStyle)),
              ],
            ),
          ),
          for (final row in rows) rowWidget(row),
          ChapterEnd(footer: footer, onPrevious: onPrevious, onNext: onNext),
        ],
      ),
    );
  }
}

/// Whether the verse label [number] (such as `16` or `1-2`) covers any
/// verse from the first to the last verse of [focus].
bool overlapsFocus(String number, (int, int) focus) {
  final (first, last) = verseRange(number);
  return first > 0 && first <= focus.$2 && last >= focus.$1;
}

/// Scrolls a chapter so the widget with [focusAnchor] is near the top.
mixin _ScrollToFocus<T extends StatefulWidget> on State<T> {
  /// Put on the first verse of the focus.
  final GlobalKey focusAnchor = GlobalKey(debugLabel: 'focus verse');

  /// After the next frame is laid out, scrolls to [focusAnchor] if it was
  /// built.
  void scrollToFocusAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = focusAnchor.currentContext;
      if (!mounted || target == null || !target.mounted) return;
      unawaited(Scrollable.ensureVisible(target, alignment: 0.1));
    });
  }
}

/// The end of a chapter: a footer line and previous and next buttons.
class ChapterEnd extends StatelessWidget {
  const ChapterEnd({
    super.key,
    required this.footer,
    this.onPrevious,
    this.onNext,
  });

  final String footer;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          Text(
            footer,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              OutlinedButton.icon(
                onPressed: onPrevious,
                icon: const Icon(Icons.chevron_left),
                label: const Text('Previous'),
              ),
              OutlinedButton.icon(
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right),
                iconAlignment: IconAlignment.end,
                label: const Text('Next'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
