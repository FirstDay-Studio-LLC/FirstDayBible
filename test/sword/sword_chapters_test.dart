// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/sword/sword_reader.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_module.dart';

void main() {
  final (john, jude, revelation) = (
    bookByCode('JHN')!,
    bookByCode('JUD')!,
    bookByCode('REV')!,
  );

  test('a Bible with NRSV numbering keeps its verses in place', () {
    final bible = SwordReader.readBible(
      fakeConf('Newer', versification: 'NRSV'),
      fakeModuleFiles(
        {
          '3JN.1.14': 'Third John fourteen.',
          'JUD.1.3': 'Jude three.',
          'REV.12.17': 'Revelation twelve.',
          'REV.13.1': 'Revelation thirteen.',
          'REV.22.21': 'The last verse.',
        },
        extra: (ref) => switch (ref.book.code) {
          'JUD' => 1,
          'REV' => ref.chapter > 12 ? 2 : 1,
          _ => 0,
        },
      ),
    );
    String at(BibleBook book, int chapter, String verse) =>
        bible.verses(book, chapter).singleWhere((v) => v.number == verse).text;
    expect(at(bookByCode('3JN')!, 1, '14'), 'Third John fourteen.');
    expect(at(jude, 1, '3'), 'Jude three.');
    expect(at(revelation, 12, '17'), 'Revelation twelve.');
    expect(at(revelation, 13, '1'), 'Revelation thirteen.');
    expect(at(revelation, 22, '21'), 'The last verse.');
  });

  test('a module compressed by chapter is read', () {
    final files = compressedByChapter(
      fakeModuleFiles({'JHN.3.16': 'Three sixteen.'}),
    );
    final conf = fakeConf(
      'Small',
      extra: {'moddrv': 'zText', 'compresstype': 'ZIP'},
    );
    final bible = SwordReader.readBible(conf, files);
    expect(bible.verses(john, 3).single.text, 'Three sixteen.');
    expect(
      fakeConf(
        'Old',
        extra: {'moddrv': 'zText', 'compresstype': 'LZSS'},
      ).useDecision.allowed,
      isFalse,
    );
  });

  test('a module with verse numbers of its own is refused', () {
    for (final (system, allowed) in [
      ('KJV', true),
      ('KJVA', true),
      ('NRSV', true),
      ('Vulg', false),
      ('Synodal', false),
    ]) {
      expect(
        fakeConf('V', versification: system).useDecision.allowed,
        allowed,
        reason: system,
      );
    }
  });

  test('a note covers the verses after it in its chapter', () {
    final notes = SwordReader.readCommentary(
      fakeConf('Notes', commentary: true),
      fakeModuleFiles({'JHN.3.16': 'About sixteen.', 'JHN.4.2': 'Later.'}),
    );
    expect(notes.noteCovering(VerseRef(john, 3, 18)), (
      verse: 16,
      note: 'About sixteen.',
    ));
    expect(notes.noteCovering(VerseRef(john, 3, 15)), isNull);
    expect(notes.noteCovering(VerseRef(john, 4, 1)), isNull);
  });

  test('installing again counts, so kept text is read anew', () async {
    final store = MemorySwordModuleStore();
    await store.load();
    final files = fakeModuleFiles({'JHN.3.16': 'Three sixteen.'});
    expect(store.installCount('Mine'), 0);
    await store.installFromFiles(fakeConf('Mine'), files);
    await store.installFromFiles(fakeConf('Mine'), files);
    expect(store.installCount('Mine'), 2);
  });

  test('an install that fails leaves the module that was there', () async {
    final folder = Directory.systemTemp.createTempSync('modules');
    addTearDown(() => folder.deleteSync(recursive: true));
    final store = DeviceSwordModuleStore(folder);
    await store.load();
    final files = fakeModuleFiles({'JHN.3.16': 'Three sixteen.'});
    await store.installFromFiles(fakeConf('Mine'), files);

    // `blocked` is a file, so nothing can be written under it.
    await expectLater(
      store.writeModule(fakeConf('Mine'), {
        ...files,
        'blocked': Uint8List(1),
        'blocked/part': Uint8List(1),
      }),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      store.writeModule(fakeConf('Fresh'), {
        'blocked': Uint8List(1),
        'blocked/part': Uint8List(1),
      }),
      throwsA(isA<FileSystemException>()),
    );

    final again = DeviceSwordModuleStore(folder);
    await again.load();
    expect(again.installedModules.map((m) => m.id), ['Mine']);
    expect(again.unreadableModules, isEmpty);
    final bible = await again.loadBible('Mine');
    expect(bible.verses(john, 3).single.text, 'Three sixteen.');
  });

  test(
    'one chapter is read off the main isolate, without the others',
    () async {
      final folder = Directory.systemTemp.createTempSync('modules');
      addTearDown(() => folder.deleteSync(recursive: true));
      final store = DeviceSwordModuleStore(folder);
      // Something listening to the store must not be sent along.
      final listener = _Unsendable();
      store.addListener(listener.call);
      await store.load();
      await store.installFromFiles(
        fakeConf('Mine'),
        fakeModuleFiles({'JHN.1.1': 'One one.', 'JHN.3.16': 'Three sixteen.'}),
      );
      await store.installFromFiles(
        fakeConf('Notes', commentary: true),
        fakeModuleFiles({'JHN.3.16': 'About sixteen.', 'JHN.4.1': 'Later.'}),
      );

      final chapter = await store.loadBibleChapter('Mine', john, 3);
      expect(chapter.verses(john, 3).single.text, 'Three sixteen.');
      expect(chapter.verses(john, 1), isEmpty);
      final whole = await store.loadBible('Mine');
      expect(whole.verses(john, 1).single.text, 'One one.');
      final notes = await store.loadCommentaryChapter('Notes', john, 3);
      expect(notes.noteForVerse(VerseRef(john, 3, 16)), 'About sixteen.');
      expect(notes.noteForVerse(VerseRef(john, 4, 1)), isNull);
    },
  );
}

/// A listener holding something that can't be sent to another isolate.
class _Unsendable {
  final ReceivePort _port = ReceivePort()..close();
  int calls = 0;

  void call() => calls += _port.hashCode.sign;
}
