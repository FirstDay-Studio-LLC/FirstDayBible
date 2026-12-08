// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'chapter_guide.dart';

/// Loads the guide packs the app can show.
typedef GuideLoader = Future<GuideLibrary> Function();

/// Guide packs bundled with the app, as asset paths.
///
/// Empty until summaries and quizzes have been reviewed by a person: only
/// reviewed content ships. Add a pack here (and its folder under `assets:`
/// in pubspec.yaml) once it is ready.
const List<String> bundledGuidePacks = [];

/// Loads every pack in [paths] (default [bundledGuidePacks]). A pack that
/// is missing or not valid is left out, so one bad file never stops the
/// Today tab from working.
Future<GuideLibrary> loadBundledGuides({
  AssetBundle? bundle,
  List<String> paths = bundledGuidePacks,
  bool includeDrafts = showDraftGuides,
}) async {
  if (paths.isEmpty) return GuideLibrary.empty();
  final packs = <GuidePack>[];
  for (final path in paths) {
    try {
      final text = await (bundle ?? rootBundle).loadString(path);
      packs.add(GuidePack.parse(text));
    } on GuidePackFormatException {
      continue;
    } on FlutterError {
      continue;
    }
  }
  return GuideLibrary(packs, includeDrafts: includeDrafts);
}
