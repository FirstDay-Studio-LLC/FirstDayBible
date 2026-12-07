// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/bundled_bibles.dart';
import '../settings/app_settings.dart';
import 'chapter_layout.dart';
import 'passage_picker.dart';
import 'reader_controller.dart';

/// The Read section: one chapter of one translation, with a book and
/// chapter picker, a translation menu and previous/next chapter buttons.
class ReaderPage extends StatelessWidget {
  const ReaderPage({
    super.key,
    required this.controller,
    required this.settings,
  });

  final ReaderController controller;

  /// Supplies the Bible text size.
  final AppSettings settings;

  Future<void> _pickPassage(BuildContext context) async {
    final choice = await PassagePicker.show(context, current: controller.book);
    if (choice != null) controller.goTo(choice.book, choice.chapter);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, settings]),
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
        );
      },
    );
  }

  Widget _body(BuildContext context) {
    if (controller.error != null) {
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
    if (controller.text == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ChapterView(
      key: ValueKey(
        '${controller.translation.abbreviation} '
        '${controller.book.code} ${controller.chapter}',
      ),
      blocks: layoutChapter(controller.items),
      footer: controller.translation.name,
      textSize: settings.textSize,
      onPrevious: controller.hasPrevious ? controller.previous : null,
      onNext: controller.hasNext ? controller.next : null,
    );
  }
}

/// Shows a laid-out chapter, with previous and next buttons at the end.
class ChapterView extends StatelessWidget {
  const ChapterView({
    super.key,
    required this.blocks,
    required this.footer,
    this.textSize = defaultTextSize,
    this.onPrevious,
    this.onNext,
  });

  final List<ChapterBlock> blocks;

  /// Small text under the chapter, such as the translation's name.
  final String footer;

  /// Size of the Bible text in logical pixels.
  final double textSize;

  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyLarge!.copyWith(
      fontSize: textSize,
      height: 1.6,
    );
    final numberStyle = body.copyWith(
      fontSize: (textSize * 2 / 3).roundToDouble(),
      fontWeight: FontWeight.bold,
      color: theme.colorScheme.primary,
    );
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      itemCount: blocks.length + 1,
      itemBuilder: (context, i) {
        if (i == blocks.length) return _end(context);
        return switch (blocks[i]) {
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
                      VerseNumberPiece(:final number) => TextSpan(
                        text: '$number ',
                        style: numberStyle,
                        semanticsLabel: 'verse $number ',
                      ),
                      TextPiece(:final text) => TextSpan(text: text),
                    },
                ],
              ),
            ),
          ),
        };
      },
    );
  }

  Widget _end(BuildContext context) {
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
