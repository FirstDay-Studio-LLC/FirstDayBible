// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

String _longBible(String abbreviation) => [
  '$bibleFileMagic\t$abbreviation\tLong $abbreviation',
  'B\tGEN',
  for (var c = 1; c <= 3; c++) ...[
    'C\t$c',
    for (var v = 1; v <= 40; v++) 'V\t$v\tGEN $c:$v words.',
  ],
].join('\n');

void main() {
  /// Every change of the phone's own bars, newest last.
  final modes = <Object?>[];

  setUp(() {
    modes.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
            modes.add(call.arguments);
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(400, 800),
    BundledBible? compareWith,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemorySettingsStore();
    await ReadingPlace(
      BundledBible.kjv,
      bookByCode('GEN')!,
      1,
      compareWith: compareWith,
    ).save(store);
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: store,
        bibleLoader: (bible) =>
            Future.value(BibleText.parse(_longBible(bible.abbreviation))),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> doubleTap(WidgetTester tester, Offset at) async {
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
  }

  final bar = find.byType(AppBar);
  final bottomBar = find.byKey(const ValueKey('bottom-bar'));
  final scroll = find.byKey(const ValueKey('chapter-scroll'));

  testWidgets('double-tapping the text turns full screen on and off', (
    tester,
  ) async {
    await start(tester);
    await tester.drag(scroll, const Offset(0, -300));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position;
    final before = position.pixels;
    expect(before, greaterThan(0));

    await doubleTap(tester, tester.getCenter(scroll));
    expect(bar, findsNothing);
    expect(bottomBar, findsNothing);
    expect(modes, ['SystemUiMode.immersiveSticky']);
    // No verse menu opened, and the place in the chapter is kept.
    expect(find.byType(BottomSheet), findsNothing);
    expect(position.pixels, before);

    await doubleTap(tester, tester.getCenter(scroll));
    expect(bar, findsOneWidget);
    expect(bottomBar, findsOneWidget);
    expect(modes.last, 'SystemUiMode.edgeToEdge');
    expect(position.pixels, before);
  });

  testWidgets('Back leaves full screen first', (tester) async {
    await start(tester);
    await doubleTap(tester, tester.getCenter(scroll));
    expect(bar, findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(bar, findsOneWidget);
  });

  testWidgets("the phone's bars come back while another page is open", (
    tester,
  ) async {
    await start(tester);
    await doubleTap(tester, tester.getCenter(scroll));
    final navigator = Navigator.of(tester.element(find.byType(ReaderPage)));
    navigator
        .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()))
        .ignore();
    await tester.pumpAndSettle();
    expect(modes.last, 'SystemUiMode.edgeToEdge');
    navigator.pop();
    await tester.pumpAndSettle();
    expect(modes.last, 'SystemUiMode.immersiveSticky');
    expect(bar, findsNothing);
  });

  testWidgets('a tablet hides its side menu too', (tester) async {
    await start(tester, size: const Size(1200, 800));
    final menu = find.byKey(const ValueKey('settings-tile'));
    expect(menu, findsOneWidget);
    await doubleTap(tester, tester.getCenter(scroll));
    expect(menu, findsNothing);
    await doubleTap(tester, tester.getCenter(scroll));
    expect(menu, findsOneWidget);
  });

  testWidgets('tapping Next twice quickly is not a double tap', (tester) async {
    await start(tester, compareWith: BundledBible.asv);
    final next = find.text('Next');
    await tester.scrollUntilVisible(
      next,
      400,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('compare-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(next));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(tester.getCenter(next));
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    expect(bar, findsOneWidget);
    expect(modes, isEmpty);
    expect(find.textContaining('Genesis 1'), findsNothing);
  });
}
