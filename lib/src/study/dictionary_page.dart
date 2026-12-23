// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../bible/reference.dart';
import '../documents/study_data.dart' show StudyDataNotInstalled;
import '../documents/study_data_prompt.dart';
import '../sword/sword_repository.dart';
import 'dictionary.dart';

/// Looks up a topic, person or place in the bundled and installed Bible
/// dictionaries.
class DictionaryPage extends StatefulWidget {
  const DictionaryPage({
    super.key,
    this.loader,
    this.swordStore,
    this.onOpenPassage,
  });

  /// Loads the dictionaries; null uses the bundled files.
  final DictionaryLoader? loader;

  /// Optional installed SWORD dictionary store.
  final SwordModuleStore? swordStore;

  /// Opens a Bible reference in the reader; null shows references as text.
  final OpenPassage? onOpenPassage;

  @override
  State<DictionaryPage> createState() => _DictionaryPageState();
}

/// Opens a passage in the reader from a study page.
typedef OpenPassage = void Function(BuildContext context, Passage passage);

class _DictionaryPageState extends State<DictionaryPage> {
  late Future<List<BibleDictionary>> _dictionaries = _loadAll();
  final TextEditingController _query = TextEditingController();
  String _text = '';

  Future<List<BibleDictionary>> _loadAll() async {
    final store = widget.swordStore;
    List<BibleDictionary> bundled;
    try {
      bundled = await (widget.loader ?? loadBundledDictionaries)();
    } on StudyDataNotInstalled {
      // Easton's and Smith's are downloads; downloaded modules still work.
      if (store == null || store.installedDictionaries.isEmpty) rethrow;
      bundled = const [];
    }
    if (store == null || store.installedDictionaries.isEmpty) return bundled;
    final extra = <BibleDictionary>[];
    for (final conf in store.installedDictionaries) {
      try {
        extra.add(await store.loadDictionary(conf.id));
      } on Object {
        // Skip damaged dictionary module without hiding bundled ones.
      }
    }
    return [...bundled, ...extra];
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bible dictionary')),
      body: FutureBuilder<List<BibleDictionary>>(
        future: _dictionaries,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StudyDataErrorView(
              error: snapshot.error,
              message: 'The dictionary could not be read.',
              onInstalled: () => setState(() {
                _dictionaries = _loadAll();
              }),
            );
          }
          final dictionaries = snapshot.data;
          if (dictionaries == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  key: const ValueKey('dictionary-query'),
                  controller: _query,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: 'Topic, person or place',
                    hintText: 'Such as Aaron, Bethel or Passover',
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
              Expanded(child: _results(context, dictionaries)),
            ],
          );
        },
      ),
    );
  }

  Widget _results(BuildContext context, List<BibleDictionary> dictionaries) {
    final query = _text.trim();
    if (query.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Type a word to look it up.\n\n'
          '${dictionaries.map((d) => d.credit).join('\n')}',
          textAlign: TextAlign.center,
        ),
      );
    }
    final results = interleaveDictionaryResults(dictionaries, query);
    if (results.isEmpty) {
      return const Center(child: Text('Nothing found.'));
    }
    return ListView.builder(
      itemCount: results.length,
      itemBuilder: (context, index) {
        final (dictionary, entry) = results[index];
        final preview = entry.plainText;
        return ListTile(
          key: ValueKey('dictionary-$index-${entry.key}'),
          title: Text(entry.term),
          subtitle: Text(
            dictionaries.length > 1 ? '${dictionary.title}: $preview' : preview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => unawaited(
            openDictionaryEntry(
              context,
              dictionary,
              entry,
              onOpenPassage: widget.onOpenPassage,
            ),
          ),
        );
      },
    );
  }
}

/// Searches every dictionary and takes the best match of each in turn, so
/// that a closely matching entry in the second dictionary is listed next to
/// the one in the first, not after every result of the first.
List<(BibleDictionary, DictionaryEntry)> interleaveDictionaryResults(
  List<BibleDictionary> dictionaries,
  String query,
) {
  final found = [for (final d in dictionaries) d.search(query)];
  final results = <(BibleDictionary, DictionaryEntry)>[];
  for (var rank = 0; ; rank++) {
    var any = false;
    for (var i = 0; i < dictionaries.length; i++) {
      if (rank < found[i].length) {
        results.add((dictionaries[i], found[i][rank]));
        any = true;
      }
    }
    if (!any) return results;
  }
}

/// Opens the page for one dictionary entry.
Future<void> openDictionaryEntry(
  BuildContext context,
  BibleDictionary dictionary,
  DictionaryEntry entry, {
  OpenPassage? onOpenPassage,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => DictionaryEntryPage(
      dictionary: dictionary,
      entry: entry,
      onOpenPassage: onOpenPassage,
    ),
  ),
);

/// One dictionary entry. Bible references open the reader and links to
/// other entries open them.
class DictionaryEntryPage extends StatefulWidget {
  const DictionaryEntryPage({
    super.key,
    required this.dictionary,
    required this.entry,
    this.onOpenPassage,
  });

  final BibleDictionary dictionary;
  final DictionaryEntry entry;

  /// Opens a Bible reference in the reader; null shows references as text.
  final OpenPassage? onOpenPassage;

  @override
  State<DictionaryEntryPage> createState() => _DictionaryEntryPageState();
}

class _DictionaryEntryPageState extends State<DictionaryEntryPage> {
  late final List<List<DictionarySpan>> _paragraphs = widget.entry.paragraphs;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _onTap(VoidCallback action) {
    final r = TapGestureRecognizer()..onTap = action;
    _recognizers.add(r);
    return r;
  }

  void _openTerm(String key) {
    final found = widget.dictionary.lookup(key);
    if (found.isEmpty) return;
    unawaited(
      openDictionaryEntry(
        context,
        widget.dictionary,
        found.first,
        onOpenPassage: widget.onOpenPassage,
      ),
    );
  }

  InlineSpan _span(DictionarySpan span, TextStyle link) {
    final open = widget.onOpenPassage;
    return switch (span) {
      DictionaryVerseLink(:final passage?) when open != null => TextSpan(
        text: span.text,
        style: link,
        recognizer: _onTap(() => open(context, passage)),
      ),
      DictionaryTermLink(:final key)
          when widget.dictionary.lookup(key).isNotEmpty =>
        TextSpan(
          text: span.text,
          style: link,
          recognizer: _onTap(() => _openTerm(key)),
        ),
      _ => TextSpan(text: span.text),
    };
  }

  @override
  Widget build(BuildContext context) {
    // Recognizers are made again on every build; drop the old ones.
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyLarge;
    final link = TextStyle(
      color: theme.colorScheme.primary,
      decoration: TextDecoration.underline,
    );
    return Scaffold(
      appBar: AppBar(title: Text(widget.entry.term)),
      body: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final (i, p) in _paragraphs.indexed)
              Padding(
                key: ValueKey('dictionary-paragraph-$i'),
                padding: const EdgeInsets.only(bottom: 12),
                child: Text.rich(
                  TextSpan(children: [for (final s in p) _span(s, link)]),
                  style: body,
                ),
              ),
            const Divider(),
            Text(widget.dictionary.credit, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
