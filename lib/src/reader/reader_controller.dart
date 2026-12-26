// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../bible/bundled_bibles.dart';
import '../bible/reference.dart';
import '../study/tagged_text.dart' show biblesWithStrongs;
import '../sword/sword_conf.dart';
import 'bible_choice.dart';

/// Loads the text of a bundled translation.
typedef BibleLoader = Future<BibleText> Function(BundledBible bible);

/// Loads the text of an installed SWORD Bible module by its [id].
typedef InstalledBibleLoader = Future<BibleText> Function(String id);

/// Loads a bundled translation, decompressing and parsing it off the main
/// isolate so the screen doesn't stutter.
Future<BibleText> loadBundledBibleInBackground(BundledBible bible) async {
  final data = await rootBundle.load(bible.assetPath);
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return compute(decodeBundledBible, bytes);
}

/// What the reader is showing: a translation, a book and a chapter. Loads
/// each translation once and keeps it in memory.
class ReaderController extends ChangeNotifier {
  ReaderController({
    BibleLoader? loader,
    this._installedLoader,
    this._translation = defaultBible,
    this._customTranslation,
    BibleBook? book,
    this._chapter = 1,
    BundledBible? compareWith,
    SwordConf? customCompareWith,
  }) : _loader = loader ?? loadBundledBibleInBackground,
       _book = book ?? bibleBooks.first {
    _chapter = _chapter.clamp(1, _book.chapterCount);
    if (_customTranslation != null) {
      _loadCustom(_customTranslation!);
    } else {
      _load(_translation);
    }
    if (customCompareWith != null &&
        customCompareWith.id != _customTranslation?.id) {
      _customCompare = customCompareWith;
      _loadCustom(customCompareWith);
    } else if (compareWith != null &&
        (_customTranslation != null || compareWith != _translation)) {
      _compareWith = compareWith;
      _load(compareWith);
    }
  }

  final BibleLoader _loader;
  final InstalledBibleLoader? _installedLoader;
  final Map<BundledBible, BibleText> _loaded = {};
  final Map<BundledBible, Object> _errors = {};
  final Set<BundledBible> _loading = {};
  final Map<String, BibleText> _loadedCustom = {};
  final Map<String, Object> _errorsCustom = {};
  final Set<String> _loadingCustom = {};
  bool _disposed = false;

  BundledBible _translation;
  SwordConf? _customTranslation;
  BibleBook _book;
  int _chapter;
  BundledBible? _compareWith;
  SwordConf? _customCompare;
  int? _focusStart;
  int? _focusEnd;
  bool _focusQuiet = false;
  (BibleBook, int)? _focusPlace;
  int _focusRequest = 0;

  /// The bundled translation fallback when reading a bundled Bible.
  BundledBible get translation => _translation;

  /// Active installed SWORD translation, or null when reading a bundled Bible.
  SwordConf? get customTranslation => _customTranslation;

  /// Active translation identifier (`KJV` or SWORD module id).
  String get translationId =>
      _customTranslation?.id ?? _translation.abbreviation;

  /// Active translation full title shown in the app bar.
  String get translationName => _customTranslation?.title ?? _translation.name;

  /// The book being read.
  BibleBook get book => _book;

  /// The chapter being read, from 1.
  int get chapter => _chapter;

  /// The text of the active translation, or null while loading or on error.
  BibleText? get text => _customTranslation != null
      ? _loadedCustom[_customTranslation!.id]
      : _loaded[_translation];

  /// Why the active translation failed to load, if it did.
  Object? get error => _customTranslation != null
      ? _errorsCustom[_customTranslation!.id]
      : _errors[_translation];

  /// Whether the active translation is still loading.
  bool get isLoading => _customTranslation != null
      ? _loadingCustom.contains(_customTranslation!.id)
      : _loading.contains(_translation);

  /// Items of the current chapter, or an empty list while loading.
  List<ChapterItem> get items => text?.chapter(_book, _chapter) ?? const [];

  /// The second bundled translation shown in split view, or null.
  BundledBible? get compareWith => _compareWith;

  /// The second installed SWORD translation shown in split view, or null.
  SwordConf? get customCompareWith => _customCompare;

  /// Identifier of the comparison translation in split view, or null if off.
  String? get compareWithId => _customCompare?.id ?? _compareWith?.abbreviation;

  /// Human-readable subtitle for the reader bar (supports bundled and SWORD).
  String get subtitleLabel => compareWithId == null
      ? translationName
      : '$translationId · $compareWithId';

  /// The text of the comparison translation, or null when split view is off.
  BibleText? get compareText {
    if (_customCompare != null) return _loadedCustom[_customCompare!.id];
    if (_compareWith != null) return _loaded[_compareWith!];
    return null;
  }

  /// Why the comparison translation failed to load, if it did.
  Object? get compareError {
    if (_customCompare != null) return _errorsCustom[_customCompare!.id];
    if (_compareWith != null) return _errors[_compareWith!];
    return null;
  }

  /// Items of the current chapter in [compareWith], or an empty list.
  List<ChapterItem> get compareItems =>
      compareText?.chapter(_book, _chapter) ?? const [];

  /// The chapter [focusStart] is in: the reader may have scrolled on.
  (BibleBook, int)? get focusPlace => _focusPlace;

  /// Whether the verse is only scrolled to, not marked, because another
  /// window went there.
  bool get focusQuiet => _focusQuiet;

  /// First verse of the current chapter that the reader was asked to show,
  /// such as a search result or a bookmark, or null when none was.
  int? get focusStart => _focusStart;

  /// Last verse of the current chapter that belongs with [focusStart]. A
  /// passage that goes on into the next chapter ends at [maxVerseNumber].
  int? get focusEnd => _focusEnd;

  /// Counts the jumps to a verse, so the screen scrolls again when the
  /// same verse is asked for twice.
  int get focusRequest => _focusRequest;

  bool _openAtEnd = false;

  /// Whether the chapter opens scrolled to its end, after going back to
  /// it by scrolling up past the top of the next one.
  bool get openAtEnd => _openAtEnd;

  /// Whether there is a chapter before or after the current one.
  bool get hasPrevious => _book.index > 0 || _chapter > 1;
  bool get hasNext =>
      _book.index < bibleBooks.length - 1 || _chapter < _book.chapterCount;

  /// Switches translation to a bundled Bible, keeping book and chapter.
  void setTranslation(BundledBible translation) {
    if (_customTranslation == null && translation == _translation) return;
    if (_customCompare == null && translation == _compareWith) {
      if (_customTranslation != null) {
        _customCompare = _customTranslation;
        _compareWith = null;
      } else {
        _compareWith = _translation;
      }
    }
    _customTranslation = null;
    _translation = translation;
    _load(translation);
    notifyListeners();
  }

  /// Switches translation to an installed SWORD Bible module.
  void setSwordTranslation(SwordConf conf) {
    if (_customTranslation?.id == conf.id) return;
    if (_customCompare?.id == conf.id) {
      if (_customTranslation != null) {
        _customCompare = _customTranslation;
      } else {
        _customCompare = null;
        _compareWith = _translation;
      }
    }
    _customTranslation = conf;
    _loadCustom(conf);
    notifyListeners();
  }

  /// Switches to the Bible picked in the Bible picker.
  void read(BiblePickerChoice choice) {
    if (choice.bundled case final bundled?) setTranslation(bundled);
    if (choice.sword case final sword?) setSwordTranslation(sword);
  }

  /// Shows [other] beside the main translation, or turns split view off.
  void setCompareWith(BundledBible? other) {
    final sameMain = _customTranslation == null && other == _translation;
    final value = sameMain ? null : other;
    if (_customCompare == null && value == _compareWith) return;
    _customCompare = null;
    _compareWith = value;
    if (value != null) _load(value);
    notifyListeners();
  }

  /// Shows an installed SWORD Bible beside the main translation in split view.
  void setSwordCompareWith(SwordConf? conf) {
    final sameMain = _customTranslation?.id == conf?.id && conf != null;
    final value = sameMain ? null : conf;
    if (_customCompare?.id == value?.id && _compareWith == null) return;
    _compareWith = null;
    _customCompare = value;
    if (value != null) _loadCustom(value);
    notifyListeners();
  }

  /// Opens [chapter] of [book] at the top. The chapter is kept inside the
  /// book.
  void goTo(BibleBook book, int chapter) => _goTo(book, chapter);

  void _goTo(BibleBook book, int chapter, {bool atEnd = false}) {
    final c = chapter.clamp(1, book.chapterCount);
    if (book == _book && c == _chapter && _focusStart == null) return;
    _book = book;
    _chapter = c;
    _focusStart = _focusEnd = null;
    _openAtEnd = atEnd;
    _navigation++;
    notifyListeners();
  }

  int _navigation = 0;

  /// Changes each time the reader is sent somewhere (a chapter, passage,
  /// next or previous), but not when [showChapter] follows scrolling, so a
  /// continuous view knows when to start again from [book] and [chapter].
  int get navigation => _navigation;

  /// Records that the reader scrolled on into [chapter] of [book] without
  /// being sent there: the title, saved place and history follow, but the
  /// text stays where it is.
  void showChapter(BibleBook book, int chapter) {
    if (book == _book && chapter == _chapter) return;
    _book = book;
    _chapter = chapter.clamp(1, book.chapterCount);
    _openAtEnd = false;
    notifyListeners();
  }

  /// Opens [passage]: a whole chapter at the top, or the chapter of its
  /// first verse, scrolled to that verse with the passage's verses marked.
  void openPassage(Passage passage) {
    final start = passage.start;
    if (start == null) {
      goTo(passage.book, passage.chapter);
      return;
    }
    final end = passage.end;
    final int last;
    if (end == null || end.compareTo(start) <= 0) {
      last = start.verse;
    } else if (end.book.code == start.book.code &&
        end.chapter == start.chapter) {
      last = end.verse;
    } else {
      last = maxVerseNumber;
    }
    _book = start.book;
    _chapter = start.chapter.clamp(1, start.book.chapterCount);
    _focusStart = start.verse;
    _focusEnd = last;
    _focusPlace = (_book, _chapter);
    _focusQuiet = false;
    _focusRequest++;
    _openAtEnd = false;
    _navigation++;
    notifyListeners();
  }

  /// Goes to [verse] without marking it, as another window did.
  void follow(VerseRef verse) {
    final chapter = verse.chapter.clamp(1, verse.book.chapterCount);
    final sameChapter = verse.book == _book && chapter == _chapter;
    _book = verse.book;
    _chapter = chapter;
    _openAtEnd = false;
    _focusQuiet = true;
    if (verse.verse <= 1) {
      // The top of the chapter, with its heading.
      _focusStart = _focusEnd = null;
      _focusPlace = null;
      _navigation++;
    } else {
      _focusStart = _focusEnd = verse.verse;
      _focusPlace = (_book, _chapter);
      _focusRequest++;
      if (!sameChapter) _navigation++;
    }
    notifyListeners();
  }

  ({BibleBook book, int chapter, Set<int> verses})? _selection;

  /// Verses being picked to copy, highlight or bookmark together, all in
  /// one chapter; null when not picking.
  ({BibleBook book, int chapter, Set<int> verses})? get selection => _selection;

  /// Starts picking verses in the current chapter, with [verse] picked.
  void startSelection(BibleBook book, int chapter, int verse) {
    _selection = (book: book, chapter: chapter, verses: {verse});
    notifyListeners();
  }

  /// Picks [verse], or drops it when it was picked. A verse in another
  /// chapter starts over there.
  void toggleSelected(BibleBook book, int chapter, int verse) {
    final s = _selection;
    if (s == null) return;
    if (s.book != book || s.chapter != chapter) {
      startSelection(book, chapter, verse);
      return;
    }
    if (!s.verses.remove(verse)) s.verses.add(verse);
    notifyListeners();
  }

  void endSelection() {
    if (_selection == null) return;
    _selection = null;
    notifyListeners();
  }

  /// Removes the mark from the verses the reader was asked to show,
  /// staying where it is. Saved highlights are not touched.
  void clearFocus() {
    if (_focusStart == null) return;
    _focusStart = _focusEnd = null;
    notifyListeners();
  }

  /// Moves to the next chapter, continuing into the next book.
  void next() {
    if (_chapter < _book.chapterCount) {
      goTo(_book, _chapter + 1);
    } else if (_book.index < bibleBooks.length - 1) {
      goTo(bibleBooks[_book.index + 1], 1);
    }
  }

  /// Moves to the previous chapter, going back into the previous book.
  /// With [atEnd], the chapter opens scrolled to its end.
  void previous({bool atEnd = false}) {
    if (_chapter > 1) {
      _goTo(_book, _chapter - 1, atEnd: atEnd);
    } else if (_book.index > 0) {
      final prev = bibleBooks[_book.index - 1];
      _goTo(prev, prev.chapterCount, atEnd: atEnd);
    }
  }

  /// Lists the verses on screen from the top down; set by the reader's view.
  List<VerseRef> Function()? verseFinder;

  /// The verse being read: the one the reader jumped to while it is on
  /// screen, or else the first one on screen.
  VerseRef get currentVerse {
    final visible = verseFinder?.call() ?? const <VerseRef>[];
    if ((_focusStart, _focusPlace) case (
      final start?,
      (final book, final chapter),
    )) {
      final jumped = VerseRef(book, chapter, start);
      if (visible.isEmpty || visible.contains(jumped)) return jumped;
    }
    return visible.firstOrNull ?? VerseRef(_book, _chapter, 1);
  }

  /// The first verse on screen.
  VerseRef get topVerse =>
      verseFinder?.call().firstOrNull ?? VerseRef(_book, _chapter, 1);

  /// The text of a bundled Bible, loaded once like the one being read.
  Future<BibleText> loadBundled(BundledBible bible) async =>
      _loaded[bible] ??= await _loader(bible);

  /// Whether the Bible being read has Strong's numbers.
  bool get hasStrongs => _customTranslation == null
      ? biblesWithStrongs.contains(_translation)
      : text?.hasStrongs ?? false;

  /// Tries again to load the translations that failed.
  void retry() {
    if (_customTranslation case final custom?) {
      _errorsCustom.remove(custom.id);
      _loadCustom(custom);
    } else {
      _errors.remove(_translation);
      _load(_translation);
    }
    if (_customCompare case final customCmp?) {
      _errorsCustom.remove(customCmp.id);
      _loadCustom(customCmp);
    } else if (_compareWith case final cmp?) {
      _errors.remove(cmp);
      _load(cmp);
    }
    notifyListeners();
  }

  void _load(BundledBible bible) {
    if (_loaded.containsKey(bible) ||
        _loading.contains(bible) ||
        _errors.containsKey(bible)) {
      return;
    }
    _loading.add(bible);
    unawaited(
      _loader(bible).then(
        (text) {
          _loaded[bible] = text;
          _finish(bible);
        },
        onError: (Object e) {
          _errors[bible] = e;
          _finish(bible);
        },
      ),
    );
  }

  void _loadCustom(SwordConf conf) {
    final loader = _installedLoader;
    if (loader == null ||
        _loadedCustom.containsKey(conf.id) ||
        _loadingCustom.contains(conf.id) ||
        _errorsCustom.containsKey(conf.id)) {
      return;
    }
    _loadingCustom.add(conf.id);
    unawaited(
      loader(conf.id).then(
        (text) {
          _loadedCustom[conf.id] = text;
          _finishCustom(conf.id);
        },
        onError: (Object e) {
          _errorsCustom[conf.id] = e;
          _finishCustom(conf.id);
        },
      ),
    );
  }

  /// Forgets the text, or the error, of installed Bibles that [isCurrent]
  /// says are gone or were installed again, and reads those still open anew.
  void forgetInstalled(bool Function(String id) isCurrent) {
    var forgot = false;
    for (final cache in [_loadedCustom, _errorsCustom]) {
      final before = cache.length;
      cache.removeWhere((id, _) => !isCurrent(id));
      forgot = forgot || cache.length != before;
    }
    if (!forgot) return;
    if (_customTranslation case final conf?) _loadCustom(conf);
    if (_customCompare case final conf?) _loadCustom(conf);
    notifyListeners();
  }

  void _finish(BundledBible bible) {
    _loading.remove(bible);
    if (!_disposed) notifyListeners();
  }

  void _finishCustom(String id) {
    _loadingCustom.remove(id);
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
