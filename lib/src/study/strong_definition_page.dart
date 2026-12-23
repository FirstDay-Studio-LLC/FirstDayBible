// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../documents/study_data.dart';
import '../documents/study_data_prompt.dart';
import '../settings/app_settings.dart';
import 'lexicon.dart';
import 'study_page.dart';
import 'verse_words_page.dart' show lookupTaggedStrong;

/// Opens the definition of [strong] (such as `G0025` or `H0430a`) in its
/// own page, in the dictionary chosen in [settings].
Future<void> openStrongDefinition(
  BuildContext context,
  String strong, {
  AppSettings? settings,
  StrongsDictionaryLoader? loader,
  FindVerses? onFindVerses,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => StrongDefinitionPage(
      strong: strong,
      settings: settings,
      loader: loader,
      onFindVerses: onFindVerses,
    ),
  ),
);

/// One Strong's number and its definition, with a choice of dictionary:
/// STEPBible's brief lexicon or Strong's own (1890). The choice is kept in
/// [settings], so the next number opens in the same dictionary.
class StrongDefinitionPage extends StatefulWidget {
  const StrongDefinitionPage({
    super.key,
    required this.strong,
    this.settings,
    this.loader,
    this.onFindVerses,
  });

  /// The number to show, such as `G0025`, `H0430` or `H0430a`.
  final String strong;

  /// Where the chosen dictionary is kept; null starts with the brief
  /// lexicon and keeps the choice on this page only.
  final AppSettings? settings;

  /// Loads a dictionary; null uses the bundled files.
  final StrongsDictionaryLoader? loader;

  /// Lists the verses that use a word; null hides that button.
  final FindVerses? onFindVerses;

  @override
  State<StrongDefinitionPage> createState() => _StrongDefinitionPageState();
}

class _StrongDefinitionPageState extends State<StrongDefinitionPage> {
  late StrongsDictionary _dictionary =
      widget.settings?.strongsDictionary ?? StrongsDictionary.brief;
  final Map<StrongsDictionary, Future<List<Lexicon>>> _loaded = {};

  Future<List<Lexicon>> _lexicons(StrongsDictionary d) =>
      _loaded[d] ??= _load(d);

  /// Loads both languages, naming every file still to download at once.
  Future<List<Lexicon>> _load(StrongsDictionary d) async {
    final load = widget.loader ?? loadBundledStrongsDictionary;
    final missing = <StudyData>[];
    final lexicons = <Lexicon>[];
    for (final l in LexiconLanguage.values) {
      try {
        lexicons.add(await load(d, l));
      } on StudyDataNotInstalled catch (e) {
        missing.addAll(e.files);
      }
    }
    if (missing.isNotEmpty) throw StudyDataNotInstalled(missing);
    return lexicons;
  }

  void _choose(StrongsDictionary d) {
    setState(() => _dictionary = d);
    widget.settings?.strongsDictionary = d;
  }

  @override
  Widget build(BuildContext context) {
    final dictionary = _dictionary;
    return Scaffold(
      appBar: AppBar(title: Text(widget.strong)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<StrongsDictionary>(
              key: const ValueKey('strongs-dictionary'),
              showSelectedIcon: false,
              segments: [
                for (final d in StrongsDictionary.values)
                  ButtonSegment(
                    value: d,
                    label: Text(d.label, key: ValueKey('dictionary-${d.name}')),
                  ),
              ],
              selected: {dictionary},
              onSelectionChanged: (v) => _choose(v.single),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Lexicon>>(
              key: ValueKey(dictionary),
              future: _lexicons(dictionary),
              builder: (context, snapshot) {
                if (snapshot.error is StudyDataNotInstalled) {
                  return StudyDataErrorView(
                    error: snapshot.error,
                    message: '${dictionary.label} could not be read.',
                    onInstalled: () => setState(() {
                      unawaited(_loaded.remove(dictionary));
                    }),
                  );
                }
                if (snapshot.hasError) {
                  return _Message(
                    key: const ValueKey('definition-error'),
                    text: '${dictionary.label} could not be read.',
                  );
                }
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final lexicons = snapshot.requireData;
                final entries = lookupTaggedStrong(lexicons, widget.strong);
                if (entries.isEmpty) {
                  return _Message(
                    key: const ValueKey('definition-missing'),
                    text: '${widget.strong} is not in ${dictionary.label}.',
                  );
                }
                return LexiconEntryView(
                  key: ValueKey('definition-${entries.first.key}'),
                  entry: entries.first,
                  lexicons: lexicons,
                  onFindVerses: widget.onFindVerses,
                  credit: dictionary == StrongsDictionary.brief
                      ? lexiconCredit
                      : {for (final l in lexicons) ?l.meta['credit']}
                            .join('\n'),
                  onOpenRelated: (other) => openStrongDefinition(
                    context,
                    other.key,
                    settings: widget.settings,
                    loader: widget.loader,
                    onFindVerses: widget.onFindVerses,
                  ),
                );
              },
            ),
          ),
        ],
      ),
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
