// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/reader/commentary_view.dart';
import 'package:firstday_bible/src/reader/reader_windows.dart';
import 'package:firstday_bible/src/reader/windows_area.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../plans/fake_plans.dart';
import '../study/fake_interlinear.dart';
import '../study/fake_lexicon.dart';
import '../sword/fake_module.dart';
import 'fake_bible.dart';

void main() {
  late MemorySettingsStore store;
  late MemorySwordModuleStore modules;

  setUp(() async {
    store = MemorySettingsStore();
    modules = MemorySwordModuleStore();
    await modules.load();
    await modules.installFromFiles(
      fakeConf('Notes', commentary: true),
      fakeModuleFiles({
        'GEN.1.1': 'About the first verse.',
        'JHN.3.16': 'About John three.',
      }),
    );
  });

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(400, 900),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FirstDayBibleApp(
        key: UniqueKey(),
        store: store,
        swordStore: modules,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
        lexiconLoader: fakeLexiconLoader,
        interlinearLoader: fakeInterlinearLoader,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> newWindow(WidgetTester tester) async {
    await tap(tester, 'reader-more');
    await tap(tester, 'new-window-menu');
  }

  ReaderWindows windows(WidgetTester tester) =>
      tester.widget<WindowsArea>(find.byType(WindowsArea)).windows;

  List<ReaderWindow> seen(WidgetTester tester) => windows(tester).visible;

  test('a saved window survives, a damaged one is dropped', () {
    const saved = 'JHN.3|kjv|asv|Notes|psa';
    final s = WindowState.parse(saved)!;
    expect(s.encode(), saved);
    expect(s.together, isFalse);
    expect(s.commentary, 'Notes');
    expect(WindowState.parseAll([saved, 'JHN.3|kjv', 'x|kjv|||p', 7, '']), [
      isA<WindowState>(),
    ]);
  });

  testWidgets('one window has no window bar', (tester) async {
    await start(tester);
    expect(find.byKey(const ValueKey('window-title-1')), findsNothing);
  });

  testWidgets('a new window shows below and moves along', (tester) async {
    await start(tester);
    await newWindow(tester);
    expect(find.text('KJV · Genesis 1'), findsNWidgets(2));
    final first = tester.getRect(find.byKey(const ValueKey('window-1')));
    final second = tester.getRect(find.byKey(const ValueKey('window-2')));
    expect(second.top, greaterThanOrEqualTo(first.bottom));

    seen(tester).last.controller.goTo(seen(tester).last.controller.book, 2);
    await tester.pumpAndSettle();
    expect(find.text('KJV · Genesis 2'), findsNWidgets(2));

    // Not once it is told to stay.
    await tap(tester, 'window-menu-1');
    await tap(tester, 'window-together');
    windows(tester).activate(seen(tester).last);
    seen(tester).last.controller.goTo(seen(tester).last.controller.book, 1);
    await tester.pumpAndSettle();
    expect(find.text('KJV · Genesis 1'), findsOneWidget);
    expect(find.text('KJV · Genesis 2'), findsOneWidget);
  });

  testWidgets('windows sit side by side on a wide screen', (tester) async {
    await start(tester, size: const Size(900, 500));
    await newWindow(tester);
    final first = tester.getRect(find.byKey(const ValueKey('window-1')));
    final second = tester.getRect(find.byKey(const ValueKey('window-2')));
    expect(second.left, greaterThanOrEqualTo(first.right));
    await tester.drag(
      find.byKey(const ValueKey('window-divider-2')),
      const Offset(100, 0),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const ValueKey('window-1'))).width,
      greaterThan(first.width + 50),
    );
  });

  testWidgets('pinned windows stay; one unpinned shows at a time', (
    tester,
  ) async {
    await start(tester);
    await newWindow(tester);
    await newWindow(tester);
    expect(seen(tester), hasLength(3));
    await tap(tester, 'window-pin-2');
    expect(seen(tester), hasLength(3));
    await tap(tester, 'window-pin-3');
    expect(seen(tester).map((w) => w.id), [1, 3]);

    await tap(tester, 'window-show-2');
    expect(seen(tester).map((w) => w.id), [1, 2]);
    expect(windows(tester).active.id, 2);

    // A link in the pinned window opens in the one that isn't.
    final all = windows(tester);
    expect(all.linkTarget(all.all.first).id, 2);
    expect(all.linkTarget(all.all[1]).id, 2);
  });

  testWidgets('puts away, brings back, fills and closes', (tester) async {
    await start(tester);
    await newWindow(tester);
    await tap(tester, 'window-menu-2');
    await tap(tester, 'window-hide');
    expect(find.byKey(const ValueKey('window-2')), findsNothing);
    await tap(tester, 'window-show-2');
    expect(find.byKey(const ValueKey('window-2')), findsOneWidget);

    await tap(tester, 'window-menu-1');
    await tap(tester, 'window-fill');
    expect(seen(tester).map((w) => w.id), [1]);
    await tap(tester, 'window-menu-1');
    await tap(tester, 'window-fill');
    expect(seen(tester), hasLength(2));

    await tap(tester, 'window-menu-1');
    await tap(tester, 'window-close');
    expect(windows(tester).all.single.id, 2);
    expect(find.byKey(const ValueKey('window-title-2')), findsNothing);
  });

  testWidgets('four windows is the most', (tester) async {
    await start(tester);
    for (var i = 0; i < 4; i++) {
      await newWindow(tester);
    }
    expect(windows(tester).all, hasLength(maxWindows));
    expect(find.textContaining('is the most'), findsOneWidget);
  });

  testWidgets('a window shows a commentary that follows the verse', (
    tester,
  ) async {
    await start(tester);
    await newWindow(tester);
    await tap(tester, 'window-menu-2');
    await tap(tester, 'window-content');
    await tap(tester, 'window-show-Notes');
    expect(find.byType(CommentaryView), findsOneWidget);
    expect(
      find.textContaining('About the first verse.', findRichText: true),
      findsOneWidget,
    );
    final all = windows(tester)..activate(seen(tester).first);
    all.active.controller.openPassage(
      Passage.verses(VerseRef(bookByCode('JHN')!, 3, 16)),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('About John three.', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('a commentary goes back up with the reader to the top of a '
      'chapter', (tester) async {
    await modules.installFromFiles(
      fakeConf('Long', commentary: true),
      fakeModuleFiles({
        'GEN.1.1': 'About the first verse.',
        'GEN.1.2': 'About the second verse. ' * 200,
        'GEN.1.3': 'About the third verse. ' * 200,
      }),
    );
    await start(tester);
    await newWindow(tester);
    windows(tester).setCommentary(seen(tester).last, 'Long');
    await tester.pumpAndSettle();
    double scrolled() => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(const ValueKey('commentary-scroll')),
            matching: find.byType(Scrollable),
          ),
        )
        .position
        .pixels;
    final all = windows(tester)..activate(seen(tester).first);
    final gen = bookByCode('GEN')!;
    all.active.controller.openPassage(Passage.verses(VerseRef(gen, 1, 3)));
    await tester.pumpAndSettle();
    expect(scrolled(), greaterThan(0));
    all.active.controller.goTo(gen, 1);
    await tester.pumpAndSettle();
    expect(scrolled(), 0);
  });

  testWidgets('the windows are there again after a restart', (tester) async {
    await start(tester);
    await newWindow(tester);
    await tap(tester, 'window-pin-1');
    windows(tester).activate(seen(tester).last);
    seen(tester).last.controller.goTo(seen(tester).last.controller.book, 2);
    await tester.pumpAndSettle();

    await start(tester);
    final all = windows(tester);
    expect(all.all, hasLength(2));
    expect(all.all.map((w) => w.pinned), [false, true]);
    expect(find.text('KJV · Genesis 2'), findsNWidgets(2));
  });
}
