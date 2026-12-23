// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/books.dart';
import '../documents/study_data_prompt.dart';
import 'interlinear.dart';
import 'lexicon.dart';
import 'study_page.dart';

/// Credit shown with the Greek interlinear (CC BY 4.0 asks for it).
const String interlinearCredit =
    'Greek text, glosses and grammar: Translators Amalgamated Greek NT '
    '(TAGNT) by Tyndale House Cambridge and STEP Bible (www.stepbible.org), '
    'STEPBible Data, CC BY 4.0. Verse numbers follow TAGNT, which can '
    'differ from your translation by a verse in a few places.';

/// Credit shown with the Hebrew interlinear (CC BY 4.0 asks for it).
const String hebrewInterlinearCredit =
    'Hebrew text, glosses and grammar: Translators Amalgamated Hebrew OT '
    '(TAHOT) by Tyndale House Cambridge and STEP Bible (www.stepbible.org), '
    'STEPBible Data, CC BY 4.0. Based on the Leningrad Codex, with the '
    "scribes' corrected readings.";

/// One chapter in Greek (New Testament) or Hebrew (Old Testament), word by
/// word, with each word's transliteration, English meaning and Strong's
/// number. Tap a word for its grammar and dictionary entry.
class InterlinearPage extends StatefulWidget {
  const InterlinearPage({
    super.key,
    required this.book,
    required this.chapter,
    this.loader,
    this.lexiconLoader,
    this.onFindVerses,
  });

  /// Lists the verses that use a word; null hides the button.
  final FindVerses? onFindVerses;

  final BibleBook book;
  final int chapter;

  /// Loads the interlinear; null uses the bundled file.
  final InterlinearLoader? loader;

  /// Loads the Greek lexicon; null uses the bundled file.
  final LexiconLoader? lexiconLoader;

  @override
  State<InterlinearPage> createState() => _InterlinearPageState();
}

class _InterlinearPageState extends State<InterlinearPage> {
  late final Testament _testament = widget.book.testament;
  late final bool _hebrew = _testament == Testament.old;
  late final List<BibleBook> _books = [
    for (final b in bibleBooks)
      if (b.testament == _testament) b,
  ];
  late Future<Interlinear> _interlinear = _loadInterlinear();

  Future<Interlinear> _loadInterlinear() =>
      (widget.loader ?? loadBundledInterlinear)(_testament);
  Future<Lexicon>? _lexicon;
  late BibleBook _book = widget.book;
  late int _chapter = widget.chapter;
  bool _traditional = false;
  final ScrollController _scroll = ScrollController();

  Future<Lexicon> get lexicon =>
      _lexicon ??= (widget.lexiconLoader ?? loadBundledLexicon)(
        _hebrew ? LexiconLanguage.hebrew : LexiconLanguage.greek,
      );

  String get _language => _hebrew ? 'Hebrew' : 'Greek';

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  int get _index => _books.indexOf(_book);
  bool get _hasPrevious => _index > 0 || _chapter > 1;
  bool get _hasNext =>
      _index < _books.length - 1 || _chapter < _book.chapterCount;

  void _move(int delta) {
    setState(() {
      var c = _chapter + delta;
      var i = _index;
      if (c < 1) {
        i--;
        c = _books[i].chapterCount;
      } else if (c > _books[i].chapterCount) {
        i++;
        c = 1;
      }
      _book = _books[i];
      _chapter = c;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${_book.name} $_chapter · $_language'),
        actions: [
          IconButton(
            key: const ValueKey('interlinear-previous'),
            tooltip: 'Previous chapter',
            icon: const Icon(Icons.chevron_left),
            onPressed: _hasPrevious ? () => _move(-1) : null,
          ),
          IconButton(
            key: const ValueKey('interlinear-next'),
            tooltip: 'Next chapter',
            icon: const Icon(Icons.chevron_right),
            onPressed: _hasNext ? () => _move(1) : null,
          ),
          if (!_hebrew)
            PopupMenuButton<int>(
              key: const ValueKey('interlinear-menu'),
              tooltip: 'Greek text',
              onSelected: (_) => setState(() => _traditional = !_traditional),
              itemBuilder: (context) => [
                CheckedPopupMenuItem<int>(
                  value: 0,
                  checked: _traditional,
                  child: const Text("Add the KJV's extra Greek words"),
                ),
              ],
            ),
        ],
      ),
      body: FutureBuilder<Interlinear>(
        future: _interlinear,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StudyDataErrorView(
              error: snapshot.error,
              message: 'The $_language text could not be read.',
              onInstalled: () => setState(() {
                _interlinear = _loadInterlinear();
              }),
            );
          }
          final interlinear = snapshot.data;
          if (interlinear == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return _chapterView(
            context,
            interlinear.chapter(_book.code, _chapter),
          );
        },
      ),
    );
  }

  Widget _chapterView(BuildContext context, List<InterlinearVerse> verses) {
    final theme = Theme.of(context);
    if (verses.isEmpty) {
      return Center(child: Text('No $_language text for this chapter.'));
    }
    return ListView(
      key: const ValueKey('interlinear-list'),
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        for (final verse in verses)
          _VerseBlock(
            key: ValueKey('interlinear-verse-${verse.verse}'),
            verse: verse.verse,
            words: verse.wordsFor(traditional: _traditional),
            onWordTap: (w) => unawaited(_showWord(context, w)),
          ),
        const SizedBox(height: 16),
        if (!_traditional && !_hebrew)
          Text(
            'Showing the Nestle-Aland Greek text used by most modern '
            "translations. Use the menu to add the KJV's extra words.",
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 8),
        Text(
          _hebrew ? hebrewInterlinearCredit : interlinearCredit,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _showWord(BuildContext context, InterlinearWord word) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => FutureBuilder<Lexicon>(
        future: lexicon,
        builder: (context, snapshot) => WordDetails(
          word: word,
          lexicon: snapshot.data,
          lexiconFailed: snapshot.hasError,
          onFindVerses: widget.onFindVerses,
        ),
      ),
    );
  }
}

class _VerseBlock extends StatelessWidget {
  const _VerseBlock({
    super.key,
    required this.verse,
    required this.words,
    required this.onWordTap,
  });

  final int verse;
  final List<InterlinearWord> words;
  final ValueChanged<InterlinearWord> onWordTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            verse == 0 ? 'Title' : '$verse',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
          if (words.isEmpty)
            Text(
              "This verse is only in the KJV's Greek text.",
              style: theme.textTheme.bodySmall,
            ),
          Wrap(
            textDirection: words.any((w) => w.isHebrew)
                ? TextDirection.rtl
                : null,
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final w in words) _WordTile(word: w, onTap: onWordTap),
            ],
          ),
        ],
      ),
    );
  }
}

class _WordTile extends StatelessWidget {
  const _WordTile({required this.word, required this.onTap});

  final InterlinearWord word;
  final ValueChanged<InterlinearWord> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final traditional = word.source == WordSource.traditional;
    final small = theme.textTheme.bodySmall;
    return Semantics(
      button: true,
      label:
          '${word.original}, ${word.transliteration}, ${word.english}'
          '${traditional ? ", only in the KJV's Greek text" : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => onTap(word),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: traditional
              ? BoxDecoration(
                  border: Border.all(color: theme.colorScheme.outline),
                  borderRadius: BorderRadius.circular(8),
                )
              : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                word.original,
                style: word.isHebrew
                    ? theme.textTheme.titleLarge
                    : theme.textTheme.titleMedium,
                textDirection: word.isHebrew ? TextDirection.rtl : null,
              ),
              Text(
                word.transliteration,
                style: small?.copyWith(fontStyle: FontStyle.italic),
              ),
              Text(word.english, style: theme.textTheme.bodyMedium),
              Text(
                _tileStrongs(word).join(' '),
                style: small?.copyWith(color: theme.colorScheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Strong's numbers to show on a word's tile: for a Hebrew word with
/// prefixes or suffixes (STEPBible's H9001 and up), only its main word.
List<String> _tileStrongs(InterlinearWord word) {
  final main = [
    for (final s in word.strongs)
      if (!isHebrewAffix(s)) s,
  ];
  return main.isEmpty ? word.strongs : main;
}

/// True for STEPBible's numbers for Hebrew prefixes and suffixes (H9001 and
/// up), such as H9003 "in".
bool isHebrewAffix(String strong) {
  if (strong.length < 5 || !strong.startsWith('H')) return false;
  final n = int.tryParse(strong.substring(1, 5));
  return n != null && n >= 9000;
}

/// The details of one word: its grammar and the dictionary entries for its
/// Strong's numbers.
class WordDetails extends StatelessWidget {
  const WordDetails({
    super.key,
    required this.word,
    required this.lexicon,
    this.lexiconFailed = false,
    this.onFindVerses,
  });

  final InterlinearWord word;

  /// Lists the verses that use a word; null hides the choice.
  final FindVerses? onFindVerses;

  /// The Greek lexicon, or null while it loads.
  final Lexicon? lexicon;
  final bool lexiconFailed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lexicon = this.lexicon;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              word.original,
              style: theme.textTheme.headlineMedium,
              textDirection: word.isHebrew ? TextDirection.rtl : null,
            ),
            Text(
              word.transliteration,
              style: theme.textTheme.titleMedium?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 8),
            Text(word.english, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(word.grammarText, style: theme.textTheme.bodyMedium),
            if (word.source == WordSource.traditional)
              Text(
                'Found in the Greek text behind the KJV, not in Nestle-Aland.',
                style: theme.textTheme.bodySmall,
              ),
            const Divider(height: 24),
            if (lexiconFailed)
              const Text('The dictionary could not be read.')
            else if (lexicon == null)
              const LinearProgressIndicator()
            else
              for (final number in word.strongs)
                ..._entries(context, lexicon, number),
          ],
        ),
      ),
    );
  }

  List<Widget> _entries(BuildContext context, Lexicon lexicon, String number) {
    final found = lexicon.lookup(number);
    if (found.isEmpty) {
      return [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(number),
          subtitle: const Text('Not in the dictionary.'),
        ),
      ];
    }
    return [
      for (final entry in found)
        ListTile(
          key: ValueKey('word-entry-${entry.key}'),
          contentPadding: EdgeInsets.zero,
          title: Text('${entry.lemma}  ·  ${entry.gloss}'),
          subtitle: Text("Strong's ${entry.key}"),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => unawaited(
            openLexiconEntry(
              context,
              entry,
              lexicons: [lexicon],
              onFindVerses: onFindVerses,
            ),
          ),
        ),
    ];
  }
}
