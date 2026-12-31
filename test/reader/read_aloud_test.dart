// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/reader/read_aloud.dart';
import 'package:firstday_bible/src/reader/reader_controller.dart';
import 'package:firstday_bible/src/reader/windows_area.dart';
import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../sword/fake_module.dart';
import 'fake_bible.dart';

/// Records what it is asked to say. Each line finishes only when the test
/// calls [finish], like a real engine that takes time to speak.
class FakeSpeaker implements Speaker {
  final List<String> said = [];
  final List<double> rates = [];
  final List<String> languages = [];
  int stops = 0;
  Object? failWith;
  Completer<void>? _current;

  @override
  Future<void> speak(
    String text, {
    required double rate,
    required String language,
  }) {
    languages.add(language);
    if (failWith case final error?) return Future.error(error);
    said.add(text);
    rates.add(rate);
    return (_current = Completer<void>()).future;
  }

  /// Finishes the line being said.
  Future<void> finish() async {
    _current?.complete();
    _current = null;
    await pumpEventQueue();
  }

  @override
  Future<void> stop() async {
    stops++;
    final c = _current;
    _current = null;
    c?.complete();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the device says nothing that was stopped while its engine got '
      'ready', () async {
    const channel = MethodChannel('flutter_tts');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final ready = Completer<void>();
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'awaitSpeakCompletion') await ready.future;
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final speaker = DeviceSpeaker();
    final speaking = speaker.speak('Beta two.', rate: 0.5, language: 'en');
    await speaker.stop();
    ready.complete();
    await speaking;
    expect(calls, isNot(contains('speak')));

    await speaker.speak('Gamma two.', rate: 0.5, language: 'en');
    expect(calls.last, 'speak');
  });

  test('a verse the device fails to say ends with an error', () async {
    const channel = MethodChannel('flutter_tts');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    // As on Android: speak answers when the text was said or stopped, and
    // an engine error comes as a call of its own.
    Completer<int>? saying;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'speak') return (saying = Completer<int>()).future;
      if (call.method == 'stop') saying?.complete(0);
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final speaker = DeviceSpeaker();
    final speaking = speaker.speak('Beta two.', rate: 0.5, language: 'en');
    final failed = expectLater(speaking, throwsStateError);
    await pumpEventQueue();
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('speak.onError', 'Error from TextToSpeech'),
      ),
      (_) {},
    );
    await failed.timeout(const Duration(seconds: 5));
  });

  final gen = bookByCode('GEN')!;
  final jhn = bookByCode('JHN')!;
  final jud = bookByCode('JUD')!;

  Future<ReaderController> loadedReader({
    BibleBook? book,
    int chapter = 1,
  }) async {
    final c = ReaderController(
      loader: FakeBibleLoader().call,
      book: book,
      chapter: chapter,
    );
    await pumpEventQueue();
    return c;
  }

  test('speakableText turns breaks and indents into single spaces', () {
    expect(
      speakableText('Beta two.${paragraphBreak}Gamma two.'),
      'Beta two. Gamma two.',
    );
    expect(
      speakableText(' Line one$lineBreak  Line two  '),
      'Line one Line two',
    );
  });

  test('spokenLines keeps verses and psalm titles, not headings', () {
    final lines = spokenLines(const [
      Heading('Section heading'),
      Heading('A psalm of David.', isPsalmTitle: true),
      Verse('1', 'First.'),
      Verse('2-3', 'Joined.'),
      Verse('4', '   '),
    ]);
    expect(
      [for (final l in lines) (l.verse, l.text)],
      [(0, 'A psalm of David.'), (1, 'First.'), (2, 'Joined.')],
    );
  });

  test('voiceLanguage picks the voice for a language', () {
    const available = ['en-US', 'pt_BR', 'de-DE', 'de-AT', 'zh-Hans-CN'];
    expect(voiceLanguage(available, 'de'), 'de-DE');
    expect(voiceLanguage(available, 'de-at'), 'de-AT');
    expect(voiceLanguage(available, 'pt'), 'pt_BR');
    expect(voiceLanguage(available, 'grc'), isNull);
  });

  test('an installed Bible is read in its language, and switching to one '
      'stops the reading', () async {
    final german = fakeConf('Deutsch', language: 'de');
    final reader = ReaderController(
      loader: FakeBibleLoader().call,
      installedLoader: (_) async => BibleText.parse(fakeBibleSource('Deutsch')),
    );
    await pumpEventQueue();
    final speaker = FakeSpeaker();
    var noVoice = 0;
    final aloud = ReadAloud(
      reader: reader,
      speaker: speaker,
      onNoVoice: () => noVoice++,
    )..start();
    await pumpEventQueue();
    expect(speaker.languages, ['en']);

    reader.setSwordTranslation(german);
    expect(aloud.state, ReadAloudState.stopped);
    await pumpEventQueue();
    aloud.start();
    await pumpEventQueue();
    expect(speaker.languages.last, 'de');
    aloud.stop();
    expect(noVoice, 0);

    speaker.failWith = const NoVoiceFor('de');
    aloud.start();
    await pumpEventQueue();
    expect(aloud.state, ReadAloudState.stopped);
    expect(noVoice, 1);
  });

  test('reads the chapter verse by verse at the chosen speed', () async {
    final reader = await loadedReader();
    final speaker = FakeSpeaker();
    var speed = ReadAloudSpeed.slow;
    final aloud = ReadAloud(
      reader: reader,
      speaker: speaker,
      speed: () => speed,
    )..start();
    await pumpEventQueue();

    expect(aloud.state, ReadAloudState.playing);
    expect((aloud.book, aloud.chapter, aloud.verse), (gen, 1, 1));
    expect(speaker.said, ['KJV alpha one.']);
    expect(speaker.rates, [ReadAloudSpeed.slow.rate]);

    speed = ReadAloudSpeed.fast;
    await speaker.finish();
    expect(aloud.verse, 2);
    expect(speaker.said.last, 'Beta two. Gamma two.');
    expect(speaker.rates.last, ReadAloudSpeed.fast.rate);
    aloud.dispose();
  });

  test('goes on into the next chapter', () async {
    final reader = await loadedReader(book: gen, chapter: 2);
    final speaker = FakeSpeaker();
    final aloud = ReadAloud(reader: reader, speaker: speaker)..start();
    await pumpEventQueue();
    expect(speaker.said, ['Genesis two one.']);

    // The fake Bible has no Genesis 3, so reading stops when the next
    // chapter is empty.
    await speaker.finish();
    expect((reader.book, reader.chapter), (gen, 3));
    expect(aloud.state, ReadAloudState.stopped);

    reader.goTo(jhn, 1);
    aloud.start();
    await pumpEventQueue();
    await speaker.finish();
    expect((reader.book, reader.chapter), (jhn, 2));
    expect((aloud.book, aloud.chapter, aloud.verse), (jhn, 2, 1));
    expect(speaker.said.last, 'John two one.');
    aloud.dispose();
  });

  test('stops at the end of the Bible', () async {
    final reader = await loadedReader(book: bookByCode('REV'));
    final speaker = FakeSpeaker();
    final aloud = ReadAloud(reader: reader, speaker: speaker)..start();
    await pumpEventQueue();
    // No Revelation text in the fake Bible: nothing to read.
    expect(aloud.state, ReadAloudState.stopped);
    expect(speaker.said, isEmpty);

    reader.goTo(jud, 1);
    aloud.start();
    await pumpEventQueue();
    expect(speaker.said, ['Jude one.']);
    await speaker.finish();
    // Jude 1 is followed by Revelation 1, which the fake Bible lacks.
    expect(aloud.state, ReadAloudState.stopped);
    aloud.dispose();
  });

  test('starts from a chosen verse', () async {
    final reader = await loadedReader(book: jhn, chapter: 3);
    final speaker = FakeSpeaker();
    final aloud = ReadAloud(reader: reader, speaker: speaker)
      ..start(fromVerse: 16);
    await pumpEventQueue();
    expect(aloud.verse, 16);
    expect(speaker.said, ['John three sixteen.']);

    reader.goTo(gen, 1);
    aloud.start(fromVerse: 2);
    await pumpEventQueue();
    expect(aloud.verse, 2);
    aloud.dispose();
  });

  test('pause and resume repeat the current verse', () async {
    final reader = await loadedReader();
    final speaker = FakeSpeaker();
    final aloud = ReadAloud(reader: reader, speaker: speaker)..start();
    await pumpEventQueue();

    aloud.pause();
    await pumpEventQueue();
    expect(aloud.state, ReadAloudState.paused);
    expect(aloud.verse, 1);
    expect(speaker.stops, 1);
    expect(speaker.said, ['KJV alpha one.']);

    aloud.resume();
    await pumpEventQueue();
    expect(aloud.state, ReadAloudState.playing);
    expect(speaker.said, ['KJV alpha one.', 'KJV alpha one.']);
    await speaker.finish();
    expect(aloud.verse, 2);
    aloud.dispose();
  });

  test('keeps reading while the reader scrolls on, then goes on from '
      'the chapter being read', () async {
    final reader = await loadedReader(book: jhn, chapter: 1);
    final speaker = FakeSpeaker();
    final aloud = ReadAloud(reader: reader, speaker: speaker)..start();
    await pumpEventQueue();
    expect(speaker.said, ['John one one.']);

    // Scrolling into John 3 is not being sent there.
    reader.showChapter(jhn, 3);
    expect(aloud.state, ReadAloudState.playing);

    await speaker.finish();
    expect((aloud.book, aloud.chapter), (jhn, 2));
    expect((reader.book, reader.chapter), (jhn, 2));
    expect(speaker.said.last, 'John two one.');
    aloud.dispose();
  });

  test(
    'stops when the reader moves elsewhere or changes translation',
    () async {
      final reader = await loadedReader();
      final speaker = FakeSpeaker();
      final aloud = ReadAloud(reader: reader, speaker: speaker)..start();
      await pumpEventQueue();

      reader.goTo(jhn, 1);
      expect(aloud.state, ReadAloudState.stopped);
      expect(aloud.verse, isNull);

      aloud.start();
      await pumpEventQueue();
      reader.setTranslation(BundledBible.bsb);
      expect(aloud.state, ReadAloudState.stopped);
      aloud.dispose();
    },
  );

  test('stops quietly when text to speech fails', () async {
    final reader = await loadedReader();
    final speaker = FakeSpeaker()..failWith = StateError('no engine');
    final aloud = ReadAloud(reader: reader, speaker: speaker)..start();
    await pumpEventQueue();
    expect(aloud.state, ReadAloudState.stopped);
    aloud.dispose();
  });

  test('reading speed is saved, and unknown values fall back', () {
    final store = MemorySettingsStore();
    AppSettings(store).readAloudSpeed = ReadAloudSpeed.fast;
    expect(store.values[SettingKeys.readAloudSpeed], 'fast');
    expect(AppSettings(store).readAloudSpeed, ReadAloudSpeed.fast);
    expect(
      AppSettings(MemorySettingsStore({SettingKeys.readAloudSpeed: 'warp'}))
          .readAloudSpeed,
      ReadAloudSpeed.normal,
    );
  });

  group('in the app', () {
    Future<FakeSpeaker> pumpApp(WidgetTester tester) async {
      final speaker = FakeSpeaker();
      await tester.pumpWidget(
        FirstDayBibleApp(
          store: MemorySettingsStore(),
          bibleLoader: FakeBibleLoader().call,
          speaker: speaker,
        ),
      );
      await tester.pumpAndSettle();
      return speaker;
    }

    testWidgets('read aloud button reads and shows the controls', (
      tester,
    ) async {
      final speaker = await pumpApp(tester);
      await tester.tap(find.byKey(const ValueKey('reader-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('read-aloud-button')));
      await tester.pumpAndSettle();

      expect(speaker.said, ['KJV alpha one.']);
      expect(find.text('Reading Genesis 1:1'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('read-aloud-pause')));
      await tester.pumpAndSettle();
      expect(find.text('Paused at Genesis 1:1'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('read-aloud-speed')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<ReadAloudSpeed>, 'Slower'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('read-aloud-pause')));
      await tester.pumpAndSettle();
      expect(speaker.rates.last, ReadAloudSpeed.slower.rate);

      await tester.tap(find.byKey(const ValueKey('read-aloud-stop')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('read-aloud-status')), findsNothing);
    });

    testWidgets('verse sheet reads aloud from the tapped verse', (
      tester,
    ) async {
      final speaker = await pumpApp(tester);
      // Tap on the verse's words inside the paragraph.
      final rich = find.textContaining('Gamma two.', findRichText: true).first;
      final paragraph = tester.renderObject<RenderParagraph>(rich);
      final offset = paragraph.text.toPlainText().indexOf('Gamma two.') + 1;
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: offset, extentOffset: offset + 1),
      );
      final origin = paragraph.localToGlobal(Offset.zero);
      await tester.tapAt(origin + boxes.first.toRect().center);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('read-aloud-from-here')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('read-aloud-from-here')));
      await tester.pumpAndSettle();

      expect(speaker.said, ['Beta two. Gamma two.']);
      expect(find.text('Reading Genesis 1:2'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('read-aloud-stop')));
      await tester.pumpAndSettle();
    });

    testWidgets('closing the window being read stops reading', (tester) async {
      final speaker = await pumpApp(tester);
      Future<void> menu(String key) async {
        await tester.tap(find.byKey(const ValueKey('reader-more')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      await menu('new-window-menu');
      await menu('read-aloud-button');
      expect(speaker.said, hasLength(1));
      final windows = tester
          .widget<WindowsArea>(find.byType(WindowsArea))
          .windows;

      // The other window may close; the one being read may not go on.
      final read = windows.active;
      windows.add(ReaderController(loader: FakeBibleLoader().call));
      await tester.pumpAndSettle();
      windows.close(windows.active);
      await tester.pumpAndSettle();
      expect(find.text('Reading Genesis 1:1'), findsOneWidget);
      windows.close(read);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('read-aloud-status')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
