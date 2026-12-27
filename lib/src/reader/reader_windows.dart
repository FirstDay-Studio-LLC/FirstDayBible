// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import '../bible/bible_text.dart';
import '../bible/bundled_bibles.dart';
import '../bible/reference.dart';
import '../settings/app_settings.dart' show ChapterPlace;
import 'reader_controller.dart';

/// Most windows open at once: more would leave each too small to read.
const int maxWindows = 4;

/// A window as it is saved.
@immutable
class WindowState {
  const WindowState({
    required this.place,
    required this.bible,
    this.compare,
    this.commentary,
    this.pinned = true,
    this.shown = true,
    this.together = true,
    this.active = false,
  });

  final ChapterPlace place;

  /// The Bibles, as in `AppSettings.recentBibleKeys`.
  final String bible;
  final String? compare;

  /// The id of the commentary shown in place of the Bible, or null.
  final String? commentary;

  final bool pinned;
  final bool shown;
  final bool together;
  final bool active;

  String encode() => [
    place.code,
    bible,
    compare ?? '',
    commentary ?? '',
    [
      if (pinned) 'p',
      if (shown) 's',
      if (together) 't',
      if (active) 'a',
    ].join(),
  ].join('|');

  /// Reads [encode]'s form; null when it is damaged.
  static WindowState? parse(String saved) {
    final parts = saved.split('|');
    if (parts.length != 5 || parts[1].isEmpty) return null;
    final place = ChapterPlace.parse(parts[0]);
    if (place == null) return null;
    final flags = parts[4];
    return WindowState(
      place: place,
      bible: parts[1],
      compare: parts[2].isEmpty ? null : parts[2],
      commentary: parts[3].isEmpty ? null : parts[3],
      pinned: flags.contains('p'),
      shown: flags.contains('s'),
      together: flags.contains('t'),
      active: flags.contains('a'),
    );
  }

  static List<WindowState> parseAll(Iterable<Object?> saved) => [
    for (final s in saved)
      if (s is String) ?parse(s),
  ].take(maxWindows).toList();
}

/// One of the reader's windows: a place in a Bible or commentary.
class ReaderWindow {
  ReaderWindow._(
    this.id,
    this.controller, {
    this.commentary,
    this.pinned = true,
    this.shown = true,
    this.together = true,
  });

  final int id;

  /// Where the window is, and its Bible.
  final ReaderController controller;

  String? commentary;

  /// Pinned windows stay on screen. Of the others only one shows at a time,
  /// and links tapped in a pinned window open there.
  bool pinned;

  /// Whether the window is on screen, rather than put away.
  bool shown;

  /// Whether the window goes to the same verse as the others.
  bool together;

  /// How much room it takes beside the others.
  double size = 1;
  int _navigation = 0;
}

/// The windows the reader has open. There is always at least one on screen,
/// and one of those is the active one, which the top bar belongs to.
class ReaderWindows extends ChangeNotifier {
  ReaderWindows(ReaderController first) {
    _all = [_make(first)];
    _activeId = _all.single.id;
  }

  late List<ReaderWindow> _all;
  late int _activeId;
  int? _aloneId;
  int _lastId = 0;
  VerseRef? _aligned;
  bool _disposed = false;

  List<ReaderWindow> get all => List.unmodifiable(_all);
  ReaderWindow get active => _all.firstWhere((w) => w.id == _activeId);
  bool get isFull => _all.length >= maxWindows;

  /// The window filling the reader for now, or null.
  ReaderWindow? get alone => _all.where((w) => w.id == _aloneId).firstOrNull;

  /// The windows on screen, in order.
  List<ReaderWindow> get visible => switch (alone) {
    final only? => [only],
    null => [
      for (final w in _all)
        if (w.shown) w,
    ],
  };

  /// The windows put away, or hidden while one fills the reader.
  List<ReaderWindow> get hidden {
    final seen = visible;
    return [
      for (final w in _all)
        if (!seen.contains(w)) w,
    ];
  }

  ReaderWindow _make(
    ReaderController controller, {
    String? commentary,
    bool pinned = true,
    bool shown = true,
    bool together = true,
  }) {
    final w = ReaderWindow._(
      ++_lastId,
      controller,
      commentary: commentary,
      pinned: pinned,
      shown: shown,
      together: together,
    ).._navigation = controller.navigation;
    controller.addListener(_moved);
    return w;
  }

  /// Opens a window after the active one and makes it active.
  void add(ReaderController controller) {
    if (isFull) return;
    final w = _make(controller);
    _all.insert(_all.indexOf(active) + 1, w);
    _aloneId = null;
    _activeId = w.id;
    _changed();
  }

  /// Makes a window on screen the one the top bar belongs to.
  void activate(ReaderWindow w) {
    if (w.id == _activeId) return;
    _activeId = w.id;
    _aligned = null;
    // Where it already followed to is not a new jump.
    w._navigation = w.controller.navigation;
    _changed();
  }

  /// Brings a window onto the screen and makes it active.
  void show(ReaderWindow w) {
    if (_aloneId != null) _aloneId = null;
    w.shown = true;
    if (!w.pinned) _putAwayUnpinned(except: w);
    _activeId = w.id;
    _changed();
    align(force: true);
  }

  /// Puts a window away; the last one on screen stays.
  void hide(ReaderWindow w) {
    _aloneId = null;
    if (visible.length < 2) return;
    w.shown = false;
    _changed();
  }

  void setPinned(ReaderWindow w, {required bool pinned}) {
    w.pinned = pinned;
    if (!pinned && w.shown) _putAwayUnpinned(except: w);
    _changed();
  }

  void _putAwayUnpinned({required ReaderWindow except}) {
    for (final w in _all) {
      if (w != except && !w.pinned) w.shown = false;
    }
  }

  void setTogether(ReaderWindow w, {required bool together}) {
    w.together = together;
    _changed();
    align(force: true);
  }

  /// Lets [w] fill the reader, or with null shows the others again.
  void fill(ReaderWindow? w) {
    _aloneId = w?.id;
    if (w != null) _activeId = w.id;
    _changed();
  }

  /// Moves a window [by] places among those on screen.
  void move(ReaderWindow w, int by) {
    final seen = visible;
    final to = seen.indexOf(w) + by;
    if (!seen.contains(w) || to < 0 || to >= seen.length) return;
    final (a, b) = (_all.indexOf(w), _all.indexOf(seen[to]));
    _all[a] = seen[to];
    _all[b] = w;
    _changed();
  }

  /// Shows a commentary in [w], or with null its Bible.
  void setCommentary(ReaderWindow w, String? id) {
    w.commentary = id;
    _changed();
    align(force: true);
  }

  /// Gives [share] of the room of [a] and the window after it to [a].
  void resize(ReaderWindow a, ReaderWindow b, double share) {
    final both = a.size + b.size;
    a.size = both * share.clamp(0.2, 0.8);
    b.size = both - a.size;
    notifyListeners();
  }

  /// Closes a window; the only one stays.
  void close(ReaderWindow w) {
    if (_all.length < 2) return;
    _all.remove(w);
    if (_aloneId == w.id) _aloneId = null;
    _retire([w]);
    _changed();
  }

  /// Replaces every window. [active] is one of [windows].
  void reset(
    List<(WindowState, ReaderController)> windows, {
    required int active,
  }) {
    if (windows.isEmpty) return;
    final kept = {for (final (_, c) in windows) c};
    final old = _all;
    for (final w in old) {
      w.controller.removeListener(_moved);
    }
    _all = [
      for (final (s, c) in windows)
        _make(
          c,
          commentary: s.commentary,
          pinned: s.pinned,
          shown: s.shown,
          together: s.together,
        ),
    ];
    _activeId = _all[active].id;
    _all[active].shown = true;
    _aloneId = null;
    _aligned = null;
    _retire([
      for (final w in old)
        if (!kept.contains(w.controller)) w,
    ]);
    _changed();
  }

  void _retire(List<ReaderWindow> gone) {
    for (final w in gone) {
      w.controller.removeListener(_moved);
    }
    // Their text is still on screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final w in gone) {
        w.controller.dispose();
      }
    });
  }

  /// Where a link tapped in [from] opens: the window itself, unless it is
  /// pinned and there is one that isn't.
  ReaderWindow linkTarget(ReaderWindow from) {
    if (!from.pinned) return from;
    final free = [
      for (final w in _all)
        if (!w.pinned) w,
    ];
    return free.where((w) => w.shown).firstOrNull ?? free.firstOrNull ?? from;
  }

  void _changed() {
    final seen = visible;
    if (seen.isEmpty) {
      _all.first.shown = true;
      _activeId = _all.first.id;
    } else if (!seen.any((w) => w.id == _activeId)) {
      _activeId = seen.first.id;
    }
    notifyListeners();
  }

  /// Follows the active window when it was sent somewhere.
  void _moved() {
    if (_disposed) return;
    final w = active;
    if (w.controller.navigation != w._navigation) {
      w._navigation = w.controller.navigation;
      WidgetsBinding.instance.addPostFrameCallback((_) => align(jumped: true));
    }
    notifyListeners();
  }

  /// Brings the windows that move together to the verse at the top of the
  /// active one, or with [jumped] the one it was just sent to.
  void align({bool jumped = false, bool force = false}) {
    if (_disposed || _all.length < 2) return;
    final lead = active;
    if (!lead.together) return;
    final c = lead.controller;
    final to = jumped || lead.commentary != null
        ? VerseRef(c.book, c.chapter, c.focusStart ?? 1)
        : c.topVerse;
    if (to == _aligned && !force) return;
    _aligned = to;
    for (final w in visible) {
      if (w != lead && w.together) w.controller.follow(to);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final w in _all) {
      w.controller
        ..removeListener(_moved)
        ..dispose();
    }
    super.dispose();
  }
}

/// The Bibles loaded so far, shared by the windows so that two of them
/// reading the same Bible don't both keep its text.
class SharedBibles {
  SharedBibles(this._bundled, this._installed);

  final BibleLoader _bundled;
  final InstalledBibleLoader? _installed;
  final Map<Object, Future<BibleText>> _loads = {};

  Future<BibleText> bundled(BundledBible bible) =>
      _load(bible, () => _bundled(bible));

  Future<BibleText> installed(String id) => _load(id, () => _installed!(id));

  Future<BibleText> _load(Object key, Future<BibleText> Function() load) {
    final known = _loads[key];
    if (known != null) return known;
    final loading = load();
    _loads[key] = loading;
    // One that failed can be tried again.
    unawaited(
      loading.then<void>(
        (_) {},
        onError: (_) {
          _loads.removeWhere((k, v) => k == key && v == loading);
        },
      ),
    );
    return loading;
  }

  /// Forgets installed Bibles that [isInstalled] says are gone.
  void forget(bool Function(String id) isInstalled) =>
      _loads.removeWhere((key, _) => key is String && !isInstalled(key));
}
