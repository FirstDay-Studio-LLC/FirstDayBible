// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import 'home_page.dart';
import 'reader/reader_controller.dart';
import 'settings/app_settings.dart';
import 'settings/settings_store.dart';
import 'theme.dart';

/// The app's name as shown to people.
const String appTitle = 'FirstDay Bible';

/// Root widget. Follows the phone's light or dark setting until the reader
/// picks one.
class FirstDayBibleApp extends StatefulWidget {
  const FirstDayBibleApp({super.key, this.store, this.bibleLoader});

  /// Where settings and the last place read are saved; null keeps them in
  /// memory only.
  final SettingsStore? store;

  /// Loads Bible text; null uses the bundled files.
  final BibleLoader? bibleLoader;

  @override
  State<FirstDayBibleApp> createState() => _FirstDayBibleAppState();
}

class _FirstDayBibleAppState extends State<FirstDayBibleApp> {
  late final SettingsStore _store = widget.store ?? MemorySettingsStore();
  late final AppSettings _settings = AppSettings(_store);

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => MaterialApp(
        title: appTitle,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(
          brightness: Brightness.light,
          accent: _settings.accent.color,
        ),
        darkTheme: buildTheme(
          brightness: Brightness.dark,
          accent: _settings.accent.color,
        ),
        themeMode: _settings.themeMode,
        home: HomePage(
          store: _store,
          settings: _settings,
          bibleLoader: widget.bibleLoader,
        ),
      ),
    );
  }
}
