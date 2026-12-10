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

  test('previous can open the chapter at its end', () {
    final c = ReaderController(loader: FakeBibleLoader().call)..goTo(exo, 1);
    bool? seenAtEnd;
    c.addListener(() => seenAtEnd = c.openAtEnd);
    c.previous(atEnd: true);
    expect((c.book, c.chapter, c.openAtEnd, seenAtEnd), (gen, 50, true, true));
    c.next();
    expect(c.openAtEnd, isFalse);
    c.previous();
    expect(c.openAtEnd, isFalse);
    // At Genesis 1 nothing changes.
    c
      ..goTo(gen, 1)
      ..previous(atEnd: true);
    expect(c.openAtEnd, isFalse);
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
      ..setTranslation(BundledBible.bsb)
      ..setTranslation(BundledBible.kjv)
      ..setTranslation(BundledBible.bsb);
    await pumpEventQueue();
    expect(loader.calls, [BundledBible.kjv, BundledBible.bsb]);
    expect(c.text!.abbreviation, 'BSB');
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

  test('split view loads a second translation and can be turned off', () async {
    final loader = FakeBibleLoader();
    final c = ReaderController(loader: loader.call)
      ..setCompareWith(BundledBible.bsb);
    expect(c.compareWith, BundledBible.bsb);
    expect(c.compareText, isNull);
    await pumpEventQueue();
    expect(c.compareText!.abbreviation, 'BSB');
    expect(c.compareItems.whereType<Verse>(), hasLength(2));
    expect(loader.calls, [BundledBible.kjv, BundledBible.bsb]);

    c.setCompareWith(null);
    expect(c.compareWith, isNull);
    expect(c.compareText, isNull);
    expect(c.compareItems, isEmpty);
  });

  test('comparing with the main translation turns split view off', () {
    final c = ReaderController(loader: FakeBibleLoader().call)
      ..setCompareWith(BundledBible.bsb)
      ..setCompareWith(BundledBible.kjv);
    expect(c.compareWith, isNull);

    final same = ReaderController(
      loader: FakeBibleLoader().call,
      compareWith: defaultBible,
    );
    expect(same.compareWith, isNull);
  });

  test('picking the compared translation as main swaps the two', () async {
    final c = ReaderController(
      loader: FakeBibleLoader().call,
      compareWith: BundledBible.web,
    )..setTranslation(BundledBible.web);
    expect(c.translation, BundledBible.web);
    expect(c.compareWith, BundledBible.kjv);
    await pumpEventQueue();
    expect(c.text!.abbreviation, 'WEB');
    expect(c.compareText!.abbreviation, 'KJV');
  });

  test('a failed compare load reports an error and can be retried', () async {
    var fail = true;
    Future<BibleText> loader(BundledBible b) async {
      if (fail && b == BundledBible.asv) throw const FormatException('x');
      return BibleText.parse(fakeBibleSource(b.abbreviation));
    }

    final c = ReaderController(loader: loader)
      ..setCompareWith(BundledBible.asv);
    await pumpEventQueue();
    expect(c.error, isNull);
    expect(c.compareError, isA<FormatException>());

    fail = false;
    c.retry();
    await pumpEventQueue();
    expect(c.compareError, isNull);
    expect(c.compareText!.abbreviation, 'ASV');
  });

  test('the bundled loader opens a real Bible in the background', () async {
    final text = await loadBundledBibleInBackground(BundledBible.kjv);
    final verses = text.verses(bookByCode('JHN')!, 3).toList();
    expect(verses.firstWhere((v) => v.number == '16').text, contains('God'));
  });
}
