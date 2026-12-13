// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'annotations/annotations.dart';
import 'backup/backup.dart';
import 'backup/backup_files.dart';
import 'backup/backup_service.dart';
import 'backup/google_drive_backup.dart';
import 'backup/google_drive_client.dart';
import 'backup/google_drive_config.dart';
import 'church/church_client.dart';
import 'home_page.dart';
import 'links/deep_link.dart';
import 'memorize/memory_verses.dart';
import 'plans/plan_progress.dart';
import 'plans/plans_page.dart';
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
    this.backupFileIO,
    this.googleDriveClient,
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

  /// Deep link opened when the app starts; null checks the platform's initial
  /// route. Tests pass a link string directly.
  final String? initialLink;

  /// Saves, shares and reads backup files; null uses the device's file picker.
  final BackupFileIO? backupFileIO;

  /// Optional Google Drive client; null uses the build's OAuth configuration.
  final GoogleDriveClient? googleDriveClient;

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
  late final PlanProgressStore _plans = PlanProgressStore(_store);
  late final DailyReminder _reminder = DailyReminder(
    _store,
    widget.reminderScheduler ?? MemoryReminderScheduler(),
  );
  late final Annotations _annotations = Annotations(
    widget.annotationStore ?? MemoryAnnotationStore(),
  );
  late final GoogleDriveBackup _driveBackup = GoogleDriveBackup(
    client:
        widget.googleDriveClient ??
        GoogleDriveClient(config: GoogleDriveConfig.fromEnvironment()),
    store: _store,
    annotations: _annotations,
    memory: _memory,
    plans: _plans,
    settings: _settings,
    snapshotBuilder: _exportSnapshot,
  );
  late final SwordModuleStore _swordStore =
      widget.swordStore ?? MemorySwordModuleStore();
  final DeepLinkController _deepLinks = DeepLinkController();

  Backup _exportSnapshot() => BackupService(
    store: _store,
    settings: _settings,
    annotations: _annotations,
    memory: _memory,
    plans: _plans,
    reminder: _reminder,
  ).exportSnapshot();

  AccentChoice? _cachedAccent;
  late ThemeData _lightTheme;
  late ThemeData _darkTheme;

  void _ensureThemes(AccentChoice accent) {
    if (_cachedAccent == accent) return;
    _cachedAccent = accent;
    _lightTheme = buildTheme(
      brightness: Brightness.light,
      accent: accent.color,
    );
    _darkTheme = buildTheme(brightness: Brightness.dark, accent: accent.color);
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
    unawaited(_annotations.load().then((_) => _driveBackup.init()));
    if (_reminder.enabled) unawaited(_reminder.sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_driveBackup.syncIfDue());
    }
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final link = DeepLink.tryParseUri(routeInformation.uri);
    if (link == null) return false;
    _deepLinks.dispatch(link);
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _driveBackup.dispose();
    _deepLinks.dispose();
    _settings.dispose();
    _annotations.dispose();
    _memory.dispose();
    _plans.dispose();
    _reminder.dispose();
    super.dispose();
  }

  Widget _home() => HomePage(
    store: _store,
    settings: _settings,
    annotations: _annotations,
    memory: _memory,
    plans: _plans,
    reminder: _reminder,
    deepLinks: _deepLinks,
    backupFileIO: widget.backupFileIO,
    driveBackup: _driveBackup,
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
        _ensureThemes(_settings.accent);
        return MaterialApp(
          title: appTitle,
          debugShowCheckedModeBanner: false,
          theme: _lightTheme,
          darkTheme: _darkTheme,
          themeMode: _settings.themeMode,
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
