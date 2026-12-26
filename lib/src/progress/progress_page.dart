// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/books.dart';
import '../memorize/memory_text.dart';
import '../memorize/memory_verses.dart';
import '../plans/plan_progress.dart';
import 'chapters_read.dart';

/// How much of the Bible has been read, book by book, and how far the memory
/// verses have come.
class ProgressPage extends StatelessWidget {
  const ProgressPage({
    super.key,
    required this.chapters,
    required this.memory,
    required this.plans,
    required this.onOpen,
    required this.onMemoryVerses,
  });

  final ChaptersRead chapters;
  final MemoryVerses memory;
  final PlanProgressStore plans;

  /// Opens a chapter in the reader.
  final void Function(BibleBook book, int chapter) onOpen;

  /// Opens the list of memory verses.
  final VoidCallback onMemoryVerses;

  static int _total(Iterable<BibleBook> books) =>
      books.fold(0, (sum, b) => sum + b.chapterCount);

  Future<void> _clear(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Start over?'),
        content: const Text(
          'Every chapter is marked unread. Your reading plans and memory '
          'verses stay as they are.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('progress-clear-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Start over'),
          ),
        ],
      ),
    );
    if (sure ?? false) chapters.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([chapters, memory, plans]),
    builder: (context, _) {
      final theme = Theme.of(context);
      final read = chapters.count(bibleBooks);
      Widget header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      );
      List<Widget> testament(String name, Testament testament) {
        final books = [
          for (final b in bibleBooks)
            if (b.testament == testament) b,
        ];
        return [
          header('$name: ${chapters.count(books)} of ${_total(books)}'),
          for (final book in books) _book(context, book),
        ];
      }

      return Scaffold(
        appBar: AppBar(
          title: const Text('Reading Progress'),
          actions: [
            if (read > 0)
              IconButton(
                key: const ValueKey('progress-clear'),
                tooltip: 'Start over',
                icon: const Icon(Icons.restart_alt),
                onPressed: () => unawaited(_clear(context)),
              ),
          ],
        ),
        body: ListView(
          key: const ValueKey('progress-list'),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: _Bar(
                key: const ValueKey('progress-total'),
                label: 'The whole Bible',
                done: read,
                total: _total(bibleBooks),
                unit: 'chapters',
              ),
            ),
            if (plans.streak > 0)
              ListTile(
                leading: const Icon(Icons.local_fire_department_outlined),
                title: Text(
                  plans.streak == 1
                      ? 'Reading plans: 1 day in a row'
                      : 'Reading plans: ${plans.streak} days in a row',
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                'To mark a chapter, choose Mark chapter as read in the '
                "reader's menu, or open a book below and tap its number. "
                'Whole chapters you finish in a reading plan are marked for '
                'you.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            header('Memory verses'),
            ..._memory(context),
            ...testament('Old Testament', Testament.old),
            ...testament('New Testament', Testament.newTestament),
          ],
        ),
      );
    },
  );

  List<Widget> _memory(BuildContext context) {
    final verses = memory.all;
    if (verses.isEmpty) {
      return [
        const ListTile(
          leading: Icon(Icons.psychology_outlined),
          title: Text('None yet'),
          subtitle: Text('Tap a verse and choose Memorize this verse.'),
        ),
      ];
    }
    final known = verses.where((v) => v.level == MemoryLevel.blank).length;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: _Bar(
          key: const ValueKey('progress-memory'),
          label: 'Said from memory',
          done: known,
          total: verses.length,
          unit: verses.length == 1 ? 'verse' : 'verses',
        ),
      ),
      ListTile(
        key: const ValueKey('progress-memory-open'),
        leading: const Icon(Icons.psychology_outlined),
        title: const Text('Practice memory verses'),
        trailing: const Icon(Icons.chevron_right),
        onTap: onMemoryVerses,
      ),
    ];
  }

  Widget _book(BuildContext context, BibleBook book) {
    final done = chapters.countIn(book);
    final all = done == book.chapterCount;
    return ExpansionTile(
      key: ValueKey('progress-${book.code}'),
      shape: const Border(),
      title: Text(book.name),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: LinearProgressIndicator(value: done / book.chapterCount),
      ),
      trailing: all
          ? Icon(
              Icons.check_circle,
              color: Theme.of(context).colorScheme.primary,
              semanticLabel: 'All read',
            )
          : Text('$done / ${book.chapterCount}'),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          children: [
            for (var c = 1; c <= book.chapterCount; c++)
              GestureDetector(
                onLongPress: () => onOpen(book, c),
                child: FilterChip(
                  key: ValueKey('progress-${book.code}-$c'),
                  showCheckmark: false,
                  label: Text('$c', semanticsLabel: 'Chapter $c'),
                  selected: chapters.isRead(book, c),
                  onSelected: (v) => chapters.setRead(book, c, read: v),
                ),
              ),
          ],
        ),
        TextButton(
          key: ValueKey('progress-${book.code}-all'),
          onPressed: () => chapters.setBookRead(book, read: !all),
          child: Text(all ? 'Mark all unread' : 'Mark all read'),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    super.key,
    required this.label,
    required this.done,
    required this.total,
    required this.unit,
  });

  final String label;
  final int done;
  final int total;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Never "100%" before everything is done, or "0%" once started.
    final percent = done == 0
        ? 0
        : done == total
        ? 100
        : (done * 100 / total).round().clamp(1, 99);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: theme.textTheme.titleMedium)),
            Text('$percent%', style: theme.textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: total == 0 ? 0 : done / total,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
        ),
        const SizedBox(height: 4),
        Text('$done of $total $unit', style: theme.textTheme.bodySmall),
      ],
    );
  }
}
