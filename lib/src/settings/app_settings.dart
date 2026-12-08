// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/books.dart';
import '../bible/bundled_bibles.dart';
import '../reader/read_aloud.dart';
import '../theme.dart';
import 'settings_store.dart';

/// An accent colour the reader can pick.
enum AccentChoice {
  blue('Blue', defaultAccent),
  teal('Teal', Color(0xFF1F7A72)),
  green('Green', Color(0xFF3B7A2E)),
  amber('Amber', Color(0xFF9A6B12)),
  red('Red', Color(0xFF9C2F2F)),
  purple('Purple', Color(0xFF6A4C9C)),
  slate('Slate', Color(0xFF55606E));

  const AccentChoice(this.label, this.color);

  final String label;
  final Color color;
}

/// Smallest, default and largest Bible text size, in logical pixels.
const double minTextSize = 14;
const double defaultTextSize = 18;
const double maxTextSize = 32;

/// How the app looks: light/dark, accent colour and Bible text size. Each
/// change is saved straight away.
class AppSettings extends ChangeNotifier {
  /// Reads saved settings from [store]. Unknown or broken values fall back
  /// to the defaults.
  AppSettings(this._store)
    : _themeMode = _readEnum(
        _store.values[SettingKeys.themeMode],
        ThemeMode.values,
        ThemeMode.system,
      ),
      _accent = _readEnum(
        _store.values[SettingKeys.accent],
        AccentChoice.values,
        AccentChoice.blue,
      ),
      _textSize = _readTextSize(_store.values[SettingKeys.textSize]),
      _readAloudSpeed = _readEnum(
        _store.values[SettingKeys.readAloudSpeed],
        ReadAloudSpeed.values,
        ReadAloudSpeed.normal,
      );

  final SettingsStore _store;
  ThemeMode _themeMode;
  AccentChoice _accent;
  double _textSize;
  ReadAloudSpeed _readAloudSpeed;

  /// Light, dark or the phone's setting.
  ThemeMode get themeMode => _themeMode;

  /// The accent colour.
  AccentChoice get accent => _accent;

  /// Size of the Bible text, from [minTextSize] to [maxTextSize].
  double get textSize => _textSize;

  /// How fast verses are read aloud.
  ReadAloudSpeed get readAloudSpeed => _readAloudSpeed;

  set readAloudSpeed(ReadAloudSpeed value) {
    if (value == _readAloudSpeed) return;
    _readAloudSpeed = value;
    notifyListeners();
    unawaited(_store.setString(SettingKeys.readAloudSpeed, value.name));
  }

  set themeMode(ThemeMode value) {
    if (value == _themeMode) return;
    _themeMode = value;
    notifyListeners();
    unawaited(_store.setString(SettingKeys.themeMode, value.name));
  }

  set accent(AccentChoice value) {
    if (value == _accent) return;
    _accent = value;
    notifyListeners();
    unawaited(_store.setString(SettingKeys.accent, value.name));
  }

  set textSize(double value) {
    final size = value.roundToDouble().clamp(minTextSize, maxTextSize);
    if (size == _textSize) return;
    _textSize = size;
    notifyListeners();
    unawaited(_store.setInt(SettingKeys.textSize, size.toInt()));
  }

  static T _readEnum<T extends Enum>(Object? saved, List<T> values, T def) {
    if (saved is! String) return def;
    for (final v in values) {
      if (v.name == saved) return v;
    }
    return def;
  }

  static double _readTextSize(Object? saved) {
    if (saved is! int) return defaultTextSize;
    return saved.toDouble().clamp(minTextSize, maxTextSize);
  }
}

/// Where the reader was: a translation, a book and a chapter, and the
/// translation shown beside it in split view, if any.
@immutable
class ReadingPlace {
  const ReadingPlace(
    this.translation,
    this.book,
    this.chapter, {
    this.compareWith,
  });

  final BundledBible translation;
  final BibleBook book;
  final int chapter;
  final BundledBible? compareWith;

  @override
  bool operator ==(Object other) =>
      other is ReadingPlace &&
      other.translation == translation &&
      other.book == book &&
      other.chapter == chapter &&
      other.compareWith == compareWith;

  @override
  int get hashCode => Object.hash(translation, book, chapter, compareWith);

  /// Reads the last place from [store], or null if none was saved. A saved
  /// book that doesn't exist is ignored, and the chapter is kept inside the
  /// book.
  static ReadingPlace? load(SettingsStore store) {
    final code = store.values[SettingKeys.book];
    final book = code is String ? bookByCode(code) : null;
    if (book == null) return null;
    final savedChapter = store.values[SettingKeys.chapter];
    final chapter = savedChapter is int
        ? savedChapter.clamp(1, book.chapterCount)
        : 1;
    final translation =
        _bibleByAbbreviation(store.values[SettingKeys.translation]) ??
        defaultBible;
    final compare = _bibleByAbbreviation(store.values[SettingKeys.compareWith]);
    return ReadingPlace(
      translation,
      book,
      chapter,
      compareWith: compare == translation ? null : compare,
    );
  }

  static BundledBible? _bibleByAbbreviation(Object? saved) {
    for (final b in BundledBible.values) {
      if (b.abbreviation == saved) return b;
    }
    return null;
  }

  /// Saves this place to [store].
  Future<void> save(SettingsStore store) async {
    await store.setString(SettingKeys.translation, translation.abbreviation);
    await store.setString(SettingKeys.book, book.code);
    await store.setInt(SettingKeys.chapter, chapter);
    await store.setString(
      SettingKeys.compareWith,
      compareWith?.abbreviation ?? '',
    );
  }
}
