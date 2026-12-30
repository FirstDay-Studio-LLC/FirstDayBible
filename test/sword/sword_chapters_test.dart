// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:firstday_bible/src/backup/kjv_ordinals.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/sword/sword_reader.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:firstday_bible/src/sword/versifications.dart';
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

  test('a module with verse numbers the app does not know is refused', () {
    for (final (system, allowed) in [
      ('KJV', true),
      ('KJVA', true),
      ('NRSV', true),
      ('Vulg', true),
      ('Synodal', true),
      ('SomethingNew', false),
    ]) {
      expect(
        fakeConf('V', versification: system).useDecision.allowed,
        allowed,
        reason: system,
      );
    }
  });

  test('the King James numbering is the one the bundled KJV has', () {
    for (final isNt in [false, true]) {
      final offset = isNt
          ? verseRefToKjvOrdinal(VerseRef(bookByCode('MAT')!, 1, 1))! - 4
          : 0;
      final slots = swordSlots('', isNt: isNt);
      var verses = 0;
      for (final (i, slot) in slots.indexed) {
        if (slot == null || slot.verse == 0) continue;
        verses++;
        final ref = VerseRef(
          bibleBooks[slot.bookIndex],
          slot.chapter,
          slot.verse,
        );
        expect(verseRefToKjvOrdinal(ref), i + offset, reason: ref.label);
      }
      expect(verses, isNt ? 7957 : 23145);
      // The Apocrypha comes after.
      expect(swordSlots('KJVA', isNt: isNt).take(slots.length), slots);
    }
  });

  test('Hebrew and Vulgate Bibles have their verses in place', () {
    // Psalm titles count as verses, books have another order, and Joel and
    // Malachi other chapters.
    const verses = {
      'PSA.3.9': 'Salvation belongs.',
      'JOL.3.1': 'Afterwards.',
      'JOL.4.21': 'The end of Joel.',
      'MAL.3.24': 'The end of Malachi.',
      'NEH.13.31': 'The end of Nehemiah.',
    };
    final hebrew = SwordReader.readBible(
      fakeConf('Hebrew', versification: 'MT'),
      numberedModuleFiles('MT', verses),
    );
    String at(String code, int chapter, String verse) => hebrew
        .verses(bookByCode(code)!, chapter)
        .singleWhere((v) => v.number == verse)
        .text;
    expect(at('PSA', 3, '9'), 'Salvation belongs.');
    expect(at('JOL', 2, '28'), 'Afterwards.');
    expect(at('JOL', 3, '21'), 'The end of Joel.');
    expect(at('MAL', 4, '6'), 'The end of Malachi.');
    expect(at('NEH', 13, '31'), 'The end of Nehemiah.');
    final one = SwordReader.readBible(
      fakeConf('Hebrew', versification: 'MT'),
      numberedModuleFiles('MT', verses),
      only: (bookByCode('JOL')!, 2),
    );
    expect(one.verses(bookByCode('JOL')!, 2).single.number, '28');
    expect(one.verses(bookByCode('JOL')!, 3), isEmpty);

    final vulgate = SwordReader.readBible(
      fakeConf('Latin', versification: 'Vulg'),
      numberedModuleFiles('Vulg', {
        'PSA.22.1': 'The Lord rules.',
        'DAN.14.1': 'Left out.',
        'MAL.4.6': 'The end.',
        'REV.22.21': 'Amen.',
      }),
    );
    expect(
      vulgate.verses(bookByCode('PSA')!, 22).single.text,
      'The Lord rules.',
    );
    expect(vulgate.verses(bookByCode('MAL')!, 4).single.number, '6');
    expect(vulgate.verses(revelation, 22).single.number, '21');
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

  test('a module named after a folder above is refused', () async {
    final root = Directory.systemTemp.createTempSync('support');
    addTearDown(() => root.deleteSync(recursive: true));
    final notes = File('${root.path}/annotations.json')
      ..writeAsStringSync('{}');
    final store = DeviceSwordModuleStore(Directory('${root.path}/modules'));
    await store.load();
    final files = fakeModuleFiles({'JHN.3.16': 'Three sixteen.'});
    for (final id in ['.', '..', '.hidden']) {
      await expectLater(
        store.installFromFiles(fakeConf(id), files),
        throwsA(anything),
        reason: id,
      );
      expect(SwordModuleList.validId.hasMatch(id), isFalse);
    }
    expect(notes.existsSync(), isTrue);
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

  test('installing over a damaged module clears its entry', () async {
    final folder = Directory.systemTemp.createTempSync('modules');
    addTearDown(() => folder.deleteSync(recursive: true));
    Directory('${folder.path}/Mine').createSync();
    File('${folder.path}/Mine/module.conf').writeAsStringSync('nonsense');
    final store = DeviceSwordModuleStore(folder);
    await store.load();
    expect(store.unreadableModules, ['Mine']);

    await store.installFromFiles(
      fakeConf('Mine'),
      fakeModuleFiles({'JHN.3.16': 'Three sixteen.'}),
    );
    expect(store.unreadableModules, isEmpty);
    // Uninstalling the damaged copy must not delete the new one.
    await store.removeUnreadable('Mine');
    final bible = await store.loadBible('Mine');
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
