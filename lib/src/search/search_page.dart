// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../bible/reference.dart';
import '../documents/study_data_prompt.dart';
import '../reader/compare_layout.dart' show plainVerseText, verseRange;
import '../study/interlinear.dart';
import '../study/strong_search.dart';
import 'bible_search.dart';

/// Search by words in one translation, or by a Strong's number (such as
/// G26 or H430) in the Greek and Hebrew interlinears. Tapping a result
/// calls [onOpen] with the verse and, if [popOnOpen], closes the page.
class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.bible,
    required this.currentBook,
    required this.onOpen,
    this.initialQuery = '',
    this.interlinearLoader,
    this.popOnOpen = true,
  });

  /// Text to search for as soon as the page opens.
  final String initialQuery;

  /// Loads the interlinears for a Strong's search; null uses the bundled
  /// files.
  final InterlinearLoader? interlinearLoader;

  /// Whether the page closes itself after [onOpen]. Pass false when
  /// [onOpen] takes care of leaving the page.
  final bool popOnOpen;

  /// The translation searched.
  final BibleText bible;

  /// The book searched when the scope is "This book".
  final BibleBook currentBook;

  final ValueChanged<Passage> onOpen;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TextEditingController _input = TextEditingController(
    text: widget.initialQuery,
  );
  SearchScope _scope = SearchScope.wholeBible;
  SearchResults? _results;
  StrongQuery? _strong;
  StrongResults? _strongResults;
  bool _strongFailed = false;
  Object? _strongError;
  bool _busy = false;
  int _runs = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.trim().isNotEmpty) unawaited(_run());
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  /// Runs the search after the next frame, so the progress bar shows
  /// while a whole-Bible search runs. Only the newest search is shown.
  Future<void> _run() async {
    final strong = StrongQuery.parse(_input.text);
    if (strong != null) return _runStrong(strong);
    final query = SearchQuery.parse(_input.text);
    final run = ++_runs;
    setState(() {
      _busy = !query.isEmpty;
      _strong = null;
      _strongResults = null;
      _strongFailed = false;
    });
    if (query.isEmpty) {
      setState(() => _results = null);
      return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || run != _runs) return;
    final results = await searchBibleInSteps(
      widget.bible,
      query,
      scope: _scope,
      book: widget.currentBook,
      cancelled: () => !mounted || run != _runs,
    );
    if (results == null || !mounted || run != _runs) return;
    setState(() {
      _results = results;
      _busy = false;
    });
  }

  /// Searches the Greek or Hebrew interlinear for a Strong's number.
  Future<void> _runStrong(StrongQuery strong) async {
    final run = ++_runs;
    setState(() {
      _busy = true;
      _strong = strong;
      _results = null;
      _strongResults = null;
      _strongFailed = false;
    });
    final InterlinearLoader load =
        widget.interlinearLoader ?? loadBundledInterlinear;
    Interlinear interlinear;
    try {
      interlinear = await load(strong.testament);
    } catch (e) {
      if (!mounted || run != _runs) return;
      setState(() {
        _busy = false;
        _strongFailed = true;
        _strongError = e;
      });
      return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || run != _runs) return;
    final books = switch (_scope) {
      SearchScope.wholeBible => bibleBooks,
      SearchScope.oldTestament => bibleBooks.where(
        (b) => b.testament == Testament.old,
      ),
      SearchScope.newTestament => bibleBooks.where(
        (b) => b.testament == Testament.newTestament,
      ),
      SearchScope.book => [widget.currentBook],
    };
    final results = searchStrong(interlinear, strong, books: books);
    setState(() {
      _strongResults = results;
      _busy = false;
    });
  }

  void _open(VerseRef ref) {
    widget.onOpen(Passage.verses(ref));
    if (widget.popOnOpen) Navigator.of(context).pop();
  }

  void _setScope(SearchScope scope) {
    _scope = scope;
    unawaited(_run());
  }

  void _clear() {
    _input.clear();
    _runs++;
    setState(() {
      _results = null;
      _strong = null;
      _strongResults = null;
      _strongFailed = false;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          key: const ValueKey('search-field'),
          controller: _input,
          autofocus: true,
          textInputAction: TextInputAction.search,
          maxLength: maxQueryLength,
          decoration: InputDecoration(
            hintText: 'Search the ${widget.bible.abbreviation}',
            border: InputBorder.none,
            counterText: '',
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => unawaited(_run()),
        ),
        actions: [
          if (_input.text.isNotEmpty)
            IconButton(
              key: const ValueKey('search-clear'),
              tooltip: 'Clear search',
              icon: const Icon(Icons.close),
              onPressed: _clear,
            ),
          IconButton(
            key: const ValueKey('search-go'),
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: () => unawaited(_run()),
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                for (final scope in SearchScope.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: ValueKey('scope-${scope.name}'),
                      label: Text(
                        scope == SearchScope.book
                            ? widget.currentBook.name
                            : scope.label,
                      ),
                      selected: _scope == scope,
                      onSelected: (_) => _setScope(scope),
                    ),
                  ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          Expanded(child: _body(results)),
        ],
      ),
    );
  }

  Widget _body(SearchResults? results) {
    final strong = _strong;
    if (strong != null) {
      if (_strongFailed) {
        return StudyDataErrorView(
          error: _strongError,
          message: 'The Greek and Hebrew text could not be read.',
          onInstalled: () => unawaited(_runStrong(strong)),
        );
      }
      final found = _strongResults;
      if (found == null) return const SizedBox.shrink();
      return _StrongResultList(
        query: strong,
        results: found,
        bible: widget.bible,
        scope: _scope,
        onTap: (hit) => _open(VerseRef(hit.book, hit.chapter, hit.openVerse)),
      );
    }
    if (results == null) return const _SearchHelp();
    return _ResultList(results: results, onTap: (hit) => _open(hit.ref));
  }
}

class _SearchHelp extends StatelessWidget {
  const _SearchHelp();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Find verses that have all of your words.', style: style),
        const SizedBox(height: 8),
        Text(
          'Put words in quotes to find them together: "good shepherd".',
          style: style,
        ),
        const SizedBox(height: 8),
        Text(
          'End a word with * to match its forms: bless* finds blessed '
          'and blessing.',
          style: style,
        ),
        const SizedBox(height: 8),
        Text(
          "Type a Strong's number, such as G26 or H430, to find every verse "
          'that uses that Greek or Hebrew word.',
          style: style,
        ),
      ],
    );
  }
}

class _ResultList extends StatelessWidget {
  const _ResultList({required this.results, required this.onTap});

  final SearchResults results;
  final void Function(SearchHit hit) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = results.total == 1 ? '1 verse' : '${results.total} verses';
    final summary = results.isTruncated
        ? '$count. Showing the first ${results.hits.length}.'
        : results.total == 0
        ? 'No verses found.'
        : '$count.';
    final highlight = TextStyle(
      fontWeight: FontWeight.bold,
      backgroundColor: theme.colorScheme.primaryContainer,
      color: theme.colorScheme.onPrimaryContainer,
    );
    return ListView.builder(
      key: const ValueKey('search-results'),
      itemCount: results.hits.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              summary,
              key: const ValueKey('search-summary'),
              style: theme.textTheme.bodySmall,
            ),
          );
        }
        final hit = results.hits[i - 1];
        return ListTile(
          title: Text(hit.label),
          subtitle: Text.rich(_highlighted(hit, highlight)),
          onTap: () => onTap(hit),
        );
      },
    );
  }

  static TextSpan _highlighted(SearchHit hit, TextStyle style) {
    final spans = <TextSpan>[];
    var at = 0;
    for (final (start, end) in hit.matches) {
      if (start > at) spans.add(TextSpan(text: hit.text.substring(at, start)));
      spans.add(TextSpan(text: hit.text.substring(start, end), style: style));
      at = end;
    }
    if (at < hit.text.length) spans.add(TextSpan(text: hit.text.substring(at)));
    return TextSpan(children: spans);
  }
}

/// The text of verse [verse] of a chapter, or of the joined verse (such as
/// `1-2`) that holds it, without paragraph or line marks. Empty if the
/// translation does not have it.
String verseTextAt(BibleText bible, BibleBook book, int chapter, int verse) {
  Verse? found;
  for (final v in bible.verses(book, chapter)) {
    if (v.first > verse) break;
    found = v;
  }
  // A verse this translation leaves out must not show the one before it.
  if (found == null || verse > verseRange(found.number).$2) return '';
  return plainVerseText(found.text);
}

class _StrongResultList extends StatelessWidget {
  const _StrongResultList({
    required this.query,
    required this.results,
    required this.bible,
    required this.scope,
    required this.onTap,
  });

  final StrongQuery query;
  final StrongResults results;
  final BibleText bible;
  final SearchScope scope;
  final void Function(StrongHit hit) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final times = results.wordTotal == 1
        ? 'once'
        : '${results.wordTotal} times';
    final verses = results.verseTotal == 1
        ? '1 verse'
        : '${results.verseTotal} verses';
    final language = query.testament == Testament.old
        ? 'Hebrew Old Testament'
        : 'Greek New Testament';
    final wrongTestament =
        (query.testament == Testament.old &&
            scope == SearchScope.newTestament) ||
        (query.testament == Testament.newTestament &&
            scope == SearchScope.oldTestament);
    final summary = results.verseTotal == 0
        ? "Strong's ${query.label} is not used here in the $language."
              '${wrongTestament ? ' Try Whole Bible.' : ''}'
        : "Strong's ${query.label}: used $times in $verses of the $language."
              '${results.isTruncated ? ' Showing the first '
                        '${results.hits.length} verses.' : ''}';
    final original = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.bold,
      color: theme.colorScheme.primary,
    );
    return ListView.builder(
      key: const ValueKey('strong-results'),
      itemCount: results.hits.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              summary,
              key: const ValueKey('search-summary'),
              style: theme.textTheme.bodySmall,
            ),
          );
        }
        final hit = results.hits[i - 1];
        final words = hit.words
            .map((w) => '${w.original} (${w.transliteration}) ${w.english}')
            .join(' · ');
        return ListTile(
          title: Text(hit.label),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(words, style: original),
              Text(verseTextAt(bible, hit.book, hit.chapter, hit.openVerse)),
            ],
          ),
          onTap: () => onTap(hit),
        );
      },
    );
  }
}
