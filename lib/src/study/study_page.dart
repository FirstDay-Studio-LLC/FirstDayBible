// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../sword/sword_repository.dart';
import 'commentary_page.dart';
import 'dictionary.dart';
import 'dictionary_page.dart';
import 'lexicon.dart';

/// Credit shown wherever lexicon data is shown (CC BY 4.0 asks for it).
const String lexiconCredit =
    'Greek and Hebrew lexicons: STEP Bible (www.stepbible.org), '
    'STEPBible Data, CC BY 4.0.';

/// The Study section: look up a Greek or Hebrew word by Strong's number or
/// by its English meaning.
class StudyPage extends StatefulWidget {
  const StudyPage({
    super.key,
    this.loader,
    this.onFindVerses,
    this.dictionaryLoader,
    this.onOpenPassage,
    this.swordStore,
    this.onOpenDownloads,
  });

  /// Loads a lexicon; null uses the bundled files.
  final LexiconLoader? loader;

  /// Loads the Bible dictionaries; null uses the bundled files.
  final DictionaryLoader? dictionaryLoader;

  /// Opens a Bible reference from the dictionary in the reader.
  final OpenPassage? onOpenPassage;

  /// Lists the verses that use a word; null hides the button.
  final FindVerses? onFindVerses;

  /// Optional SWORD module store for installed dictionaries and commentaries.
  final SwordModuleStore? swordStore;

  /// Opens Download Documents when the reader wants to install commentaries.
  final VoidCallback? onOpenDownloads;

  @override
  State<StudyPage> createState() => _StudyPageState();
}

class _StudyPageState extends State<StudyPage> {
  late final Future<List<Lexicon>> _lexicons = _load();
  final TextEditingController _query = TextEditingController();
  String _text = '';

  Future<List<Lexicon>> _load() {
    final LexiconLoader load = widget.loader ?? loadBundledLexicon;
    return Future.wait([for (final l in LexiconLanguage.values) load(l)]);
  }

  Future<void> _openDictionary(BuildContext context) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DictionaryPage(
            loader: widget.dictionaryLoader,
            swordStore: widget.swordStore,
            onOpenPassage: widget.onOpenPassage,
          ),
        ),
      );

  Future<void> _openCommentaries(
    BuildContext context,
    SwordModuleStore store,
  ) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CommentaryPage(
            swordStore: store,
            onOpenDownloads: widget.onOpenDownloads,
          ),
        ),
      );

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Study'),
        actions: [
          IconButton(
            key: const ValueKey('open-dictionary'),
            tooltip: 'Bible dictionary',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => unawaited(_openDictionary(context)),
          ),
        ],
      ),
      body: FutureBuilder<List<Lexicon>>(
        future: _lexicons,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('The lexicons could not be read.'));
          }
          final lexicons = snapshot.data;
          if (lexicons == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  key: const ValueKey('lexicon-query'),
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: 'Greek and Hebrew words',
                    hintText: "A Strong's number (G26, H430) or a word (love)",
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    suffixIcon: _text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _query.clear();
                              setState(() => _text = '');
                            },
                          ),
                  ),
                  onChanged: (value) => setState(() => _text = value),
                ),
              ),
              Expanded(child: _results(context, lexicons)),
            ],
          );
        },
      ),
    );
  }

  Widget _results(BuildContext context, List<Lexicon> lexicons) {
    final query = _text.trim();
    if (query.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            "Type a Strong's number or an English word to find the Greek or "
            'Hebrew word behind it.\n\n$lexiconCredit',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('dictionary-button'),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('Bible dictionary'),
                  onPressed: () => unawaited(_openDictionary(context)),
                ),
                if (widget.swordStore case final store?)
                  OutlinedButton.icon(
                    key: const ValueKey('commentaries-button'),
                    icon: const Icon(Icons.comment_outlined),
                    label: const Text('Commentaries'),
                    onPressed: () =>
                        unawaited(_openCommentaries(context, store)),
                  ),
              ],
            ),
          ),
        ],
      );
    }
    final results = findLexiconEntries(lexicons, query);
    if (results.isEmpty) {
      return const Center(child: Text('No words found.'));
    }
    return ListView.builder(
      itemCount: results.length,
      itemBuilder: (context, index) {
        final entry = results[index];
        return ListTile(
          key: ValueKey('lexicon-${entry.key}'),
          title: Text('${entry.lemma}  ·  ${entry.transliteration}'),
          subtitle: Text('${entry.gloss}  ·  ${entry.key}'),
          onTap: () => unawaited(
            openLexiconEntry(
              context,
              entry,
              lexicons: lexicons,
              onFindVerses: widget.onFindVerses,
            ),
          ),
        );
      },
    );
  }
}

/// Opens the list of verses that use the word with a Strong's number (such
/// as `G0026` or `H0430G`).
typedef FindVerses = void Function(BuildContext context, String strong);

/// Finds entries for [query]: a Strong's number is looked up in its
/// lexicon; anything else is searched by meaning in both lexicons.
List<LexiconEntry> findLexiconEntries(
  List<Lexicon> lexicons,
  String query, {
  int limit = 100,
}) {
  if (normalizeStrong(query) != null) {
    return [for (final lexicon in lexicons) ...lexicon.lookup(query)];
  }
  return [
    for (final lexicon in lexicons) ...lexicon.search(query, limit: limit),
  ];
}

/// Opens the page for one lexicon entry.
Future<void> openLexiconEntry(
  BuildContext context,
  LexiconEntry entry, {
  required List<Lexicon> lexicons,
  FindVerses? onFindVerses,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => LexiconEntryPage(
      entry: entry,
      lexicons: lexicons,
      onFindVerses: onFindVerses,
    ),
  ),
);

final RegExp _mentionedNumber = RegExp(r'\b[GH]\d{4}[A-Za-z]?\b');

/// One Greek or Hebrew word: its Strong's number, meaning and definition,
/// with links to the other numbers its definition mentions.
class LexiconEntryPage extends StatelessWidget {
  const LexiconEntryPage({
    super.key,
    required this.entry,
    required this.lexicons,
    this.onFindVerses,
  });

  final LexiconEntry entry;

  /// Lists the verses that use this word; null hides the button.
  final FindVerses? onFindVerses;

  /// Used to open the numbers mentioned in the definition.
  final List<Lexicon> lexicons;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(entry.key)),
    body: LexiconEntryView(
      entry: entry,
      lexicons: lexicons,
      onFindVerses: onFindVerses,
    ),
  );
}

/// The body of [LexiconEntryPage]: the word, its meaning and definition,
/// and links to the numbers the definition mentions.
class LexiconEntryView extends StatelessWidget {
  const LexiconEntryView({
    super.key,
    required this.entry,
    required this.lexicons,
    this.onFindVerses,
    this.onOpenRelated,
    this.credit = lexiconCredit,
  });

  final LexiconEntry entry;

  /// Lists the verses that use this word; null hides the button.
  final FindVerses? onFindVerses;

  /// Used to open the numbers mentioned in the definition.
  final List<Lexicon> lexicons;

  /// Opens a related word; null opens its [LexiconEntryPage].
  final ValueChanged<LexiconEntry>? onOpenRelated;

  /// Where the entry comes from, shown at the end.
  final String credit;

  /// Entries for the Strong's numbers mentioned in the definition, in the
  /// order they first appear.
  List<LexiconEntry> get related {
    final seen = <String>{entry.key};
    final out = <LexiconEntry>[];
    for (final match in _mentionedNumber.allMatches(entry.definition)) {
      final number = match.group(0)!;
      if (!seen.add(number)) continue;
      for (final lexicon in lexicons) {
        final found = lexicon.lookup(number);
        if (found.length == 1) out.add(found.single);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final related = this.related;
    final kind = entry.wordKind;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SelectableText(entry.lemma, style: theme.textTheme.displaySmall),
        const SizedBox(height: 4),
        Text(
          entry.transliteration,
          style: theme.textTheme.titleMedium?.copyWith(
            fontStyle: FontStyle.italic,
          ),
        ),
        const SizedBox(height: 12),
        Text(entry.gloss, style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          ["Strong's ${entry.key}", if (kind.isNotEmpty) kind].join('  ·  '),
          style: theme.textTheme.bodyMedium,
        ),
        if (onFindVerses case final find?) ...[
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonalIcon(
              key: const ValueKey('find-verses'),
              icon: const Icon(Icons.manage_search),
              label: const Text('Find verses with this word'),
              onPressed: () => find(context, entry.key),
            ),
          ),
        ],
        const Divider(height: 32),
        SelectableText(entry.definition, style: theme.textTheme.bodyLarge),
        if (related.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Related words', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final other in related)
                ActionChip(
                  key: ValueKey('related-${other.key}'),
                  label: Text('${other.key} ${other.gloss}'),
                  onPressed: () => onOpenRelated != null
                      ? onOpenRelated!(other)
                      : unawaited(
                          openLexiconEntry(
                            context,
                            other,
                            lexicons: lexicons,
                            onFindVerses: onFindVerses,
                          ),
                        ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        Text(credit, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
