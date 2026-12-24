// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:typed_data';

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/share/share_card.dart';
import 'package:firstday_bible/src/share/share_content.dart';
import 'package:firstday_bible/src/share/share_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';

class FakeSharer implements ImageSharer {
  final List<(Uint8List, String, String)> shared = [];
  bool fail = false;

  @override
  Future<void> share(
    Uint8List png, {
    required String fileName,
    required String text,
    Rect? origin,
  }) async {
    if (fail) throw StateError('no share sheet');
    shared.add((png, fileName, text));
  }
}

void main() {
  final bible = BibleText.parse(fakeBibleSource('WEB'));
  final genesis = bookByCode('GEN')!;

  Future<void> tapShare(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(find.text('Share'));
      // Drawing the image happens in the engine, outside fake time.
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
  }

  testWidgets('verse preview adds verses and shares a PNG', (tester) async {
    final sharer = FakeSharer();
    await tester.pumpWidget(
      MaterialApp(
        home: SharePreviewPage.verse(
          bible: bible,
          ref: VerseRef(genesis, 1, 1),
          sharer: sharer,
        ),
      ),
    );
    expect(find.text('1 verse'), findsOneWidget);
    expect(find.text('Genesis 1:1 · WEB'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('share-more-verses')));
    await tester.pump();
    expect(find.text('2 verses'), findsOneWidget);
    expect(find.text('Genesis 1:1-2 · WEB'), findsOneWidget);
    expect(find.text('WEB alpha one. Beta two. Gamma two.'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pump();
    final card = tester.widget<ShareCard>(find.byType(ShareCard));
    expect(card.style, ShareCardStyle.dark);

    await tapShare(tester);
    expect(sharer.shared, hasLength(1));
    final (png, name, text) = sharer.shared.single;
    // PNG signature, and an image three times the card's width.
    expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    final width = ByteData.sublistView(png, 16, 20).getUint32(0);
    expect(width, (shareCardWidth * shareImageScale).round());
    expect(name, 'Genesis-1-1-2-WEB.png');
    expect(text, contains('Genesis 1:1-2 (WEB)'));
  });

  testWidgets('day preview shows the passages', (tester) async {
    final sharer = FakeSharer()..fail = true;
    await tester.pumpWidget(
      MaterialApp(
        home: SharePreviewPage(
          content: const DayShare(
            planName: 'Test plan',
            day: 2,
            days: 3,
            passages: ['John 1', 'John 3:16'],
            date: 'Wed, Dec 9, 2026',
          ),
          sharer: sharer,
        ),
      ),
    );
    expect(find.text('Test plan'), findsOneWidget);
    expect(find.text('Day 2 of 3 · Wed, Dec 9, 2026'), findsOneWidget);
    expect(find.text('John 3:16'), findsOneWidget);
    expect(find.byKey(const ValueKey('share-more-verses')), findsNothing);

    await tapShare(tester);
    expect(find.text('The image could not be shared.'), findsOneWidget);
  });

  testWidgets('the verse sheet opens the share preview', (tester) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore(),
        annotationStore: MemoryAnnotationStore(),
        bibleLoader: FakeBibleLoader().call,
      ),
    );
    await tester.pumpAndSettle();
    final rich = find.textContaining('Gamma two.', findRichText: true).first;
    final paragraph = tester.renderObject<RenderParagraph>(rich);
    final offset = paragraph.text.toPlainText().indexOf('Gamma two.') + 1;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: offset, extentOffset: offset + 1),
    );
    await tester.tapAt(
      paragraph.localToGlobal(Offset.zero) + boxes.first.toRect().center,
    );
    // A second tap could still come, so a single tap waits for it.
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('share-verse')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('share-verse')));
    await tester.pumpAndSettle();
    expect(find.byType(SharePreviewPage), findsOneWidget);
    expect(find.text('Genesis 1:2 · KJV'), findsOneWidget);
    expect(find.text('Beta two. Gamma two.'), findsOneWidget);
  });

  testWidgets('a missing verse shows a message', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SharePreviewPage.verse(
          bible: bible,
          ref: VerseRef(genesis, 1, 9),
          sharer: FakeSharer(),
        ),
      ),
    );
    expect(find.text('This verse could not be found.'), findsOneWidget);
  });
}
