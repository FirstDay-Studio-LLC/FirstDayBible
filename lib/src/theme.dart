// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

/// The accent colour used until the reader picks their own.
const Color defaultAccent = Color(0xFF2E5E8C);

/// Builds the app theme for one brightness from an accent colour.
ThemeData buildTheme({
  required Brightness brightness,
  Color accent = defaultAccent,
}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    // Top bars keep one colour: no tint when text scrolls under them.
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
