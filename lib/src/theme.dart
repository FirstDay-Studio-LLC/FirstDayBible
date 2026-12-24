// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

/// The accent colour used until the reader picks their own.
const Color defaultAccent = Color(0xFF2E5E8C);

/// Builds the app theme for one brightness from an accent colour. With
/// [black], a dark theme has an absolute black background; menus, sheets and
/// cards stay very dark grey so their edges can be seen.
ThemeData buildTheme({
  required Brightness brightness,
  Color accent = defaultAccent,
  bool black = false,
}) {
  var scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness);
  final pureBlack = black && brightness == Brightness.dark;
  if (pureBlack) {
    scheme = scheme.copyWith(
      surface: Colors.black,
      surfaceDim: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF0E0E0E),
      surfaceContainer: const Color(0xFF141414),
      surfaceContainerHigh: const Color(0xFF1C1C1C),
      surfaceContainerHighest: const Color(0xFF262626),
    );
  }
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    // Top bars keep one colour: no tint when text scrolls under them.
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    navigationBarTheme: pureBlack
        ? const NavigationBarThemeData(backgroundColor: Colors.black)
        : null,
  );
}
