// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/reference.dart';
import 'lexicon.dart';
import 'study_page.dart';
import 'tagged_text.dart';

/// Credit for the tagged words.
const String kjvStrongsCredit =
    "King James Version with Strong's numbers from eBible.org "
    '(public domain).';

/// The words of one verse in the King James Version, each with the Hebrew
/// or Greek word it translates: its Strong's number, the word and a short
/// meaning. Tapping a word opens its lexicon entry.
class VerseWordsPage extends StatefulWidget {
  const VerseWordsPage({
    super.key,
    required this.verse,
    this.loader,
    this.lexiconLoader,
    this.onFindVerses,
  });

  final VerseRef verse;

  /// Loads the tagged words; null uses the bundled file.
  final TaggedTextLoader? loader;

  /// Loads a lexicon; null uses the bundled files.
  final LexiconLoader? lexiconLoader;

  /// Lists the verses that use a word; null hides that button.
  final FindVerses? onFindVerses;

  @override
  State<VerseWordsPage> createState() => _VerseWordsPageState();
}

class _VerseWordsPageState extends State<VerseWordsPage> {
  late final Future<(TaggedText?, List<Lexicon>)> _data = _load();

  Future<(TaggedText?, List<Lexicon>)> _load() async {
    final tagged = await (widget.loader ?? loadBundledKjvStrongs)();
    if (tagged == null) return (null, const <Lexicon>[]);
    final LexiconLoader load = widget.lexiconLoader ?? loadBundledLexicon;
    final lexicons = await Future.wait([
      for (final l in LexiconLanguage.values) load(l),
    ]);
    return (tagged, lexicons);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Words: ${widget.verse.label}')),
      body: FutureBuilder<(TaggedText?, List<Lexicon>)>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _Message(
              key: ValueKey('words-error'),
              text: "The Strong's numbers could not be read.",
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final (tagged, lexicons) = snapshot.requireData;
          if (tagged == null) {
            return const _Message(
              key: ValueKey('words-missing'),
              text:
                  "Strong's numbers for the King James Version are not "
                  'included in this build of the app.',
            );
          }
          return _list(context, tagged.forVerse(widget.verse), lexicons);
        },
      ),
    );
  }

  Widget _list(
    BuildContext context,
    List<TaggedWord> words,
    List<Lexicon> lexicons,
  ) {
    final theme = Theme.of(context);
    final credit = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Text(
        '$kjvStrongsCredit $lexiconCredit',
        key: const ValueKey('words-credit'),
        style: theme.textTheme.bodySmall,
      ),
    );
    if (words.isEmpty) {
      return ListView(
        children: [
          const _Message(
            key: ValueKey('words-none'),
            text: "This verse has no Strong's numbers.",
          ),
          credit,
        ],
      );
    }
    return ListView(
      key: const ValueKey('words-list'),
      children: [
        for (final (i, word) in words.indexed)
          for (final (j, strong) in word.strongs.indexed)
            _WordTile(
              key: ValueKey('word-$i-$j'),
              english: word.text,
              strong: strong,
              entries: lookupTaggedStrong(lexicons, strong),
              onOpen: (entry) => unawaited(
                openLexiconEntry(
                  context,
                  entry,
                  lexicons: lexicons,
                  onFindVerses: widget.onFindVerses,
                ),
              ),
            ),
        credit,
      ],
    );
  }
}

class _WordTile extends StatelessWidget {
  const _WordTile({
    super.key,
    required this.english,
    required this.strong,
    required this.entries,
    required this.onOpen,
  });

  final String english;
  final String strong;
  final List<LexiconEntry> entries;
  final ValueChanged<LexiconEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final entry = entries.isEmpty ? null : entries.first;
    return ListTile(
      title: Text(english),
      subtitle: Text(
        entry == null
            ? strong
            : '$strong  ${entry.lemma}  ${entry.transliteration}  ·  '
                  '${entry.gloss}',
      ),
      trailing: entry == null ? null : const Icon(Icons.chevron_right),
      onTap: entry == null ? null : () => onOpen(entry),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(child: Text(text, textAlign: TextAlign.center)),
  );
}

/// The lexicon entries for a Strong's number from the tagged text. A number
/// with a letter that no lexicon has (`H0871a`) falls back to the plain
/// number (`H0871`).
List<LexiconEntry> lookupTaggedStrong(List<Lexicon> lexicons, String strong) {
  final found = [for (final l in lexicons) ...l.lookup(strong)];
  if (found.isNotEmpty) return found;
  final plain = strong.replaceFirst(RegExp(r'[A-Za-z]$'), '');
  if (plain == strong) return found;
  return [for (final l in lexicons) ...l.lookup(plain)];
}
