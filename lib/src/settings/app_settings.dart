// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/books.dart';
import '../bible/bundled_bibles.dart';
import '../reader/read_aloud.dart';
import '../reader/reading_style.dart';
import '../study/lexicon_format.dart' show StrongsDictionary;
import '../study/strongs_inline.dart' show StrongsDisplay;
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
      ),
      _recentKeys = _readRecentKeys(_store.values[SettingKeys.recentBibles]),
      _history = _readHistory(_store.values[SettingKeys.history]),
      _pickVerse = _store.values[SettingKeys.pickVerse] == 1,
      _booksDownColumns = _store.values[SettingKeys.booksDownColumns] == 1,
      _blackBackground = _store.values[SettingKeys.blackBackground] == 1,
      _swipeChapters = _store.values[SettingKeys.swipeChapters] != 0,
      _readingStyle = ReadingStyle.decode(
        _store.values[SettingKeys.readingStyle],
      ),
      _strongsDictionary = _readEnum(
        _store.values[SettingKeys.strongsDictionary],
        StrongsDictionary.values,
        StrongsDictionary.brief,
      ),
      _strongsDisplay = _readEnum(
        _store.values[SettingKeys.strongsDisplay],
        StrongsDisplay.values,
        StrongsDisplay.off,
      );

  final SettingsStore _store;
  ThemeMode _themeMode;
  AccentChoice _accent;
  double _textSize;
  ReadAloudSpeed _readAloudSpeed;
  List<String> _recentKeys;
  List<ChapterPlace> _history;
  bool _pickVerse;
  bool _booksDownColumns;
  bool _blackBackground;
  bool _swipeChapters;
  StrongsDictionary _strongsDictionary;
  StrongsDisplay _strongsDisplay;
  ReadingStyle _readingStyle;

  /// Re-reads every setting from the store (such as after restoring a backup).
  void reload() {
    _themeMode = _readEnum(
      _store.values[SettingKeys.themeMode],
      ThemeMode.values,
      ThemeMode.system,
    );
    _accent = _readEnum(
      _store.values[SettingKeys.accent],
      AccentChoice.values,
      AccentChoice.blue,
    );
    _textSize = _readTextSize(_store.values[SettingKeys.textSize]);
    _readAloudSpeed = _readEnum(
      _store.values[SettingKeys.readAloudSpeed],
      ReadAloudSpeed.values,
      ReadAloudSpeed.normal,
    );
    _recentKeys = _readRecentKeys(_store.values[SettingKeys.recentBibles]);
    _history = _readHistory(_store.values[SettingKeys.history]);
    _pickVerse = _store.values[SettingKeys.pickVerse] == 1;
    _booksDownColumns = _store.values[SettingKeys.booksDownColumns] == 1;
    _blackBackground = _store.values[SettingKeys.blackBackground] == 1;
    _swipeChapters = _store.values[SettingKeys.swipeChapters] != 0;
    _readingStyle = ReadingStyle.decode(
      _store.values[SettingKeys.readingStyle],
    );
    _strongsDictionary = _readEnum(
      _store.values[SettingKeys.strongsDictionary],
      StrongsDictionary.values,
      StrongsDictionary.brief,
    );
    _strongsDisplay = _readEnum(
      _store.values[SettingKeys.strongsDisplay],
      StrongsDisplay.values,
      StrongsDisplay.off,
    );
    notifyListeners();
  }

  /// Settings that say how the Bible text looks; each workspace keeps its own.
  static const Set<String> viewKeys = {
    SettingKeys.textSize,
    SettingKeys.readingStyle,
    SettingKeys.strongsDisplay,
  };

  /// The saved [viewKeys] settings; those never changed are left out.
  Map<String, Object> get view => {
    for (final key in viewKeys) key: ?_store.values[key],
  };

  /// Makes the Bible text look as it did when [view] was read.
  void applyView(Map<String, Object> view) {
    for (final key in viewKeys) {
      unawaited(switch (view[key]) {
        final String value => _store.setString(key, value),
        final int value => _store.setInt(key, value),
        _ => _store.remove(key),
      });
    }
    reload();
  }

  /// How the Bible text is set: spacing, typeface, margins and what shows.
  ReadingStyle get readingStyle => _readingStyle;

  set readingStyle(ReadingStyle value) {
    if (value == _readingStyle) return;
    _readingStyle = value;
    notifyListeners();
    unawaited(_store.setString(SettingKeys.readingStyle, value.encode()));
  }

  /// How Strong's numbers show in the reading view, in Bibles that have them.
  StrongsDisplay get strongsDisplay => _strongsDisplay;

  set strongsDisplay(StrongsDisplay value) {
    if (value == _strongsDisplay) return;
    _strongsDisplay = value;
    notifyListeners();
    unawaited(_store.setString(SettingKeys.strongsDisplay, value.name));
  }

  /// Which dictionary a tapped Strong's number opens in.
  StrongsDictionary get strongsDictionary => _strongsDictionary;

  set strongsDictionary(StrongsDictionary value) {
    if (value == _strongsDictionary) return;
    _strongsDictionary = value;
    notifyListeners();
    unawaited(_store.setString(SettingKeys.strongsDictionary, value.name));
  }

  /// Whether swiping left or right in the reader changes chapter. On
  /// unless turned off.
  bool get swipeChapters => _swipeChapters;

  set swipeChapters(bool value) {
    if (value == _swipeChapters) return;
    _swipeChapters = value;
    notifyListeners();
    unawaited(_store.setInt(SettingKeys.swipeChapters, value ? 1 : 0));
  }

  /// Whether the book chooser lists books down each column (Genesis,
  /// Exodus, Leviticus … going down) instead of across each row.
  bool get booksDownColumns => _booksDownColumns;

  set booksDownColumns(bool value) {
    if (value == _booksDownColumns) return;
    _booksDownColumns = value;
    notifyListeners();
    unawaited(_store.setInt(SettingKeys.booksDownColumns, value ? 1 : 0));
  }

  /// Whether the book chooser asks for a verse after the chapter.
  bool get pickVerse => _pickVerse;

  set pickVerse(bool value) {
    if (value == _pickVerse) return;
    _pickVerse = value;
    notifyListeners();
    unawaited(_store.setInt(SettingKeys.pickVerse, value ? 1 : 0));
  }

  /// Most chapters kept in [history].
  static const int historyLength = 50;

  /// Bundled translations opened lately, newest first.
  List<BundledBible> get recentBibles => List.unmodifiable([
    for (final key in _recentKeys)
      ...BundledBible.values.where((b) => b.abbreviation == key),
  ]);

  /// Every Bible opened lately, newest first: a bundled translation's
  /// abbreviation, or [swordRecentPrefix] and the id of an installed module
  /// (imported from a backup or downloaded).
  List<String> get recentBibleKeys => List.unmodifiable(_recentKeys);

  /// Chapters read lately, newest first.
  List<ChapterPlace> get history => List.unmodifiable(_history);

  /// Marks an installed Bible module in [recentBibleKeys].
  static const String swordRecentPrefix = 'sword:';

  /// Most Bibles kept in [recentBibleKeys].
  static const int recentBiblesLength = 20;

  /// Puts [bible] first in [recentBibles].
  void noteBibleUsed(BundledBible bible) => _noteRecent(bible.abbreviation);

  /// Puts the installed Bible module [id] first in [recentBibleKeys].
  void noteSwordBibleUsed(String id) => _noteRecent('$swordRecentPrefix$id');

  void _noteRecent(String key) {
    if (_recentKeys.isNotEmpty && _recentKeys.first == key) return;
    _recentKeys = [
      key,
      ..._recentKeys.where((k) => k != key),
    ].take(recentBiblesLength).toList();
    notifyListeners();
    unawaited(
      _store.setString(SettingKeys.recentBibles, _recentKeys.join(',')),
    );
  }

  /// Puts [place] first in [history].
  void noteChapterRead(ChapterPlace place) {
    if (_history.isNotEmpty && _history.first == place) return;
    _history = [
      place,
      ..._history.where((p) => p != place),
    ].take(historyLength).toList();
    notifyListeners();
    unawaited(
      _store.setString(
        SettingKeys.history,
        _history.map((p) => p.code).join(','),
      ),
    );
  }

  /// Forgets every chapter in [history].
  void clearHistory() {
    if (_history.isEmpty) return;
    _history = [];
    notifyListeners();
    unawaited(_store.setString(SettingKeys.history, ''));
  }

  /// Light, dark or the phone's setting.
  ThemeMode get themeMode => _themeMode;

  /// Whether dark mode uses an absolute black background.
  bool get blackBackground => _blackBackground;

  set blackBackground(bool value) {
    if (value == _blackBackground) return;
    _blackBackground = value;
    notifyListeners();
    unawaited(_store.setInt(SettingKeys.blackBackground, value ? 1 : 0));
  }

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

  static final RegExp _swordId = RegExp(r'^[A-Za-z0-9_.\-]+$');

  static List<String> _readRecentKeys(Object? saved) {
    if (saved is! String) return [];
    return <String>{
      for (final key in saved.split(','))
        if (BundledBible.values.any((b) => b.abbreviation == key) ||
            (key.startsWith(swordRecentPrefix) &&
                _swordId.hasMatch(key.substring(swordRecentPrefix.length))))
          key,
    }.take(recentBiblesLength).toList();
  }

  static List<ChapterPlace> _readHistory(Object? saved) {
    if (saved is! String) return [];
    return [for (final code in saved.split(',')) ?ChapterPlace.parse(code)]
        .take(historyLength)
        .toList();
  }

  static double _readTextSize(Object? saved) {
    if (saved is! int) return defaultTextSize;
    return saved.toDouble().clamp(minTextSize, maxTextSize);
  }
}

/// A chapter of a book, as kept in the reading history.
@immutable
class ChapterPlace {
  const ChapterPlace(this.book, this.chapter);

  final BibleBook book;
  final int chapter;

  /// Short form used when saving, such as `JHN.3`.
  String get code => '${book.code}.$chapter';

  /// Reads a [code]; null if it is not a real book and chapter.
  static ChapterPlace? parse(String code) {
    final dot = code.indexOf('.');
    if (dot < 0) return null;
    final book = bookByCode(code.substring(0, dot));
    final chapter = int.tryParse(code.substring(dot + 1));
    if (book == null || chapter == null) return null;
    if (chapter < 1 || chapter > book.chapterCount) return null;
    return ChapterPlace(book, chapter);
  }

  @override
  bool operator ==(Object other) =>
      other is ChapterPlace && other.book == book && other.chapter == chapter;

  @override
  int get hashCode => Object.hash(book, chapter);

  @override
  String toString() => '${book.name} $chapter';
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
