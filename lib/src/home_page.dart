// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'annotations/annotations.dart';
import 'annotations/marks_page.dart';
import 'annotations/study_pads_page.dart';
import 'annotations/verse_actions.dart' show NoteDialog;
import 'app_menu.dart';
import 'backup/backup_files.dart';
import 'backup/backup_page.dart';
import 'backup/backup_service.dart';
import 'bible/books.dart';
import 'bible/bundled_bibles.dart';
import 'bible/reference.dart';
import 'church/church_client.dart';
import 'church/church_connection.dart';
import 'church/church_page.dart';
import 'church/sermon_notes.dart';
import 'church/sites_feature.dart';
import 'documents/copyrights_page.dart';
import 'documents/download_documents_page.dart';
import 'documents/privacy_page.dart';
import 'layout.dart';
import 'links/deep_link.dart';
import 'memorize/memorize_page.dart';
import 'memorize/memory_verses.dart';
import 'plans/bundled_plans.dart';
import 'plans/plan_progress.dart';
import 'plans/plans_page.dart';
import 'plans/reading_plan.dart';
import 'reader/bible_picker.dart';
import 'reader/full_screen.dart';
import 'reader/history_page.dart';
import 'reader/read_aloud.dart';
import 'reader/reader_controller.dart';
import 'reader/reader_page.dart';
import 'reminder/daily_reminder.dart';
import 'search/search_page.dart';
import 'settings/app_settings.dart';
import 'settings/settings_page.dart';
import 'settings/settings_store.dart';
import 'study/commentary_page.dart';
import 'study/cross_references.dart' show CrossReferenceLoader;
import 'study/dictionary.dart' show DictionaryLoader;
import 'study/interlinear.dart';
import 'study/interlinear_page.dart';
import 'study/lexicon.dart';
import 'study/study_page.dart';
import 'study/tagged_text.dart' show TaggedTextLoader;
import 'sword/sword_conf.dart';
import 'sword/sword_repository.dart';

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
    this.deepLinks,
    this.pages,
    this.backupFileIO,
    this.swordStore,
    this.swordRepository,
    this.churchClient,
    this.bibleLoader,
    this.planLoader,
    this.lexiconLoader,
    this.interlinearLoader,
    this.crossReferenceLoader,
    this.strongsLoader,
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

  /// Delivers incoming deep links.
  final DeepLinkController? deepLinks;

  /// Reports when another page covers the reader or it comes back.
  final RouteObserver<PageRoute<void>>? pages;

  /// Saves, shares and reads backup files; null uses the device's file picker.
  final BackupFileIO? backupFileIO;

  /// Optional SWORD module store for add-on Bibles, commentaries, and
  /// dictionaries.
  final SwordModuleStore? swordStore;

  /// Optional SWORD repository client for browsing/downloading open modules.
  final SwordRepositoryClient? swordRepository;

  /// Optional FirstDay Sites church client; null uses defaults.
  final ChurchClient? churchClient;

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

  /// Loads a translation's Strong's numbers; null uses the bundled files.
  final TaggedTextLoader? strongsLoader;

  /// Loads the Bible dictionaries; null uses the bundled files.
  final DictionaryLoader? dictionaryLoader;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with RouteAware {
  late final ReaderController _reader = _openReader();
  late final ChurchStore _churchStore = ChurchStore(widget.store);
  late final SermonNotesStore _sermonNotes = SermonNotesStore(widget.store);

  /// My Church is shown when FirstDay Sites is switched on, or when a church
  /// client is given (tests).
  bool get _sitesShown => kSitesEnabled || widget.churchClient != null;
  final StudyPane _studyPane = StudyPane();
  final FullScreen _fullScreen = FullScreen();

  /// Keeps the reader (and where it is scrolled to) when a tablet turns and
  /// the side menu panel comes or goes.
  final GlobalKey _readerKey = GlobalKey(debugLabel: 'reader');
  ReadingPlace? _savedPlace;
  DeepLink? _waitingForAnnotations;
  late final ReadAloud _readAloud = ReadAloud(
    reader: _reader,
    speaker: widget.speaker ?? DeviceSpeaker(),
    speed: () => widget.settings.readAloudSpeed,
  );

  @override
  void initState() {
    super.initState();
    widget.deepLinks?.addListener(_handlePendingLink);
    widget.annotations.addListener(_handleWaitingAnnotationLink);
    widget.swordStore?.addListener(_dropUninstalledBibles);
    if (widget.deepLinks?.pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handlePendingLink());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.of(context) case final PageRoute<void> route) {
      widget.pages?.subscribe(this, route);
    }
  }

  @override
  void didPushNext() => _fullScreen.covered = true;

  @override
  void didPopNext() => _fullScreen.covered = false;

  @override
  void didUpdateWidget(HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deepLinks != widget.deepLinks) {
      oldWidget.deepLinks?.removeListener(_handlePendingLink);
      widget.deepLinks?.addListener(_handlePendingLink);
      _handlePendingLink();
    }
  }

  /// Opens the reader where it was last left (or at a deep-linked passage),
  /// and saves each new place.
  ReaderController _openReader() {
    final place = ReadingPlace.load(widget.store);
    _savedPlace = place;
    final initial = widget.deepLinks?.pending;
    if (initial is PassageDeepLink) {
      widget.deepLinks!.take();
      final church = initial.church;
      if (church != null &&
          _churchStore.connection?.input.toLowerCase() !=
              church.toLowerCase()) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _promptConnectChurch(church);
        });
      }
      final controller = ReaderController(
        loader: widget.bibleLoader,
        installedLoader: widget.swordStore?.loadBible,
        translation: initial.translation ?? place?.translation ?? defaultBible,
        book: initial.passage.book,
        chapter: initial.passage.chapter,
        compareWith: place?.compareWith,
      );
      if (!initial.passage.isWholeChapter) {
        controller.openPassage(initial.passage);
      }
      return controller..addListener(_savePlace);
    }
    return ReaderController(
      loader: widget.bibleLoader,
      installedLoader: widget.swordStore?.loadBible,
      translation: place?.translation ?? defaultBible,
      book: place?.book,
      chapter: place?.chapter ?? 1,
      compareWith: place?.compareWith,
    )..addListener(_savePlace);
  }

  /// Leaves an installed Bible that was just uninstalled: the reader goes
  /// back to its bundled Bible, and split view beside it is turned off.
  void _dropUninstalledBibles() {
    final store = widget.swordStore;
    if (store == null) return;
    if (_reader.customTranslation case final c? when !store.isInstalled(c.id)) {
      _reader.setTranslation(_reader.translation);
    }
    // Checked after the translation: switching it can move the uninstalled
    // Bible into split view.
    if (_reader.customCompareWith case final c? when !store.isInstalled(c.id)) {
      _reader.setSwordCompareWith(null);
    }
  }

  void _handlePendingLink() {
    if (!mounted) return;
    final link = widget.deepLinks?.take();
    if (link == null) return;
    _openDeepLink(link);
  }

  void _handleWaitingAnnotationLink() {
    if (!mounted || !widget.annotations.isLoaded) return;
    final link = _waitingForAnnotations;
    if (link == null) return;
    _waitingForAnnotations = null;
    _openDeepLink(link);
  }

  void _openDeepLink(DeepLink link) {
    switch (link) {
      case PassageDeepLink(:final passage, :final translation, :final church):
        if (translation != null) _reader.setTranslation(translation);
        _reader.openPassage(passage);
        Navigator.of(context).popUntil((route) => route.isFirst);
        if (church != null &&
            _churchStore.connection?.input.toLowerCase() !=
                church.toLowerCase()) {
          _promptConnectChurch(church);
        }
      case PadDeepLink(:final padId):
        if (!widget.annotations.isLoaded) {
          _waitingForAnnotations = link;
          return;
        }
        Navigator.of(context).popUntil((route) => route.isFirst);
        final pad = widget.annotations.pad(padId);
        if (pad == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('That study pad is not on this device.'),
            ),
          );
          return;
        }
        unawaited(
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => StudyPadPage(
                annotations: widget.annotations,
                padId: pad.id,
                bible: _reader.text,
                onOpen: _reader.openPassage,
              ),
            ),
          ),
        );
      case NoteDeepLink(:final verse):
        if (!widget.annotations.isLoaded) {
          _waitingForAnnotations = link;
          return;
        }
        Navigator.of(context).popUntil((route) => route.isFirst);
        _reader.openPassage(Passage.verses(verse));
        final mark = widget.annotations[verse];
        if (mark == null || !mark.hasNote) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('No note for ${verse.label} on this device.'),
            ),
          );
          return;
        }
        unawaited(_openNoteDialog(verse, mark.note));
    }
  }

  void _promptConnectChurch(String slug) {
    if (!_sitesShown) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Connect to church "$slug"?'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () =>
                unawaited(_openChurch(context, initialInput: slug)),
          ),
        ),
      );
  }

  Future<void> _openNoteDialog(VerseRef verse, String initial) async {
    final edited = await showDialog<String>(
      context: context,
      builder: (_) => NoteDialog(title: verse.label, initial: initial),
    );
    if (edited != null) widget.annotations.setNote(verse, edited);
  }

  void _savePlace() {
    final place = ReadingPlace(
      _reader.translation,
      _reader.book,
      _reader.chapter,
      compareWith: _reader.compareWith,
    );
    if (_reader.customTranslation case final sword?) {
      widget.settings.noteSwordBibleUsed(sword.id);
    } else {
      widget.settings.noteBibleUsed(_reader.translation);
    }
    widget.settings.noteChapterRead(
      ChapterPlace(_reader.book, _reader.chapter),
    );
    if (place == _savedPlace) return;
    _savedPlace = place;
    unawaited(place.save(widget.store));
  }

  void _reloadPlace() {
    _churchStore.reload();
    _sermonNotes.reload();
    final place = ReadingPlace.load(widget.store);
    if (place == null || place == _savedPlace) return;
    _savedPlace = place;
    _reader
      ..setTranslation(place.translation)
      ..setCompareWith(place.compareWith)
      ..goTo(place.book, place.chapter);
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
    widget.pages?.unsubscribe(this);
    _fullScreen.dispose();
    widget.deepLinks?.removeListener(_handlePendingLink);
    widget.annotations.removeListener(_handleWaitingAnnotationLink);
    widget.swordStore?.removeListener(_dropUninstalledBibles);
    _readAloud.dispose();
    _studyPane.dispose();
    _churchStore.dispose();
    _sermonNotes.dispose();
    _reader
      ..removeListener(_savePlace)
      ..dispose();
    super.dispose();
  }

  Future<List<ReadingPlan>> _loadAllPlans() async {
    final bundled = await (widget.planLoader ?? loadBundledPlans)();
    final churchPlan = _churchStore.readingPlan;
    if (churchPlan == null) return bundled;
    return [
      churchPlan,
      for (final p in bundled)
        if (p.id != churchPlan.id) p,
    ];
  }

  Future<void> _openChurch(BuildContext context, {String? initialInput}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChurchPage(
            churchStore: _churchStore,
            sermonNotes: _sermonNotes,
            client: widget.churchClient,
            initialInput: initialInput,
            onOpenPassage: _reader.openPassage,
          ),
        ),
      );

  Future<void> _openToday(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TodayPage(
        progress: widget.plans,
        loader: _loadAllPlans,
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
        swordStore: widget.swordStore,
        onOpenDownloads: () => unawaited(_openDownloads(context)),
        onOpenPassage: (context, passage) {
          _reader.openPassage(passage);
          Navigator.of(context).popUntil((route) => route.isFirst);
        },
      ),
    ),
  );

  Future<void> _openDownloads(BuildContext context) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DownloadDocumentsPage(
            swordStore: widget.swordStore,
            repository: widget.swordRepository,
          ),
        ),
      );

  Future<void> _openCommentaries(BuildContext context, VerseRef ref) {
    final store = widget.swordStore;
    if (store == null) return Future<void>.value();
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CommentaryPage(
          swordStore: store,
          initialVerse: ref,
          onOpenDownloads: () => unawaited(_openDownloads(context)),
        ),
      ),
    );
  }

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

  Future<void> _openBackup(BuildContext context) {
    final service = BackupService(
      store: widget.store,
      settings: widget.settings,
      annotations: widget.annotations,
      memory: widget.memory,
      plans: widget.plans,
      reminder: widget.reminder,
      onSettingsRestored: _reloadPlace,
    );
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BackupPage(
          service: service,
          fileIO: widget.backupFileIO ?? const DeviceBackupFileIO(),
          swordStore: widget.swordStore,
        ),
      ),
    );
  }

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
    final extras = widget.swordStore?.installedBibles ?? const <SwordConf>[];
    if (extras.isEmpty) {
      final choice = await BiblePicker.show(
        context,
        current: _reader.translation,
        recent: widget.settings.recentBibles,
      );
      if (choice != null) _reader.setTranslation(choice);
      return;
    }
    final choice = await BiblePicker.showWithExtras(
      context,
      current: _reader.translation,
      currentSwordId: _reader.customTranslation?.id,
      recent: widget.settings.recentBibles,
      recentKeys: widget.settings.recentBibleKeys,
      extraBibles: extras,
    );
    if (choice == null) return;
    if (choice.bundled case final b?) {
      _reader.setTranslation(b);
    } else if (choice.sword case final s?) {
      _reader.setSwordTranslation(s);
    }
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
      onChurch: _sitesShown ? () => go(_openChurch) : null,
      onBackup: () => go(_openBackup),
      onSettings: () => go(_openSettings),
      onDownloads: () => go(_openDownloads),
      onCopyrights: () => go(
        (context) => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CopyrightsPage(swordStore: widget.swordStore),
          ),
        ),
      ),
      onPrivacy: () => go(
        (context) => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const PrivacyPage())),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tablets keep the side menu open beside the reader.
    final wide = showsMenuPanel(context);
    final reader = ReaderPage(
      key: _readerKey,
      controller: _reader,
      settings: widget.settings,
      annotations: widget.annotations,
      readAloud: _readAloud,
      studyPane: _studyPane,
      fullScreen: _fullScreen,
      onMemorize: (ref) {
        widget.memory.add(ref);
        unawaited(_openMemorize(context, ref));
      },
      onOriginal: (book, chapter) =>
          unawaited(_openOriginal(context, book, chapter)),
      onCommentaries: widget.swordStore == null
          ? null
          : (ref) => unawaited(_openCommentaries(context, ref)),
      swordStore: widget.swordStore,
      onStudy: () => unawaited(_openStudy(context)),
      onToday: () => unawaited(_openToday(context)),
      interlinearLoader: widget.interlinearLoader,
      crossReferenceLoader: widget.crossReferenceLoader,
      strongsLoader: widget.strongsLoader,
      lexiconLoader: widget.lexiconLoader,
      onFindVerses: _findVerses,
      drawer: wide
          ? null
          : Builder(builder: (context) => _menu(context, permanent: false)),
    );
    return ListenableBuilder(
      listenable: _fullScreen,
      builder: (context, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide && !_fullScreen.isOn) ...[
            Builder(builder: (context) => _menu(context, permanent: true)),
            const VerticalDivider(width: 1),
          ],
          Expanded(child: reader),
        ],
      ),
    );
  }
}
