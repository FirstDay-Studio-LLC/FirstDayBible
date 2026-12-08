// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'annotations/annotations.dart';
import 'annotations/marks_page.dart';
import 'annotations/study_pads_page.dart';
import 'bible/books.dart';
import 'bible/bundled_bibles.dart';
import 'bible/reference.dart';
import 'memorize/memorize_page.dart';
import 'memorize/memory_verses.dart';
import 'plans/plan_progress.dart';
import 'plans/plans_page.dart';
import 'reader/read_aloud.dart';
import 'reader/reader_controller.dart';
import 'reader/reader_page.dart';
import 'reminder/daily_reminder.dart';
import 'search/search_page.dart';
import 'settings/app_settings.dart';
import 'settings/settings_page.dart';
import 'settings/settings_store.dart';
import 'study/cross_references.dart' show CrossReferenceLoader;
import 'study/dictionary.dart' show DictionaryLoader;
import 'study/interlinear.dart';
import 'study/interlinear_page.dart';
import 'study/lexicon.dart';
import 'study/study_page.dart';

/// The top-level destinations of the app.
enum HomeSection {
  read('Read', Icons.menu_book_outlined, Icons.menu_book),
  today('Today', Icons.today_outlined, Icons.today),
  study('Study', Icons.school_outlined, Icons.school),
  more('More', Icons.more_horiz_outlined, Icons.more_horiz);

  const HomeSection(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The home screen: one page per [HomeSection] with a navigation bar.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.store,
    required this.settings,
    required this.annotations,
    required this.memory,
    required this.plans,
    required this.reminder,
    this.bibleLoader,
    this.planLoader,
    this.lexiconLoader,
    this.interlinearLoader,
    this.crossReferenceLoader,
    this.dictionaryLoader,
    this.speaker,
  });

  /// Says verses out loud; null uses the phone's text to speech.
  final Speaker? speaker;

  /// Bookmarks, highlights and notes.
  final Annotations annotations;

  /// Verses being learned by heart.
  final MemoryVerses memory;

  /// The reading plans being followed.
  final PlanProgressStore plans;

  /// The daily reading reminder.
  final DailyReminder reminder;

  /// Where the last place read is saved.
  final SettingsStore store;

  /// Appearance settings.
  final AppSettings settings;

  /// Loads Bible text. Tests pass a small fake; the app uses the bundled
  /// files.
  final BibleLoader? bibleLoader;

  /// Loads the reading plans; null uses the bundled plans.
  final PlanLoader? planLoader;

  /// Loads the Greek and Hebrew lexicons; null uses the bundled files.
  final LexiconLoader? lexiconLoader;

  /// Loads the Greek and Hebrew interlinears; null uses the bundled files.
  final InterlinearLoader? interlinearLoader;

  /// Loads the cross references; null uses the bundled file.
  final CrossReferenceLoader? crossReferenceLoader;

  /// Loads the Bible dictionaries; null uses the bundled files.
  final DictionaryLoader? dictionaryLoader;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  HomeSection _section = HomeSection.read;
  late final ReaderController _reader = _openReader();
  ReadingPlace? _savedPlace;
  late final ReadAloud _readAloud = ReadAloud(
    reader: _reader,
    speaker: widget.speaker ?? DeviceSpeaker(),
    speed: () => widget.settings.readAloudSpeed,
  );

  /// Opens the reader where it was last left, and saves each new place.
  ReaderController _openReader() {
    final place = ReadingPlace.load(widget.store);
    _savedPlace = place;
    return ReaderController(
      loader: widget.bibleLoader,
      translation: place?.translation ?? defaultBible,
      book: place?.book,
      chapter: place?.chapter ?? 1,
      compareWith: place?.compareWith,
    )..addListener(_savePlace);
  }

  void _savePlace() {
    final place = ReadingPlace(
      _reader.translation,
      _reader.book,
      _reader.chapter,
      compareWith: _reader.compareWith,
    );
    if (place == _savedPlace) return;
    _savedPlace = place;
    unawaited(place.save(widget.store));
  }

  Future<void> _openMarks(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MarksPage(
        annotations: widget.annotations,
        bible: _reader.text,
        onOpen: (passage) {
          _reader.openPassage(passage);
          setState(() => _section = HomeSection.read);
        },
      ),
    ),
  );

  Future<void> _openPads(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => StudyPadsPage(
        annotations: widget.annotations,
        bible: _reader.text,
        onOpen: (passage) {
          _reader.openPassage(passage);
          setState(() => _section = HomeSection.read);
        },
      ),
    ),
  );

  Future<void> _openOriginal(
    BuildContext context,
    BibleBook book,
    int chapter,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => InterlinearPage(
        book: book,
        chapter: chapter,
        loader: widget.interlinearLoader,
        lexiconLoader: widget.lexiconLoader,
        onFindVerses: _findVerses,
      ),
    ),
  );

  /// Lists the verses that use a Greek or Hebrew word. Opening one goes
  /// back to the reader, closing the study pages on the way.
  void _findVerses(BuildContext context, String strong) {
    final bible = _reader.text;
    if (bible == null) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SearchPage(
            bible: bible,
            currentBook: _reader.book,
            initialQuery: strong,
            interlinearLoader: widget.interlinearLoader,
            popOnOpen: false,
            onOpen: (passage) {
              _reader.openPassage(passage);
              Navigator.of(context).popUntil((route) => route.isFirst);
              setState(() => _section = HomeSection.read);
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openMemorize(BuildContext context, VerseRef ref) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MemorizePage(
            ref: ref,
            memory: widget.memory,
            bible: _reader.text,
          ),
        ),
      );

  Future<void> _openMemoryVerses(BuildContext context) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              MemoryVersesPage(memory: widget.memory, bible: _reader.text),
        ),
      );

  @override
  void dispose() {
    _readAloud.dispose();
    _reader
      ..removeListener(_savePlace)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: switch (_section) {
        HomeSection.read => ReaderPage(
          controller: _reader,
          settings: widget.settings,
          annotations: widget.annotations,
          readAloud: _readAloud,
          onMemorize: (ref) {
            widget.memory.add(ref);
            unawaited(_openMemorize(context, ref));
          },
          onOriginal: (book, chapter) =>
              unawaited(_openOriginal(context, book, chapter)),
          interlinearLoader: widget.interlinearLoader,
          crossReferenceLoader: widget.crossReferenceLoader,
        ),
        HomeSection.more => _MorePage(
          settings: widget.settings,
          reminder: widget.reminder,
          openMarks: _openMarks,
          openPads: _openPads,
          openMemory: _openMemoryVerses,
        ),
        HomeSection.today => TodayPage(
          progress: widget.plans,
          loader: widget.planLoader,
          onOpen: (passage) {
            _reader.openPassage(passage);
            setState(() => _section = HomeSection.read);
          },
        ),
        HomeSection.study => StudyPage(
          loader: widget.lexiconLoader,
          onFindVerses: _findVerses,
          dictionaryLoader: widget.dictionaryLoader,
          onOpenPassage: (context, passage) {
            _reader.openPassage(passage);
            Navigator.of(context).popUntil((route) => route.isFirst);
            setState(() => _section = HomeSection.read);
          },
        ),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _section.index,
        onDestinationSelected: (index) =>
            setState(() => _section = HomeSection.values[index]),
        destinations: [
          for (final section in HomeSection.values)
            NavigationDestination(
              icon: Icon(section.icon),
              selectedIcon: Icon(section.selectedIcon),
              label: section.label,
            ),
        ],
      ),
    );
  }
}

/// The More section: settings, and later backup and about.
class _MorePage extends StatelessWidget {
  const _MorePage({
    required this.settings,
    required this.reminder,
    required this.openMarks,
    required this.openPads,
    required this.openMemory,
  });

  final AppSettings settings;
  final DailyReminder reminder;
  final Future<void> Function(BuildContext context) openMarks;
  final Future<void> Function(BuildContext context) openPads;
  final Future<void> Function(BuildContext context) openMemory;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
          ListTile(
            key: const ValueKey('marks-tile'),
            leading: const Icon(Icons.bookmarks_outlined),
            title: const Text('Bookmarks and notes'),
            subtitle: const Text('Bookmarks, highlights, notes and labels'),
            onTap: () => openMarks(context),
          ),
          ListTile(
            key: const ValueKey('pads-tile'),
            leading: const Icon(Icons.description_outlined),
            title: const Text('Study pads'),
            subtitle: const Text('Your notes with the verses they are about'),
            onTap: () => openPads(context),
          ),
          ListTile(
            key: const ValueKey('memory-tile'),
            leading: const Icon(Icons.psychology_outlined),
            title: const Text('Memory verses'),
            subtitle: const Text('Practice verses until you know them'),
            onTap: () => openMemory(context),
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            subtitle: const Text(
              'Theme, accent color, text size and daily reminder',
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    SettingsPage(settings: settings, reminder: reminder),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
