// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../bible/bundled_bibles.dart';
import '../bible/reference.dart';
import '../search/search_page.dart' show verseTextAt;
import '../sword/sword_conf.dart';
import '../sword/sword_repository.dart';
import 'bible_choice.dart';
import 'reader_controller.dart';

/// A Bible that a verse can be looked up in.
class VerseSource {
  VerseSource({
    required this.choice,
    required this.label,
    required this.name,
    required this.load,
  });

  final BiblePickerChoice choice;

  /// Short name, such as `KJV`.
  final String label;
  final String name;

  /// Loads at least one chapter of the Bible.
  final Future<BibleText> Function(BibleBook book, int chapter) load;

  /// Every Bible on the device, the one being read first.
  static List<VerseSource> all(
    ReaderController reader,
    SwordModuleStore? store,
  ) {
    VerseSource installed(SwordConf conf) => VerseSource(
      choice: BiblePickerChoice.sword(conf),
      label: conf.id,
      name: conf.title,
      load: (book, chapter) => store!.loadBibleChapter(conf.id, book, chapter),
    );
    final sources = [
      for (final b in BundledBible.values)
        VerseSource(
          choice: BiblePickerChoice.bundled(b),
          label: b.abbreviation,
          name: b.name,
          load: (_, _) => reader.loadBundled(b),
        ),
      for (final conf in store?.installedBibles ?? const <SwordConf>[])
        installed(conf),
    ];
    final current = sources.indexWhere((s) => s.label == reader.translationId);
    if (current > 0) sources.insert(0, sources.removeAt(current));
    return sources;
  }
}

/// One verse in each of [sources], the first being the Bible in use. Bibles
/// without the verse are left out.
class VerseInBibles extends StatefulWidget {
  const VerseInBibles({
    super.key,
    required this.verse,
    required this.sources,
    required this.onPick,
  });

  final VerseRef verse;
  final List<VerseSource> sources;
  final ValueChanged<BiblePickerChoice> onPick;

  @override
  State<VerseInBibles> createState() => _VerseInBiblesState();
}

class _VerseInBiblesState extends State<VerseInBibles> {
  /// The verse's text by place in the list; empty when that Bible doesn't
  /// have it. An installed Bible can have the short name of a bundled one.
  final Map<int, String> _texts = {};
  int _run = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(VerseInBibles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.verse == widget.verse) return;
    _texts.clear();
    unawaited(_load());
  }

  /// One Bible at a time, so a long list never fills the phone's memory.
  Future<void> _load() async {
    final run = ++_run;
    final VerseRef(:book, :chapter, :verse) = widget.verse;
    for (final (i, source) in widget.sources.indexed) {
      String text;
      try {
        text = verseTextAt(
          await source.load(book, chapter),
          book,
          chapter,
          verse,
        );
      } on Object {
        // A damaged Bible doesn't hide the others.
        text = '';
      }
      if (!mounted || run != _run) return;
      setState(() => _texts[i] = text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loading = _texts.length < widget.sources.length;
    return ListView(
      key: const ValueKey('verse-in-bibles'),
      children: [
        for (final (i, source) in widget.sources.indexed)
          if (_texts[i] case final text? when text.isNotEmpty)
            ListTile(
              key: ValueKey(
                source.choice.bundled != null
                    ? 'verse-in-${source.label}'
                    : 'verse-in-sword-${source.label}',
              ),
              selected: i == 0,
              title: Text(
                source.label,
                style: TextStyle(fontWeight: i == 0 ? FontWeight.bold : null),
              ),
              subtitle: Text(text, style: theme.textTheme.bodyLarge),
              onTap: () => widget.onPick(source.choice),
            ),
        if (loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_texts.values.every((t) => t.isEmpty))
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'None of your Bibles has ${widget.verse.label}.',
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }
}

/// A verse in every Bible on the device. Tapping one reads on in that Bible.
class CompareTranslationsPage extends StatefulWidget {
  const CompareTranslationsPage({
    super.key,
    required this.verse,
    required this.sources,
    required this.lastVerse,
    required this.onPick,
    this.popOnPick = true,
  });

  final VerseRef verse;
  final List<VerseSource> sources;

  /// Whether picking a Bible closes the page.
  final bool popOnPick;

  /// The number of the chapter's last verse.
  final int lastVerse;

  /// Called with the Bible tapped and the verse shown.
  final void Function(BiblePickerChoice choice, VerseRef verse) onPick;

  @override
  State<CompareTranslationsPage> createState() =>
      _CompareTranslationsPageState();
}

class _CompareTranslationsPageState extends State<CompareTranslationsPage> {
  late VerseRef _verse = widget.verse;

  void _step(int by) => setState(
    () => _verse = VerseRef(_verse.book, _verse.chapter, _verse.verse + by),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('Compare: ${_verse.label}'),
      ),
      actions: [
        IconButton(
          key: const ValueKey('compare-previous'),
          tooltip: 'Previous verse',
          icon: const Icon(Icons.chevron_left),
          onPressed: _verse.verse > 1 ? () => _step(-1) : null,
        ),
        IconButton(
          key: const ValueKey('compare-next'),
          tooltip: 'Next verse',
          icon: const Icon(Icons.chevron_right),
          onPressed: _verse.verse < widget.lastVerse ? () => _step(1) : null,
        ),
      ],
    ),
    body: VerseInBibles(
      verse: _verse,
      sources: widget.sources,
      onPick: (choice) {
        if (widget.popOnPick) Navigator.of(context).pop();
        widget.onPick(choice, _verse);
      },
    ),
  );
}
