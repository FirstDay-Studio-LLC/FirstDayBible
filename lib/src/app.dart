// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import 'home_page.dart';
import 'theme.dart';

/// The app's name as shown to people.
const String appTitle = 'FirstDay Bible';

/// Root widget. Follows the phone's light or dark setting by default.
class FirstDayBibleApp extends StatelessWidget {
  const FirstDayBibleApp({super.key, this.themeMode = ThemeMode.system});

  /// Light, dark or the phone's setting.
  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appTitle,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brightness: Brightness.light),
      darkTheme: buildTheme(brightness: Brightness.dark),
      themeMode: themeMode,
      home: const HomePage(),
    );
  }
}
