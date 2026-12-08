// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../bible/bundled_bibles.dart';

/// Loads the text of a bundled translation.
typedef BibleLoader = Future<BibleText> Function(BundledBible bible);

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
    this._translation = defaultBible,
    BibleBook? book,
    this._chapter = 1,
    BundledBible? compareWith,
  }) : _loader = loader ?? loadBundledBibleInBackground,
       _book = book ?? bibleBooks.first {
    _chapter = _chapter.clamp(1, _book.chapterCount);
    _load(_translation);
    if (compareWith != null && compareWith != _translation) {
      _compareWith = compareWith;
      _load(compareWith);
    }
  }

  final BibleLoader _loader;
  final Map<BundledBible, BibleText> _loaded = {};
  final Map<BundledBible, Object> _errors = {};
  final Set<BundledBible> _loading = {};
  bool _disposed = false;

  BundledBible _translation;
  BibleBook _book;
  int _chapter;
  BundledBible? _compareWith;

  /// The translation being read.
  BundledBible get translation => _translation;

  /// The book being read.
  BibleBook get book => _book;

  /// The chapter being read, from 1.
  int get chapter => _chapter;

  /// The text of [translation], or null while it loads or if it failed.
  BibleText? get text => _loaded[_translation];

  /// Why [translation] failed to load, if it did.
  Object? get error => _errors[_translation];

  /// Whether [translation] is still loading.
  bool get isLoading => _loading.contains(_translation);

  /// Items of the current chapter, or an empty list while loading.
  List<ChapterItem> get items => text?.chapter(_book, _chapter) ?? const [];

  /// The second translation shown in split view, or null when split view
  /// is off.
  BundledBible? get compareWith => _compareWith;

  /// The text of [compareWith], or null while it loads, if it failed or
  /// when split view is off.
  BibleText? get compareText =>
      _compareWith == null ? null : _loaded[_compareWith];

  /// Why [compareWith] failed to load, if it did.
  Object? get compareError =>
      _compareWith == null ? null : _errors[_compareWith];

  /// Items of the current chapter in [compareWith], or an empty list.
  List<ChapterItem> get compareItems =>
      compareText?.chapter(_book, _chapter) ?? const [];

  /// Whether there is a chapter before or after the current one.
  bool get hasPrevious => _book.index > 0 || _chapter > 1;
  bool get hasNext =>
      _book.index < bibleBooks.length - 1 || _chapter < _book.chapterCount;

  /// Switches translation, keeping the book and chapter.
  /// If [translation] is the one shown beside it in split view, the two
  /// swap places.
  void setTranslation(BundledBible translation) {
    if (translation == _translation) return;
    if (translation == _compareWith) _compareWith = _translation;
    _translation = translation;
    _load(translation);
    notifyListeners();
  }

  /// Shows [other] beside the main translation, or turns split view off
  /// when [other] is null or the main translation.
  void setCompareWith(BundledBible? other) {
    final value = other == _translation ? null : other;
    if (value == _compareWith) return;
    _compareWith = value;
    if (value != null) _load(value);
    notifyListeners();
  }

  /// Opens [chapter] of [book]. The chapter is kept inside the book.
  void goTo(BibleBook book, int chapter) {
    final c = chapter.clamp(1, book.chapterCount);
    if (book == _book && c == _chapter) return;
    _book = book;
    _chapter = c;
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
  void previous() {
    if (_chapter > 1) {
      goTo(_book, _chapter - 1);
    } else if (_book.index > 0) {
      final prev = bibleBooks[_book.index - 1];
      goTo(prev, prev.chapterCount);
    }
  }

  /// Tries again to load the translations that failed.
  void retry() {
    final retrying = [_translation, ?_compareWith];
    for (final bible in retrying) {
      _errors.remove(bible);
    }
    retrying.forEach(_load);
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

  void _finish(BundledBible bible) {
    _loading.remove(bible);
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
