// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('menu-button')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('settings-tile')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('settings-tile')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('theme, accent and text size change the app and are saved', (
    tester,
  ) async {
    final store = MemorySettingsStore();
    await tester.pumpWidget(
      FirstDayBibleApp(store: store, bibleLoader: FakeBibleLoader().call),
    );
    await tester.pumpAndSettle();
    await openSettings(tester);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).last);
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(store.values[SettingKeys.themeMode], 'dark');

    await tester.tap(find.byKey(const ValueKey('black-background')));
    await tester.pumpAndSettle();
    expect(Theme.of(context).scaffoldBackgroundColor, Colors.black);
    expect(store.values[SettingKeys.blackBackground], 1);

    await tester.tap(find.byKey(const ValueKey('accent-red')));
    await tester.pumpAndSettle();
    expect(store.values[SettingKeys.accent], 'red');

    final slider = find.byKey(const ValueKey('text-size'));
    await tester.tap(slider);
    await tester.pumpAndSettle();
    expect(store.values[SettingKeys.textSize], isA<int>());
    final size = store.values[SettingKeys.textSize]! as int;
    expect(size, greaterThan(minTextSize));
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('text-size-preview')))
          .style!
          .fontSize,
      size,
    );
  });

  testWidgets('the reader uses the saved text size', (tester) async {
    await tester.pumpWidget(
      FirstDayBibleApp(
        store: MemorySettingsStore({SettingKeys.textSize: 26}),
        bibleLoader: FakeBibleLoader().call,
      ),
    );
    await tester.pumpAndSettle();
    final verse = tester.widget<RichText>(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains('KJV alpha one.'),
      ),
    );
    final span = (verse.text as TextSpan).children!.single as TextSpan;
    expect(span.style!.fontSize, 26);
  });

  testWidgets('the reader opens where it was left and saves each move', (
    tester,
  ) async {
    final store = MemorySettingsStore({
      SettingKeys.translation: 'ASV',
      SettingKeys.book: 'JHN',
      SettingKeys.chapter: 2,
    });
    await tester.pumpWidget(
      FirstDayBibleApp(store: store, bibleLoader: FakeBibleLoader().call),
    );
    await tester.pumpAndSettle();
    expect(find.text('John 2'), findsOneWidget);
    expect(find.text('American Standard Version (1901)'), findsWidgets);

    await tester.fling(
      find.byKey(const ValueKey('chapter-scroll')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('John 3'), findsOneWidget);
    expect(store.values[SettingKeys.book], 'JHN');
    expect(store.values[SettingKeys.chapter], 3);
    expect(store.values[SettingKeys.translation], 'ASV');
  });
}
