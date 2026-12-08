// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/bible_text.dart';
import '../bible/books.dart';
import 'bible_search.dart';

/// Search by words in one translation. Tapping a result calls [onOpen]
/// with the verse's book and chapter and closes the page.
class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.bible,
    required this.currentBook,
    required this.onOpen,
  });

  /// The translation searched.
  final BibleText bible;

  /// The book searched when the scope is "This book".
  final BibleBook currentBook;

  final void Function(BibleBook book, int chapter) onOpen;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _input = TextEditingController();
  SearchScope _scope = SearchScope.wholeBible;
  SearchResults? _results;
  bool _busy = false;
  int _runs = 0;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  /// Runs the search after the next frame, so the progress bar shows
  /// while a whole-Bible search runs. Only the newest search is shown.
  Future<void> _run() async {
    final query = SearchQuery.parse(_input.text);
    final run = ++_runs;
    setState(() => _busy = !query.isEmpty);
    if (query.isEmpty) {
      setState(() => _results = null);
      return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || run != _runs) return;
    final results = searchBible(
      widget.bible,
      query,
      scope: _scope,
      book: widget.currentBook,
    );
    setState(() {
      _results = results;
      _busy = false;
    });
  }

  void _setScope(SearchScope scope) {
    _scope = scope;
    unawaited(_run());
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
          onSubmitted: (_) => unawaited(_run()),
        ),
        actions: [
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
          Expanded(
            child: results == null
                ? const _SearchHelp()
                : _ResultList(
                    results: results,
                    onTap: (hit) {
                      widget.onOpen(hit.ref.book, hit.ref.chapter);
                      Navigator.of(context).pop();
                    },
                  ),
          ),
        ],
      ),
    );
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
