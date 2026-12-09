// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_bible.dart';

void main() {
  // Small phones: iPhone SE (375 wide) and a small Android phone (360).
  for (final width in [360.0, 375.0]) {
    for (final (code, chapter, title) in [
      ('GEN', 1, 'Genesis 1'),
      ('1TH', 5, '1 Thessalonians 5'),
      ('SNG', 8, 'Song of Solomon 8'),
    ]) {
      testWidgets('"$title" stays whole on one line at $width wide', (
        tester,
      ) async {
        tester.view
          ..physicalSize = Size(width, 700)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final store = MemorySettingsStore();
        await ReadingPlace(
          BundledBible.kjv,
          bookByCode(code)!,
          chapter,
        ).save(store);
        await tester.pumpWidget(
          FirstDayBibleApp(store: store, bibleLoader: FakeBibleLoader().call),
        );
        await tester.pumpAndSettle();

        final text = find.descendant(
          of: find.byKey(const ValueKey('passage-title')),
          matching: find.text(title),
        );
        expect(text, findsOneWidget);
        final style = tester.widget<Text>(text).style!;
        final painter = TextPainter(
          text: TextSpan(text: title, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        // One line, never cut off: the title box is as tall as one line
        // and the text inside it isn't clipped.
        expect(painter.computeLineMetrics(), hasLength(1));
        final box = tester.getSize(find.byKey(const ValueKey('passage-title')));
        expect(box.height, lessThanOrEqualTo(painter.height + 0.5));
        if (const bool.fromEnvironment('PRINT_SCALE')) {
          // ignore: avoid_print
          print(
            '$width $title ${(box.width / painter.width).toStringAsFixed(2)}',
          );
        }
        painter.dispose();
      });
    }
  }
}
