// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../annotations/verse_actions.dart' show plainWord;
import '../bible/bundled_bibles.dart';
import '../bible/reference.dart';
import '../settings/app_settings.dart';
import 'lexicon.dart';
import 'strong_definition_page.dart';
import 'study_page.dart';
import 'tagged_text.dart';

/// The words of one verse in a bundled translation, each with the Hebrew
/// or Greek word it translates: its Strong's number, the word and a short
/// meaning. Tapping a word opens its lexicon entry.
class VerseWordsPage extends StatefulWidget {
  const VerseWordsPage({
    super.key,
    required this.verse,
    this.bible = BundledBible.kjv,
    this.words,
    this.wordsFrom,
    this.word,
    this.loader,
    this.lexiconLoader,
    this.dictionaryLoader,
    this.settings,
    this.onFindVerses,
  });

  final VerseRef verse;

  /// The translation whose words are shown.
  final BundledBible bible;

  /// The verse's words from an installed Bible, shown instead of [bible]'s.
  final List<TaggedWord>? words;

  /// The name of the Bible [words] come from.
  final String? wordsFrom;

  /// The word tapped in the reader; only its Hebrew or Greek is shown, with
  /// a button for the rest of the verse. Null shows every word.
  final String? word;

  /// Loads the tagged words; null uses the bundled file.
  final TaggedTextLoader? loader;

  /// Loads a lexicon; null uses the bundled files.
  final LexiconLoader? lexiconLoader;

  /// Loads the dictionary a tapped Strong's number opens in; null uses
  /// [lexiconLoader] for the brief lexicon and the bundled files for the
  /// others.
  final StrongsDictionaryLoader? dictionaryLoader;

  /// Where the chosen dictionary is kept.
  final AppSettings? settings;

  /// Lists the verses that use a word; null hides that button.
  final FindVerses? onFindVerses;

  @override
  State<VerseWordsPage> createState() => _VerseWordsPageState();
}

class _VerseWordsPageState extends State<VerseWordsPage> {
  late final Future<(List<TaggedWord>?, List<Lexicon>)> _data = _load();
  late bool _allWords = widget.word == null;

  Future<(List<TaggedWord>?, List<Lexicon>)> _load() async {
    final tagged =
        widget.words ??
        (await (widget.loader ?? loadBundledStrongs)(widget.bible))
            ?.forVerse(widget.verse);
    if (tagged == null) return (null, const <Lexicon>[]);
    final LexiconLoader load = widget.lexiconLoader ?? loadBundledLexicon;
    final lexicons = await Future.wait([
      for (final l in LexiconLanguage.values) load(l),
    ]);
    return (tagged, lexicons);
  }

  /// The dictionaries a tapped number opens in: the brief lexicon from
  /// [VerseWordsPage.lexiconLoader] (so tests can fake it), the others from
  /// the bundled files.
  Future<Lexicon> _dictionary(
    StrongsDictionary dictionary,
    LexiconLanguage language,
  ) => dictionary == StrongsDictionary.brief
      ? (widget.lexiconLoader ?? loadBundledLexicon)(language)
      : loadBundledStrongsDictionary(dictionary, language);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.word == null || _allWords
              ? 'Words: ${widget.verse.label}'
              : '"${plainWord(widget.word!)}": ${widget.verse.label}',
        ),
      ),
      body: FutureBuilder<(List<TaggedWord>?, List<Lexicon>)>(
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
            return _Message(
              key: const ValueKey('words-missing'),
              text:
                  "Strong's numbers for the ${widget.bible.name} are not "
                  'included in this build of the app.',
            );
          }
          return _list(context, tagged, lexicons);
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
        widget.words == null
            ? '${strongsCredit(widget.bible)} $lexiconCredit'
            : "Strong's numbers from ${widget.wordsFrom ?? 'this Bible'}. "
                  '$lexiconCredit',
        key: const ValueKey('words-credit'),
        style: theme.textTheme.bodySmall,
      ),
    );
    final word = widget.word;
    final matches = word == null ? words : matchTaggedWords(words, word);
    final showAll = _allWords || matches.isEmpty;
    final shown = showAll ? words : matches;
    final header = [
      if (word != null && matches.isEmpty && words.isNotEmpty)
        _Message(
          key: const ValueKey('word-untagged'),
          text:
              '"${plainWord(word)}" has no Strong\'s number in this verse. '
              'These are the words that do:',
        ),
    ];
    final more = [
      if (!showAll)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('words-all'),
              onPressed: () => setState(() => _allWords = true),
              child: const Text('All words in this verse'),
            ),
          ),
        ),
    ];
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
        ...header,
        for (final (i, word) in shown.indexed)
          for (final (j, strong) in word.strongs.indexed)
            _WordTile(
              key: ValueKey('word-$i-$j'),
              english: word.text,
              strong: strong,
              entries: lookupTaggedStrong(lexicons, strong),
              onOpen: () => unawaited(
                openStrongDefinition(
                  context,
                  strong,
                  settings: widget.settings,
                  loader: widget.dictionaryLoader ?? _dictionary,
                  onFindVerses: widget.onFindVerses,
                ),
              ),
            ),
        ...more,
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

  /// Opens the number's definition.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final entry = entries.isEmpty ? null : entries.first;
    return ListTile(
      title: Text(english),
      subtitle: Text(
        entry == null
            ? 'Not in the brief lexicon'
            : '${entry.lemma}  ${entry.transliteration}  ·  ${entry.gloss}',
      ),
      // The Strong's number itself opens its definition too.
      trailing: ActionChip(
        key: ValueKey('strong-$strong'),
        label: Text(strong),
        tooltip: 'Definition of $strong',
        onPressed: onOpen,
      ),
      onTap: onOpen,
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

/// The tagged phrases in [words] that contain [word], ignoring case and
/// punctuation.
List<TaggedWord> matchTaggedWords(List<TaggedWord> words, String word) {
  String norm(String s) => plainWord(s).toLowerCase();
  final target = norm(word);
  if (target.isEmpty) return const [];
  return [
    for (final w in words)
      if (w.text.split(RegExp(r'\s+')).any((t) => norm(t) == target)) w,
  ];
}
