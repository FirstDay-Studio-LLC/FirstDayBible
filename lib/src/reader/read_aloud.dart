// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../bible/bible_text.dart';
import '../bible/books.dart';
import 'reader_controller.dart';

/// Says text out loud. The app uses the phone's own text to speech; tests
/// use a fake.
abstract interface class Speaker {
  /// Says [text], written in [language] (such as `en` or `de`), at [rate] and
  /// completes when it has been said or stopped. Throws [NoVoiceFor] when the
  /// phone has no voice for the language.
  Future<void> speak(
    String text, {
    required double rate,
    required String language,
  });

  /// Stops speaking straight away.
  Future<void> stop();
}

/// Thrown when the phone has no voice for [language].
class NoVoiceFor implements Exception {
  const NoVoiceFor(this.language);

  final String language;

  @override
  String toString() => 'No voice for $language';
}

/// The voice language in [available] (such as `de-DE` or `pt_BR`) to read
/// [language] with, or null if there is none.
String? voiceLanguage(Iterable<String> available, String language) {
  String plain(String code) => code.toLowerCase().replaceAll('_', '-');
  final wanted = plain(language);
  for (final code in available) {
    if (plain(code) == wanted) return code;
  }
  final base = wanted.split('-').first;
  for (final code in available) {
    if (plain(code).split('-').first == base) return code;
  }
  return null;
}

/// [Speaker] that uses the phone's text to speech engine. Nothing leaves
/// the phone; the engine and voice are the ones chosen in its settings.
class DeviceSpeaker implements Speaker {
  late final FlutterTts _tts = FlutterTts();
  Future<void>? _setup;

  Future<void> _setUp() async {
    await _tts.awaitSpeakCompletion(true);
    // On Android a verse the engine fails to say is only reported here: the
    // call to speak it would wait for ever, until it is stopped.
    _tts.setErrorHandler((_) {
      _failed = true;
      unawaited(_tts.stop());
    });
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // Keep speaking when the ring/silent switch is set to silent.
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.duckOthers,
      ]);
    }
  }

  Future<void> _setUpOnce() async {
    try {
      await _setUp();
    } catch (_) {
      _setup = null;
      rethrow;
    }
  }

  /// The language the voice is set to.
  String? _language;

  /// How often [stop] was called, so that text still waiting for the engine
  /// to get ready isn't said afterwards.
  int _stops = 0;

  /// Whether the engine failed to say the text it was given last.
  bool _failed = false;

  Future<void> _setLanguage(String language) async {
    if (language == _language) return;
    if (language == 'en') {
      await _tts.setLanguage('en-US');
    } else {
      final available = await _tts.getLanguages;
      final voice = voiceLanguage([
        if (available is Iterable) ...available.map((l) => '$l'),
      ], language);
      if (voice == null) throw NoVoiceFor(language);
      await _tts.setLanguage(voice);
    }
    _language = language;
  }

  @override
  Future<void> speak(
    String text, {
    required double rate,
    required String language,
  }) async {
    final stops = _stops;
    await (_setup ??= _setUpOnce());
    await _setLanguage(language);
    await _tts.setSpeechRate(rate);
    if (stops != _stops) return;
    _failed = false;
    await _tts.speak(text);
    if (_failed) throw StateError('The text to speech engine failed');
  }

  @override
  Future<void> stop() async {
    _stops++;
    await _tts.stop();
  }
}

/// How fast verses are read. [rate] is the text to speech rate, where 0.5
/// is the engine's normal speed on both Android and iPhone.
enum ReadAloudSpeed {
  slower('Slower', 0.35),
  slow('Slow', 0.43),
  normal('Normal', 0.5),
  fast('Fast', 0.58);

  const ReadAloudSpeed(this.label, this.rate);

  final String label;
  final double rate;
}

/// Whether read aloud is off, reading or paused.
enum ReadAloudState { stopped, playing, paused }

/// Turns verse text into plain text for speaking: paragraph and poetry
/// breaks and indents become single spaces.
String speakableText(String verseText) =>
    verseText.replaceAll(_breaks, ' ').replaceAll(_spaces, ' ').trim();

final RegExp _breaks = RegExp('[$paragraphBreak$lineBreak ]');
final RegExp _spaces = RegExp(r'\s+');

/// One thing to say in a chapter: a verse, or a psalm title (verse 0).
@immutable
class SpokenLine {
  const SpokenLine(this.verse, this.text);

  /// First verse number, or 0 for a psalm title.
  final int verse;
  final String text;
}

/// The lines of a chapter to read aloud: psalm titles and verses, in order.
/// Section headings are added by translators, so they are skipped.
List<SpokenLine> spokenLines(List<ChapterItem> items) => [
  for (final item in items)
    if (item is Verse && speakableText(item.text).isNotEmpty)
      SpokenLine(item.first, speakableText(item.text))
    else if (item is Heading && item.isPsalmTitle)
      SpokenLine(0, speakableText(item.text)),
];

/// Reads the reader's chapter aloud, verse by verse, and goes on into the
/// next chapter at the end. Stops when the reader moves somewhere else.
class ReadAloud extends ChangeNotifier {
  ReadAloud({
    required this._reader,
    required this._speaker,
    ReadAloudSpeed Function()? speed,
    this._onNoVoice,
  }) : _speed = speed ?? (() => ReadAloudSpeed.normal) {
    _reader.addListener(_readerChanged);
  }

  ReaderController _reader;

  /// The reader whose chapter is read.
  ReaderController get reader => _reader;

  /// Reads [reader]'s text from now on; stops if it was reading another's.
  void use(ReaderController reader) {
    if (reader == _reader) return;
    stop();
    _reader.removeListener(_readerChanged);
    _reader = reader..addListener(_readerChanged);
  }

  final Speaker _speaker;

  /// Told when reading stops because the phone has no voice for the Bible's
  /// language.
  final VoidCallback? _onNoVoice;
  final ReadAloudSpeed Function() _speed;

  ReadAloudState _state = ReadAloudState.stopped;
  String? _translation;
  BibleBook? _book;
  int? _chapter;
  List<SpokenLine> _lines = const [];
  int _index = 0;

  /// Bumped whenever reading starts, pauses or stops, so a reading loop
  /// that was waiting on the speaker knows to give up.
  int _run = 0;

  /// True while this class itself moves the reader to the next chapter.
  bool _advancing = false;
  bool _disposed = false;

  ReadAloudState get state => _state;

  /// Whether reading is playing or paused.
  bool get isActive => _state != ReadAloudState.stopped;

  /// The book and chapter being read, or null when stopped.
  BibleBook? get book => _book;
  int? get chapter => _chapter;

  /// The verse being read (or where reading paused), or null when stopped
  /// or while a psalm title is read.
  int? get verse {
    if (!isActive || _index >= _lines.length) return null;
    final v = _lines[_index].verse;
    return v == 0 ? null : v;
  }

  /// Starts reading the reader's chapter, from [fromVerse] or the start.
  /// Does nothing if the chapter has no text yet.
  void start({int? fromVerse}) {
    final lines = spokenLines(_reader.items);
    if (lines.isEmpty) return;
    var index = 0;
    if (fromVerse != null) {
      final i = lines.indexWhere((l) => l.verse >= fromVerse);
      index = i < 0 ? 0 : i;
    }
    final wasActive = isActive;
    _translation = _reader.translationId;
    _book = _reader.book;
    _chapter = _reader.chapter;
    _navigation = _reader.navigation;
    _lines = lines;
    _index = index;
    if (wasActive) unawaited(_speaker.stop());
    _play();
  }

  /// Pauses at the current verse.
  void pause() {
    if (_state != ReadAloudState.playing) return;
    _run++;
    _state = ReadAloudState.paused;
    notifyListeners();
    unawaited(_speaker.stop());
  }

  /// Goes on from the verse where reading paused, from its start.
  void resume() {
    if (_state != ReadAloudState.paused) return;
    _play();
  }

  /// Stops reading.
  void stop() {
    if (_state == ReadAloudState.stopped) return;
    _run++;
    _state = ReadAloudState.stopped;
    _translation = _book = _chapter = null;
    _lines = const [];
    _index = 0;
    if (!_disposed) notifyListeners();
    unawaited(_speaker.stop());
  }

  void _play() {
    final run = ++_run;
    _state = ReadAloudState.playing;
    notifyListeners();
    unawaited(_loop(run));
  }

  Future<void> _loop(int run) async {
    while (run == _run) {
      if (_index >= _lines.length) {
        if (!_nextChapter()) {
          stop();
          return;
        }
        continue;
      }
      final line = _lines[_index];
      try {
        await _speaker.speak(
          line.text,
          rate: _speed().rate,
          language: _reader.customTranslation?.languageCode ?? 'en',
        );
      } on NoVoiceFor {
        if (run != _run) return;
        stop();
        _onNoVoice?.call();
        return;
      } on Object {
        // No text to speech engine, or it failed: stop quietly.
        if (run == _run) stop();
        return;
      }
      if (run != _run) return;
      _index++;
      if (_index < _lines.length) notifyListeners();
    }
  }

  /// Moves the reader on to the next chapter and loads its lines. Returns
  /// false at the end of the Bible.
  bool _nextChapter() {
    _advancing = true;
    try {
      // The reader may have scrolled on; go on from the chapter just read.
      if (_book case final book? when _chapter != null) {
        _reader.goTo(book, _chapter!);
      }
      if (!_reader.hasNext) return false;
      _reader.next();
    } finally {
      _advancing = false;
      _navigation = _reader.navigation;
    }
    final lines = spokenLines(_reader.items);
    if (lines.isEmpty) return false;
    _book = _reader.book;
    _chapter = _reader.chapter;
    _lines = lines;
    _index = 0;
    notifyListeners();
    return true;
  }

  void _readerChanged() {
    if (!isActive || _advancing) return;
    if (_reader.translationId != _translation) {
      stop();
      return;
    }
    // Scrolling on through the text doesn't stop reading; being sent to
    // another chapter does.
    if (_reader.navigation != _navigation &&
        (_reader.book != _book || _reader.chapter != _chapter)) {
      stop();
    }
    _navigation = _reader.navigation;
  }

  /// The reader's [ReaderController.navigation] when last seen.
  int _navigation = 0;

  @override
  void dispose() {
    _reader.removeListener(_readerChanged);
    _disposed = true;
    stop();
    super.dispose();
  }
}
