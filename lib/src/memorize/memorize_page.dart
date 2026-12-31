// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:material_ui/material_ui.dart';

import '../bible/bible_text.dart';
import '../bible/reference.dart';
import '../reader/compare_layout.dart' show plainVerseText;
import 'memory_text.dart';
import 'memory_verses.dart';

/// Plain text of [ref] in [bible], or null if it isn't there.
String? memoryVerseText(BibleText? bible, VerseRef ref) {
  if (bible == null) return null;
  for (final v in bible.verses(ref.book, ref.chapter)) {
    if (v.first <= ref.verse && ref.verse <= v.last) {
      return plainVerseText(v.text);
    }
  }
  return null;
}

/// The list of memory verses, with how far each one has got.
class MemoryVersesPage extends StatelessWidget {
  const MemoryVersesPage({super.key, required this.memory, this.bible});

  final MemoryVerses memory;

  /// Used to show each verse's text; null shows references only.
  final BibleText? bible;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Memory verses')),
      body: ListenableBuilder(
        listenable: memory,
        builder: (context, _) {
          final verses = memory.all;
          if (verses.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No memory verses yet. Tap a verse in the reader and '
                  'choose "Memorize this verse".',
                  style: theme.textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            itemCount: verses.length,
            itemBuilder: (context, i) {
              final v = verses[i];
              final text = memoryVerseText(bible, v.ref);
              final progress = v.practiceCount == 0
                  ? 'Not practiced yet'
                  : '${v.level.label} · practiced ${v.practiceCount} '
                        '${v.practiceCount == 1 ? 'time' : 'times'}';
              return ListTile(
                key: ValueKey('memory-${v.ref.code}'),
                title: Text(v.ref.label),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (text != null)
                      Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
                    Text(progress, style: theme.textTheme.labelMedium),
                  ],
                ),
                isThreeLine: text != null,
                trailing: IconButton(
                  key: ValueKey('memory-remove-${v.ref.code}'),
                  tooltip: 'Remove',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    memory.remove(v.ref);
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text('Removed ${v.ref.label}.'),
                          action: SnackBarAction(
                            label: 'Undo',
                            onPressed: () => memory.restore(v),
                          ),
                        ),
                      );
                  },
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        MemorizePage(ref: v.ref, memory: memory, bible: bible),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Practice one verse: hide more of it step by step, tap a hidden word to
/// peek at it, then type it from memory and check.
class MemorizePage extends StatefulWidget {
  const MemorizePage({
    super.key,
    required this.ref,
    required this.memory,
    required this.bible,
  });

  final VerseRef ref;
  final MemoryVerses memory;
  final BibleText? bible;

  @override
  State<MemorizePage> createState() => _MemorizePageState();
}

class _MemorizePageState extends State<MemorizePage> {
  late MemoryLevel _level =
      widget.memory[widget.ref]?.level ?? MemoryLevel.read;
  final Set<int> _peeked = {};
  final TextEditingController _typed = TextEditingController();
  RecitationResult? _result;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _setLevel(MemoryLevel level) => setState(() {
    _level = level;
    _peeked.clear();
  });

  void _check(String verse) {
    final result = checkRecitation(verse, _typed.text);
    setState(() => _result = result);
    widget.memory.recordPractice(widget.ref, _level);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bible = widget.bible;
    final text = memoryVerseText(bible, widget.ref);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ref.label),
        actions: [
          ListenableBuilder(
            listenable: widget.memory,
            builder: (context, _) {
              final saved = widget.memory.contains(widget.ref);
              return IconButton(
                key: const ValueKey('memory-toggle'),
                tooltip: saved
                    ? 'Remove from memory verses'
                    : 'Add to memory verses',
                isSelected: saved,
                icon: const Icon(Icons.playlist_add),
                selectedIcon: const Icon(Icons.playlist_add_check),
                onPressed: () => saved
                    ? widget.memory.remove(widget.ref)
                    : widget.memory.add(widget.ref),
              );
            },
          ),
        ],
      ),
      body: text == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  bible == null
                      ? 'The Bible text is still loading.'
                      : '${widget.ref.label} is not in ${bible.abbreviation}.',
                  style: theme.textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Step ${_level.index + 1} of ${MemoryLevel.values.length}: '
                  '${_level.label}',
                  key: const ValueKey('memory-level'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(bible!.abbreviation, style: theme.textTheme.labelMedium),
                const SizedBox(height: 12),
                _HiddenVerse(
                  words: hideWords(
                    text,
                    _level,
                    seed: stableSeed(widget.ref.code),
                  ),
                  firstLetter: _level.showsFirstLetter,
                  peeked: _peeked,
                  onPeek: (i) => setState(() => _peeked.add(i)),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('memory-easier'),
                        onPressed: _level.easier == null
                            ? null
                            : () => _setLevel(_level.easier!),
                        icon: const Icon(Icons.remove),
                        label: const Text('Easier'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('memory-harder'),
                        onPressed: _level.harder == null
                            ? null
                            : () => _setLevel(_level.harder!),
                        icon: const Icon(Icons.add),
                        label: const Text('Harder'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text('Type it from memory', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('memory-typed'),
                  controller: _typed,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: maxRecitationLength,
                  maxLengthEnforcement: MaxLengthEnforcement.enforced,
                  buildCounter: (
                    _, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) => null,
                  decoration: const InputDecoration(
                    hintText: 'Type the verse, then check it',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const ValueKey('memory-check'),
                    onPressed: () => _check(text),
                    child: const Text('Check'),
                  ),
                ),
                if (_result case final result?) ...[
                  const SizedBox(height: 16),
                  _ResultView(result: result),
                ],
              ],
            ),
    );
  }
}

class _HiddenVerse extends StatelessWidget {
  const _HiddenVerse({
    required this.words,
    required this.firstLetter,
    required this.peeked,
    required this.onPeek,
  });

  final List<MemoryWord> words;
  final bool firstLetter;
  final Set<int> peeked;
  final ValueChanged<int> onPeek;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.titleLarge?.copyWith(height: 1.6);
    return Wrap(
      spacing: 6,
      children: [
        for (var i = 0; i < words.length; i++)
          if (words[i].hidden && !peeked.contains(i))
            InkWell(
              key: ValueKey('memory-word-$i'),
              onTap: () => onPeek(i),
              child: Semantics(
                button: true,
                label: 'Hidden word, tap to show',
                excludeSemantics: true,
                child: Text(
                  words[i].shown(firstLetter: firstLetter),
                  style: style?.copyWith(color: theme.colorScheme.primary),
                ),
              ),
            )
          else
            Text(
              '${words[i].lead}${words[i].word}${words[i].trail}',
              style: style,
            ),
      ],
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({required this.result});

  final RecitationResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missed = theme.colorScheme.error;
    final summary = result.percent >= 100
        ? 'Word for word. Well done!'
        : 'You had ${result.matched} of ${result.total} words '
              '(${result.percent}%).';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          summary,
          key: const ValueKey('memory-result'),
          style: theme.textTheme.titleMedium,
        ),
        if (result.extra > 0)
          Text(
            '${result.extra} typed ${result.extra == 1 ? 'word was' : 'words were'} not in the verse.',
          ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              for (final (word, got) in result.words)
                TextSpan(
                  text: '${word.lead}${word.word}${word.trail} ',
                  style: got
                      ? null
                      : TextStyle(
                          color: missed,
                          decoration: TextDecoration.underline,
                          decorationColor: missed,
                        ),
                ),
            ],
          ),
          style: theme.textTheme.bodyLarge,
        ),
        if (result.percent < 100)
          Text(
            'Underlined words were missed.',
            style: theme.textTheme.labelMedium,
          ),
      ],
    );
  }
}
