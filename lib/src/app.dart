// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'ai/ai_account.dart';
import 'ai/ai_client.dart';
import 'annotations/annotations.dart';
import 'backup/backup_files.dart';
import 'church/church_client.dart';
import 'home_page.dart';
import 'links/deep_link.dart';
import 'memorize/memory_verses.dart';
import 'plans/plan_progress.dart';
import 'plans/plans_page.dart';
import 'progress/chapters_read.dart';
import 'reader/read_aloud.dart';
import 'reader/reader_controller.dart';
import 'reminder/daily_reminder.dart';
import 'settings/app_settings.dart';
import 'settings/settings_store.dart';
import 'study/cross_references.dart' show CrossReferenceLoader;
import 'study/dictionary.dart' show DictionaryLoader;
import 'study/interlinear.dart';
import 'study/lexicon.dart';
import 'study/tagged_text.dart' show TaggedTextLoader;
import 'sword/sword_repository.dart';
import 'theme.dart';

/// The app's name as shown to people.
const String appTitle = 'FirstDay Bible';

/// Root widget. Follows the phone's light or dark setting until the reader
/// picks one.
class FirstDayBibleApp extends StatefulWidget {
  const FirstDayBibleApp({
    super.key,
    this.store,
    this.annotationStore,
    this.bibleLoader,
    this.planLoader,
    this.lexiconLoader,
    this.interlinearLoader,
    this.crossReferenceLoader,
    this.strongsLoader,
    this.dictionaryLoader,
    this.speaker,
    this.reminderScheduler,
    this.initialLink,
    this.aiKeys,
    this.aiClient = const AiClient(),
    this.backupFileIO,
    this.swordStore,
    this.swordRepository,
    this.churchClient,
  });

  /// Installed SWORD modules store; null uses an empty in-memory store.
  final SwordModuleStore? swordStore;

  /// SWORD repository browser/installer client; null uses defaults.
  final SwordRepositoryClient? swordRepository;

  /// FirstDay Sites church client for sermons and reading plans.
  final ChurchClient? churchClient;

  /// Keeps the keys to the reader's own AI; null keeps them in memory only.
  final AiKeyStore? aiKeys;

  /// Talks to the reader's own AI.
  final AiClient aiClient;

  /// Deep link opened when the app starts; null checks the platform's initial
  /// route. Tests pass a link string directly.
  final String? initialLink;

  /// Saves, shares and reads backup files; null uses the device's file picker.
  final BackupFileIO? backupFileIO;

  /// Shows the daily reading reminder; null only remembers it (for tests).
  final ReminderScheduler? reminderScheduler;

  /// Says verses out loud; null uses the phone's text to speech.
  final Speaker? speaker;

  /// Where settings and the last place read are saved; null keeps them in
  /// memory only.
  final SettingsStore? store;

  /// Where bookmarks, highlights and notes are saved; null keeps them in
  /// memory only.
  final AnnotationStore? annotationStore;

  /// Loads Bible text; null uses the bundled files.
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
  State<FirstDayBibleApp> createState() => _FirstDayBibleAppState();
}

class _FirstDayBibleAppState extends State<FirstDayBibleApp>
    with WidgetsBindingObserver {
  late final SettingsStore _store = widget.store ?? MemorySettingsStore();
  late final AppSettings _settings = AppSettings(_store);
  late final MemoryVerses _memory = MemoryVerses(_store);
  late final PlanProgressStore _plans = PlanProgressStore(
    _store,
    onRead: _chapters.addPassages,
  );
  late final ChaptersRead _chapters = ChaptersRead(_store);
  late final AiAccount _ai = AiAccount(
    _store,
    widget.aiKeys ?? MemoryAiKeyStore(),
    client: widget.aiClient,
  );
  late final DailyReminder _reminder = DailyReminder(
    _store,
    widget.reminderScheduler ?? MemoryReminderScheduler(),
  );
  late final Annotations _annotations = Annotations(
    widget.annotationStore ?? MemoryAnnotationStore(),
  );
  late final SwordModuleStore _swordStore =
      widget.swordStore ?? MemorySwordModuleStore();
  final DeepLinkController _deepLinks = DeepLinkController();

  /// Tells the reader when another page covers it.
  final RouteObserver<PageRoute<void>> _pages = RouteObserver();

  AccentChoice? _cachedAccent;
  bool? _cachedBlack;
  late ThemeData _lightTheme;
  late ThemeData _darkTheme;

  void _ensureThemes(AccentChoice accent, {required bool black}) {
    if (_cachedAccent == accent && _cachedBlack == black) return;
    _cachedAccent = accent;
    _cachedBlack = black;
    _lightTheme = buildTheme(
      brightness: Brightness.light,
      accent: accent.color,
    );
    _darkTheme = buildTheme(
      brightness: Brightness.dark,
      accent: accent.color,
      black: black,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initial = DeepLink.tryParse(
      widget.initialLink ??
          WidgetsBinding.instance.platformDispatcher.defaultRouteName,
    );
    if (initial != null) _deepLinks.dispatch(initial);
    unawaited(_annotations.load());
    unawaited(removeOldDriveBackupSettings(_store));
    if (_reminder.enabled) unawaited(_reminder.sync());
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final link = DeepLink.tryParseUri(routeInformation.uri);
    if (link != null) _deepLinks.dispatch(link);
    // Also when the link isn't one of ours: the navigator would otherwise
    // open a second reader over this one.
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deepLinks.dispose();
    _settings.dispose();
    _annotations.dispose();
    _memory.dispose();
    _plans.dispose();
    _chapters.dispose();
    _ai.dispose();
    _reminder.dispose();
    super.dispose();
  }

  Widget _home() => HomePage(
    store: _store,
    settings: _settings,
    annotations: _annotations,
    memory: _memory,
    plans: _plans,
    chapters: _chapters,
    ai: _ai,
    reminder: _reminder,
    deepLinks: _deepLinks,
    pages: _pages,
    backupFileIO: widget.backupFileIO,
    swordStore: _swordStore,
    swordRepository: widget.swordRepository,
    churchClient: widget.churchClient,
    bibleLoader: widget.bibleLoader,
    planLoader: widget.planLoader,
    lexiconLoader: widget.lexiconLoader,
    interlinearLoader: widget.interlinearLoader,
    crossReferenceLoader: widget.crossReferenceLoader,
    strongsLoader: widget.strongsLoader,
    dictionaryLoader: widget.dictionaryLoader,
    speaker: widget.speaker,
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        _ensureThemes(_settings.accent, black: _settings.blackBackground);
        return MaterialApp(
          title: appTitle,
          debugShowCheckedModeBanner: false,
          theme: _lightTheme,
          darkTheme: _darkTheme,
          themeMode: _settings.themeMode,
          navigatorObservers: [_pages],
          onGenerateInitialRoutes: (_) => [
            MaterialPageRoute<void>(builder: (_) => _home()),
          ],
          onGenerateRoute: (_) =>
              MaterialPageRoute<void>(builder: (_) => _home()),
        );
      },
    );
  }
}
