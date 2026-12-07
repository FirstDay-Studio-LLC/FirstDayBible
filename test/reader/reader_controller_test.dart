// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/reader/reader_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_bible.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final gen = bookByCode('GEN')!;
  final exo = bookByCode('EXO')!;
  final rev = bookByCode('REV')!;

  test('starts at Genesis 1 in the default translation and loads it', () async {
    final loader = FakeBibleLoader();
    final c = ReaderController(loader: loader.call);
    expect(c.translation, defaultBible);
    expect(c.book, gen);
    expect(c.chapter, 1);
    expect(c.isLoading, isTrue);
    await pumpEventQueue();
    expect(c.isLoading, isFalse);
    expect(c.text!.abbreviation, defaultBible.abbreviation);
    expect(c.items.whereType<Verse>(), hasLength(2));
    expect(loader.calls, [defaultBible]);
  });

  test('next and previous cross book boundaries and stop at the ends', () {
    final c = ReaderController(loader: FakeBibleLoader().call);
    expect(c.hasPrevious, isFalse);
    c.previous();
    expect((c.book, c.chapter), (gen, 1));

    c.goTo(gen, 50);
    c.next();
    expect((c.book, c.chapter), (exo, 1));
    c.previous();
    expect((c.book, c.chapter), (gen, 50));

    c.goTo(rev, 22);
    expect(c.hasNext, isFalse);
    c.next();
    expect((c.book, c.chapter), (rev, 22));
  });

  test('goTo keeps the chapter inside the book', () {
    final c = ReaderController(loader: FakeBibleLoader().call)..goTo(gen, 99);
    expect(c.chapter, 50);
    c.goTo(gen, 0);
    expect(c.chapter, 1);
  });

  test('each translation is loaded once', () async {
    final loader = FakeBibleLoader();
    final c = ReaderController(loader: loader.call);
    c
      ..setTranslation(BundledBible.kjv)
      ..setTranslation(BundledBible.bsb)
      ..setTranslation(BundledBible.kjv);
    await pumpEventQueue();
    expect(loader.calls, [BundledBible.bsb, BundledBible.kjv]);
    expect(c.text!.abbreviation, 'KJV');
  });

  test('a failed load reports an error and can be retried', () async {
    var fail = true;
    Future<BibleText> loader(BundledBible b) async {
      if (fail) throw const FormatException('broken');
      return BibleText.parse(fakeBibleSource(b.abbreviation));
    }

    final c = ReaderController(loader: loader);
    await pumpEventQueue();
    expect(c.error, isA<FormatException>());
    expect(c.text, isNull);

    fail = false;
    c.retry();
    expect(c.error, isNull);
    await pumpEventQueue();
    expect(c.text, isNotNull);
  });

  test('the bundled loader opens a real Bible in the background', () async {
    final text = await loadBundledBibleInBackground(BundledBible.kjv);
    final verses = text.verses(bookByCode('JHN')!, 3).toList();
    expect(verses.firstWhere((v) => v.number == '16').text, contains('God'));
  });
}
