// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'annotations/annotations.dart';
import 'annotations/marks_page.dart';
import 'annotations/study_pads_page.dart';
import 'app_menu.dart';
import 'bible/books.dart';
import 'bible/bundled_bibles.dart';
import 'bible/reference.dart';
import 'documents/copyrights_page.dart';
import 'documents/download_documents_page.dart';
import 'layout.dart';
import 'memorize/memorize_page.dart';
import 'memorize/memory_verses.dart';
import 'plans/plan_progress.dart';
import 'plans/plans_page.dart';
import 'reader/bible_picker.dart';
import 'reader/history_page.dart';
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
import 'study/tagged_text.dart' show TaggedTextLoader;

/// The home screen: the Bible reader, with a side menu that opens every
/// other part of the app.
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
    this.kjvStrongsLoader,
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

  /// Loads the King James Version's Strong's numbers; null uses the
  /// bundled file.
  final TaggedTextLoader? kjvStrongsLoader;

  /// Loads the Bible dictionaries; null uses the bundled files.
  final DictionaryLoader? dictionaryLoader;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final ReaderController _reader = _openReader();
  final StudyPane _studyPane = StudyPane();

  /// Keeps the reader (and where it is scrolled to) when a tablet turns and
  /// the side menu panel comes or goes.
  final GlobalKey _readerKey = GlobalKey(debugLabel: 'reader');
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
    widget.settings
      ..noteBibleUsed(_reader.translation)
      ..noteChapterRead(ChapterPlace(_reader.book, _reader.chapter));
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
    _studyPane.dispose();
    _reader
      ..removeListener(_savePlace)
      ..dispose();
    super.dispose();
  }

  Future<void> _openToday(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TodayPage(
        progress: widget.plans,
        loader: widget.planLoader,
        onOpen: (passage) {
          _reader.openPassage(passage);
          Navigator.of(context).popUntil((route) => route.isFirst);
        },
      ),
    ),
  );

  Future<void> _openStudy(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => StudyPage(
        loader: widget.lexiconLoader,
        onFindVerses: _findVerses,
        dictionaryLoader: widget.dictionaryLoader,
        onOpenPassage: (context, passage) {
          _reader.openPassage(passage);
          Navigator.of(context).popUntil((route) => route.isFirst);
        },
      ),
    ),
  );

  Future<void> _openSearch(BuildContext context) async {
    final bible = _reader.text;
    if (bible == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchPage(
          bible: bible,
          currentBook: _reader.book,
          onOpen: _reader.openPassage,
          interlinearLoader: widget.interlinearLoader,
        ),
      ),
    );
  }

  Future<void> _openHistory(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => HistoryPage(
        settings: widget.settings,
        onOpen: (place) {
          _reader.goTo(place.book, place.chapter);
          Navigator.of(context).pop();
        },
      ),
    ),
  );

  Future<void> _openSettings(BuildContext context) => Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) => SettingsPage(
            settings: widget.settings,
            reminder: widget.reminder,
          ),
        ),
      );

  Future<void> _chooseBible(BuildContext context) async {
    final choice = await BiblePicker.show(
      context,
      current: _reader.translation,
      recent: widget.settings.recentBibles,
    );
    if (choice != null) _reader.setTranslation(choice);
  }

  /// The side menu. As a drawer, each choice closes it first; as a panel
  /// beside the reader (tablets), it stays open.
  Widget _menu(BuildContext context, {required bool permanent}) {
    // Opens [open] from the home screen, closing the drawer first.
    void go(Future<void> Function(BuildContext) open) {
      if (!permanent) Navigator.of(context).pop();
      unawaited(open(this.context));
    }

    void now(VoidCallback action) {
      if (!permanent) Navigator.of(context).pop();
      action();
    }

    return AppMenu(
      permanent: permanent,
      onChooseBible: () => go(_chooseBible),
      onFind: () => go(_openSearch),
      onReadAloud: () => now(_readAloud.start),
      onBookmarks: () => go(_openMarks),
      onStudyPads: () => go(_openPads),
      onMemoryVerses: () => go(_openMemoryVerses),
      onDailyReading: () => go(_openToday),
      onStudyTools: () => go(_openStudy),
      onHistory: () => go(_openHistory),
      onSettings: () => go(_openSettings),
      onDownloads: () => go(
        (context) => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const DownloadDocumentsPage(),
          ),
        ),
      ),
      onCopyrights: () => go(
        (context) => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const CopyrightsPage())),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tablets keep the side menu open beside the reader.
    final panel = showsMenuPanel(context);
    final reader = ReaderPage(
      key: _readerKey,
      controller: _reader,
      settings: widget.settings,
      annotations: widget.annotations,
      readAloud: _readAloud,
      studyPane: _studyPane,
      onMemorize: (ref) {
        widget.memory.add(ref);
        unawaited(_openMemorize(context, ref));
      },
      onOriginal: (book, chapter) =>
          unawaited(_openOriginal(context, book, chapter)),
      onStudy: () => unawaited(_openStudy(context)),
      interlinearLoader: widget.interlinearLoader,
      crossReferenceLoader: widget.crossReferenceLoader,
      kjvStrongsLoader: widget.kjvStrongsLoader,
      lexiconLoader: widget.lexiconLoader,
      onFindVerses: _findVerses,
      drawer: panel
          ? null
          : Builder(builder: (context) => _menu(context, permanent: false)),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (panel) ...[
          Builder(builder: (context) => _menu(context, permanent: true)),
          const VerticalDivider(width: 1),
        ],
        Expanded(child: reader),
      ],
    );
  }
}
