// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'ai/ai_account.dart';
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
import 'progress/chapters_read.dart';
import 'progress/progress_page.dart';
import 'reader/bible_picker.dart';
import 'reader/full_screen.dart';
import 'reader/history_page.dart';
import 'reader/read_aloud.dart';
import 'reader/reader_controller.dart';
import 'reader/reader_page.dart';
import 'reader/reader_windows.dart';
import 'reader/tilt_scroll.dart';
import 'reader/windows_area.dart';
import 'reader/workspaces.dart';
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
    required this.chapters,
    required this.ai,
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
    this.tilt,
  });

  /// Scrolls the text by tilting; null uses the device's motion sensor.
  final TiltScroll? tilt;

  /// Says verses out loud; null uses the phone's text to speech.
  final Speaker? speaker;

  /// Bookmarks, highlights and notes.
  final Annotations annotations;

  /// Verses being learned by heart.
  final MemoryVerses memory;

  /// The reading plans being followed.
  final PlanProgressStore plans;

  /// The reader's own AI.
  final AiAccount ai;

  /// The chapters marked as read.
  final ChaptersRead chapters;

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
  late final SharedBibles _bibles = SharedBibles(
    widget.bibleLoader ?? loadBundledBibleInBackground,
    widget.swordStore?.loadBible,
  );
  late final ReaderWindows _windows = _openWindows();

  /// The active window, which the menus and other pages act on.
  ReaderController get _reader => _windows.active.controller;
  late final ChurchStore _churchStore = ChurchStore(widget.store);
  late final SermonNotesStore _sermonNotes = SermonNotesStore(widget.store);

  /// My Church is shown when FirstDay Sites is switched on, or when a church
  /// client is given (tests).
  bool get _sitesShown => kSitesEnabled || widget.churchClient != null;
  final StudyPane _studyPane = StudyPane();
  final FullScreen _fullScreen = FullScreen();
  late final TiltScroll _tilt = widget.tilt ?? TiltScroll();
  late final Workspaces _workspaces = Workspaces(widget.store);

  /// Whether the installed Bible last read is still to be opened again.
  bool _reopenInstalled = true;

  /// Keeps the reader (and where it is scrolled to) when a tablet turns and
  /// the side menu panel comes or goes.
  final GlobalKey _readerKey = GlobalKey(debugLabel: 'reader');
  ReadingPlace? _savedPlace;
  DeepLink? _waitingForAnnotations;
  late final ReadAloud _readAloud = ReadAloud(
    reader: _reader,
    speaker: widget.speaker ?? DeviceSpeaker(),
    speed: () => widget.settings.readAloudSpeed,
    onNoVoice: _sayNoVoice,
  );

  void _sayNoVoice() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            "This device has no voice for this Bible's language. You can add "
            "voices in the device's text to speech settings.",
          ),
        ),
      );
  }

  @override
  void initState() {
    super.initState();
    widget.deepLinks?.addListener(_handlePendingLink);
    widget.annotations.addListener(_handleWaitingAnnotationLink);
    _tilt.addListener(_tiltChanged);
    if (widget.deepLinks?.pending case PassageDeepLink(translation: _?)) {
      _reopenInstalled = false;
    }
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
  void didPushNext() {
    _fullScreen.covered = true;
    _tilt.stop();
  }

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

  /// Opens the windows that were open when the app was closed.
  ReaderWindows _openWindows() {
    final first = _openReader();
    final windows = ReaderWindows(first);
    final saved = widget.store.values[SettingKeys.windows];
    if (saved is String) {
      final states = WindowState.parseAll(saved.split('\n'));
      final active = states.indexWhere((s) => s.active);
      if (states.length > 1 && active >= 0) {
        windows.reset([
          for (final (i, s) in states.indexed)
            (_known(s), i == active ? first : _controllerFor(s)),
        ], active: active);
      }
    }
    return windows..addListener(_windowsChanged);
  }

  /// [state] without a commentary that is no longer installed.
  WindowState _known(WindowState state) =>
      state.commentary == null ||
          (widget.swordStore?.isInstalled(state.commentary!) ?? false)
      ? state
      : WindowState(
          place: state.place,
          bible: state.bible,
          compare: state.compare,
          pinned: state.pinned,
          shown: state.shown,
          together: state.together,
          active: state.active,
        );

  ReaderController _controllerFor(WindowState state) {
    final bible = _bibleFor(state.bible);
    final compare = state.compare == null ? null : _bibleFor(state.compare!);
    return ReaderController(
      loader: _bibles.bundled,
      installedLoader: widget.swordStore == null ? null : _bibles.installed,
      translation: bible?.bundled ?? defaultBible,
      customTranslation: bible?.sword,
      book: state.place.book,
      chapter: state.place.chapter,
      compareWith: compare?.bundled,
      customCompareWith: compare?.sword,
    );
  }

  WindowState _stateOf(ReaderWindow w) {
    final c = w.controller;
    return WindowState(
      place: ChapterPlace(c.book, c.chapter),
      bible: _bibleKey(c.translation, c.customTranslation),
      compare: _compareKey(c),
      commentary: w.commentary,
      pinned: w.pinned,
      shown: w.shown,
      together: w.together,
      active: w == _windows.active,
    );
  }

  List<String> _windowStates() => _windows.all.length < 2
      ? const []
      : [for (final w in _windows.all) _stateOf(w).encode()];

  void _newWindow() {
    if (_windows.isFull) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('$maxWindows windows is the most there can be.'),
          ),
        );
      return;
    }
    final at = _reader.topVerse;
    _windows.add(_controllerFor(_stateOf(_windows.active))..follow(at));
  }

  /// Opens a link tapped in [from], in the unpinned window if [from] is
  /// pinned.
  void _openLink(ReaderWindow from, Passage passage) {
    final target = _windows.linkTarget(from);
    if (target != _windows.active || !_windows.visible.contains(target)) {
      _windows.show(target);
    }
    target.controller.openPassage(passage);
  }

  void _windowsChanged() {
    _savePlace();
    // A window that was closed is no longer read.
    if (!_windows.all.any((w) => w.controller == _readAloud.reader)) {
      _readAloud.use(_reader);
    }
    final states = _windowStates().join('\n');
    if (states == (widget.store.values[SettingKeys.windows] ?? '')) return;
    unawaited(widget.store.setString(SettingKeys.windows, states));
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
        loader: _bibles.bundled,
        installedLoader: widget.swordStore == null ? null : _bibles.installed,
        translation: initial.translation ?? place?.translation ?? defaultBible,
        book: initial.passage.book,
        chapter: initial.passage.chapter,
        compareWith: place?.compareWith,
      );
      if (!initial.passage.isWholeChapter) {
        controller.openPassage(initial.passage);
      }
      _openInstalledAgain(controller);
      return controller;
    }
    final controller = ReaderController(
      loader: _bibles.bundled,
      installedLoader: widget.swordStore == null ? null : _bibles.installed,
      translation: place?.translation ?? defaultBible,
      book: place?.book,
      chapter: place?.chapter ?? 1,
      compareWith: place?.compareWith,
    );
    _openInstalledAgain(controller);
    return controller;
  }

  /// Leaves an installed Bible that was just uninstalled: the reader goes
  /// back to its bundled Bible, and split view beside it is turned off.
  void _dropUninstalledBibles() {
    final store = widget.swordStore;
    if (store == null) return;
    _openInstalledAgain(_reader);
    _bibles.forget((id) => store.isInstalled(id) && !_installedAnew(id));
    for (final w in _windows.all) {
      w.controller.forgetInstalled(
        (id) => store.isInstalled(id) && !_installedAnew(id),
      );
    }
    _installCounts = {
      for (final m in store.installedModules) m.id: store.installCount(m.id),
    };
    for (final w in _windows.all) {
      _dropUninstalled(w, store);
    }
  }

  /// How often each module had been installed when last looked.
  Map<String, int> _installCounts = {};

  bool _installedAnew(String id) =>
      widget.swordStore!.installCount(id) != (_installCounts[id] ?? 0);

  void _dropUninstalled(ReaderWindow window, SwordModuleStore store) {
    if (window.commentary case final id? when !store.isInstalled(id)) {
      _windows.setCommentary(window, null);
    }
    final reader = window.controller;
    if (reader.customTranslation case final c? when !store.isInstalled(c.id)) {
      reader.setTranslation(reader.translation);
    }
    // Checked after the translation: switching it can move the uninstalled
    // Bible into split view.
    if (reader.customCompareWith case final c? when !store.isInstalled(c.id)) {
      reader.setSwordCompareWith(null);
    }
  }

  /// Goes back to the installed Bibles that were being read when the app was
  /// closed, once the list of installed modules is known.
  void _openInstalledAgain(ReaderController reader) {
    final store = widget.swordStore;
    if (!_reopenInstalled || store == null || !store.isLoaded) return;
    _reopenInstalled = false;
    SwordConf? saved(String key) {
      final id = widget.store.values[key];
      return id is String ? store.moduleById(id) : null;
    }

    final bible = saved(SettingKeys.installedBible);
    final compare = saved(SettingKeys.installedCompare);
    if (bible != null) reader.setSwordTranslation(bible);
    if (compare != null) {
      reader.setSwordCompareWith(compare);
    } else if (bible != null && reader.compareWithId == null) {
      // Split view beside the bundled Bible that was read before this one: it
      // was left out, as if it were beside itself.
      final beside = widget.store.values[SettingKeys.compareWith];
      if (beside is String) reader.setCompareWith(_bibleFor(beside)?.bundled);
    }
  }

  void _tiltChanged() {
    if (!_tilt.failed || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text("This device can't tell when it is tilted."),
        ),
      );
  }

  static String _bibleKey(BundledBible bible, SwordConf? installed) =>
      installed == null
      ? bible.abbreviation
      : '${AppSettings.swordRecentPrefix}${installed.id}';

  /// The Bible saved as [key]; null when it is no longer on the device.
  BiblePickerChoice? _bibleFor(String key) {
    const prefix = AppSettings.swordRecentPrefix;
    if (key.startsWith(prefix)) {
      final conf = widget.swordStore?.moduleById(key.substring(prefix.length));
      return conf == null ? null : BiblePickerChoice.sword(conf);
    }
    final bible = BundledBible.values
        .where((b) => b.abbreviation == key)
        .firstOrNull;
    return bible == null ? null : BiblePickerChoice.bundled(bible);
  }

  static String? _compareKey(ReaderController c) =>
      switch (c.customCompareWith) {
        final installed? => _bibleKey(c.translation, installed),
        null => c.compareWith?.abbreviation,
      };

  WorkspaceView _view() {
    return WorkspaceView(
      place: ChapterPlace(_reader.book, _reader.chapter),
      bible: _bibleKey(_reader.translation, _reader.customTranslation),
      compare: _compareKey(_reader),
      windows: _windowStates(),
      text: widget.settings.view,
    );
  }

  void _showView(WorkspaceView view) {
    final states = WindowState.parseAll(view.windows);
    final active = states.indexWhere((s) => s.active);
    final reader = _reader;
    if (states.length > 1 && active >= 0) {
      _windows.reset([
        for (final (i, s) in states.indexed)
          (_known(s), i == active ? reader : _controllerFor(s)),
      ], active: active);
    } else if (_windows.all.length > 1) {
      _windows.reset([(_stateOf(_windows.active), reader)], active: 0);
    }
    // Off first: switching to the Bible in split view would swap the two.
    _reader.setCompareWith(null);
    if (_bibleFor(view.bible) case final bible?) _reader.read(bible);
    if (view.compare case final key?) {
      switch (_bibleFor(key)) {
        case BiblePickerChoice(:final sword?):
          _reader.setSwordCompareWith(sword);
        case BiblePickerChoice(:final bundled?):
          _reader.setCompareWith(bundled);
        case _:
          break;
      }
    }
    _reader.goTo(view.place.book, view.place.chapter);
    widget.settings.applyView(view.text);
  }

  Future<void> _openWorkspaces() => WorkspacesSheet.show(
    context,
    workspaces: _workspaces,
    now: _view,
    onOpen: _showView,
  );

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
    // Until the installed Bibles are open again, the saved ones stay.
    if (!_reopenInstalled) {
      _saveInstalled(SettingKeys.installedBible, _reader.customTranslation);
      _saveInstalled(SettingKeys.installedCompare, _reader.customCompareWith);
    }
    if (place == _savedPlace) return;
    _savedPlace = place;
    unawaited(place.save(widget.store));
  }

  void _saveInstalled(String key, SwordConf? installed) {
    if (widget.store.values[key] == installed?.id) return;
    unawaited(
      installed == null
          ? widget.store.remove(key)
          : widget.store.setString(key, installed.id),
    );
  }

  void _reloadPlace() {
    _churchStore.reload();
    _sermonNotes.reload();
    _workspaces.reload();
    widget.chapters.reload();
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
    _windows.removeListener(_windowsChanged);
    _fullScreen.dispose();
    _tilt
      ..removeListener(_tiltChanged)
      ..dispose();
    _workspaces.dispose();
    widget.deepLinks?.removeListener(_handlePendingLink);
    widget.annotations.removeListener(_handleWaitingAnnotationLink);
    widget.swordStore?.removeListener(_dropUninstalledBibles);
    _readAloud.dispose();
    _studyPane.dispose();
    _churchStore.dispose();
    _sermonNotes.dispose();
    _windows.dispose();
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

  Future<void> _openCommentaries(
    BuildContext context,
    VerseRef ref, {
    String? only,
  }) {
    final store = widget.swordStore;
    if (store == null) return Future<void>.value();
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CommentaryPage(
          swordStore: store,
          initialVerse: ref,
          only: only,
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

  Future<void> _openProgress(BuildContext context) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => ProgressPage(
            chapters: widget.chapters,
            memory: widget.memory,
            plans: widget.plans,
            onOpen: (book, chapter) {
              _reader.goTo(book, chapter);
              Navigator.of(context).pop();
            },
            onMemoryVerses: () => unawaited(_openMemoryVerses(context)),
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

  Future<void> _openSettings(BuildContext context) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SettingsPage(
            settings: widget.settings,
            reminder: widget.reminder,
            ai: widget.ai,
          ),
        ),
      );

  Future<void> _chooseBible(BuildContext context) => BiblePicker.choose(
    context,
    controller: _reader,
    settings: widget.settings,
    store: widget.swordStore,
  );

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
      onReadAloud: () => now(
        () => _readAloud
          ..use(_reader)
          ..start(),
      ),
      onBookmarks: () => go(_openMarks),
      onStudyPads: () => go(_openPads),
      onMemoryVerses: () => go(_openMemoryVerses),
      onDailyReading: () => go(_openToday),
      onStudyTools: () => go(_openStudy),
      onProgress: () => go(_openProgress),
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

    /// The reader with its bars around [body], or with [window] just the
    /// text of that window.
    ReaderPage page({ReaderWindow? window, Widget? body}) => ReaderPage(
      key: window == null ? _readerKey : null,
      controller: window?.controller ?? _reader,
      body: body,
      tilt: window == null || window == _windows.active ? _tilt : null,
      onLink: (passage) => _openLink(window ?? _windows.active, passage),
      onNewWindow: _newWindow,
      ai: widget.ai,
      settings: widget.settings,
      annotations: widget.annotations,
      readAloud: _readAloud,
      studyPane: _studyPane,
      fullScreen: _fullScreen,
      onWorkspaces: () => unawaited(_openWorkspaces()),
      chapters: widget.chapters,
      onMemorize: (ref) {
        widget.memory.add(ref);
        unawaited(_openMemorize(context, ref));
      },
      onOriginal: (book, chapter) =>
          unawaited(_openOriginal(context, book, chapter)),
      onCommentaries: widget.swordStore == null
          ? null
          : (ref, {only}) =>
                unawaited(_openCommentaries(context, ref, only: only)),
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
    final reader = ListenableBuilder(
      listenable: _windows,
      builder: (context, _) => page(
        body: ListenableBuilder(
          listenable: Listenable.merge([_fullScreen, widget.settings]),
          builder: (context, _) => WindowsArea(
            windows: _windows,
            store: widget.swordStore,
            textSize: widget.settings.textSize,
            showBars: !_fullScreen.isOn,
            buildText: (window) => ReaderText(page(window: window)),
          ),
        ),
      ),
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
