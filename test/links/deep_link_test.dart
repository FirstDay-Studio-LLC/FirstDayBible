// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/annotations/study_pad.dart';
import 'package:firstday_bible/src/annotations/study_pads_page.dart';
import 'package:firstday_bible/src/annotations/verse_actions.dart';
import 'package:firstday_bible/src/annotations/verse_mark.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/links/deep_link.dart';
import 'package:firstday_bible/src/reader/reader_page.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../reader/fake_bible.dart';

T _parse<T extends DeepLink>(String url) => DeepLink.tryParse(url)! as T;

Future<void> _pushLink(WidgetTester tester, String url) async {
  final message = const JSONMethodCodec().encodeMethodCall(
    MethodCall('pushRouteInformation', <String, Object>{'location': url}),
  );
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    message,
    (_) {},
  );
  await tester.pumpAndSettle();
}

void main() {
  group('DeepLink.tryParse', () {
    test('parses web, custom-scheme and relative passage links', () {
      final web = _parse<PassageDeepLink>(
        'https://firstdaysites.com/bible/JHN.3.16-18?t=BSB&church=grace',
      );
      expect(web.passage.code, 'JHN.3.16-18');
      expect(web.translation, BundledBible.bsb);
      expect(web.church, 'grace');
      expect(
        web.toWebUri().toString(),
        'https://firstdaysites.com/bible/JHN.3.16-18?t=BSB&church=grace',
      );
      expect(
        web.toAppUri().toString(),
        'firstdaybible://bible/JHN.3.16-18?t=BSB&church=grace',
      );

      final app = _parse<PassageDeepLink>('firstdaybible://bible/PSA.23');
      expect(app.passage.code, 'PSA.23');
      expect(app.passage.isWholeChapter, isTrue);
      expect(app.translation, isNull);

      final crossChapter = _parse<PassageDeepLink>(
        '/bible/ROM.8.28-ROM.9.5?t=asv',
      );
      expect(crossChapter.passage.code, 'ROM.8.28-ROM.9.5');
      expect(crossChapter.translation, BundledBible.asv);

      final www = _parse<PassageDeepLink>(
        'https://www.firstdaysites.com/bible/GEN.1.1?t=unknown&church=Bad/Slug',
      );
      expect(www.passage.code, 'GEN.1.1');
      expect(www.translation, isNull);
      expect(www.church, isNull);
    });

    test('parses study pad and note links and round-trips URIs', () {
      final pad = _parse<PadDeepLink>(
        'https://firstdaysites.com/bible/pad/pad42',
      );
      expect(pad.padId, 'pad42');
      expect(
        pad.toWebUri().toString(),
        'https://firstdaysites.com/bible/pad/pad42',
      );
      expect(pad.toAppUri().toString(), 'firstdaybible://bible/pad/pad42');

      final note = _parse<NoteDeepLink>('firstdaybible://bible/note/jhn.3.16');
      expect(note.verse, VerseRef(bookByCode('JHN')!, 3, 16));
      expect(
        note.toWebUri().toString(),
        'https://firstdaysites.com/bible/note/JHN.3.16',
      );
      expect(note.toAppUri().toString(), 'firstdaybible://bible/note/JHN.3.16');
    });

    test('rejects untrusted hosts, bad schemes, oversize and bad ids', () {
      for (final bad in [
        null,
        '',
        '/',
        'http://firstdaysites.com/bible/JHN.3.16',
        'https://evil.example/bible/JHN.3.16',
        'https://user@firstdaysites.com/bible/JHN.3.16',
        'https://firstdaysites.com:8443/bible/JHN.3.16',
        'javascript:alert(1)',
        'firstdaybible://other/JHN.3.16',
        'https://firstdaysites.com/other/JHN.3.16',
        'https://firstdaysites.com/bible/NOTABOOK.1.1',
        'https://firstdaysites.com/bible/pad/BAD_ID!',
        'https://firstdaysites.com/bible/pad/a/b',
        'https://firstdaysites.com/bible/note/GEN.999.1',
        'https://firstdaysites.com/bible/JHN.3.16/${'a' * 520}',
        // Percent-encoding that isn't text.
        'https://firstdaysites.com/bible/%FF',
        'firstdaybible://bible/JHN.3.16?t=%FF',
      ]) {
        expect(DeepLink.tryParse(bad), isNull, reason: '$bad');
      }
    });
  });

  group('in the app', () {
    testWidgets('cold-start passage link opens the book, verse and Bible', (
      tester,
    ) async {
      await tester.pumpWidget(
        FirstDayBibleApp(
          store: MemorySettingsStore(),
          bibleLoader: FakeBibleLoader().call,
          initialLink: 'https://firstdaysites.com/bible/JHN.3.16?t=BSB',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('John 3'), findsOneWidget);
      expect(find.text('Berean Standard Bible'), findsWidgets);
      final reader = tester.widget<ReaderPage>(find.byType(ReaderPage));
      expect(reader.controller.focusStart, 16);
      expect(reader.controller.translation, BundledBible.bsb);
    });

    testWidgets('a link it does not know leaves the reader as it is', (
      tester,
    ) async {
      await tester.pumpWidget(
        FirstDayBibleApp(
          store: MemorySettingsStore(),
          bibleLoader: FakeBibleLoader().call,
        ),
      );
      await tester.pumpAndSettle();
      await _pushLink(tester, 'https://firstdaysites.com/bible/NOTABOOK.1');
      expect(find.byType(ReaderPage, skipOffstage: false), findsOneWidget);
    });

    testWidgets('warm-start deep link returns to reader and opens passage', (
      tester,
    ) async {
      await tester.pumpWidget(
        FirstDayBibleApp(
          store: MemorySettingsStore(),
          bibleLoader: FakeBibleLoader().call,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('menu-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('settings-tile')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-tile')));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);

      await _pushLink(tester, 'firstdaybible://bible/GEN.2.1?t=ASV');

      expect(find.text('Settings'), findsNothing);
      expect(find.text('Genesis 2'), findsOneWidget);
      expect(find.text('American Standard Version (1901)'), findsWidgets);
    });

    testWidgets('pad link opens a saved study pad or explains when missing', (
      tester,
    ) async {
      final now = DateTime.utc(2026, 12, 10);
      final saved = encodeAnnotations(
        const [],
        pads: [StudyPad(id: 'pad1', title: 'Sermon notes', created: now)],
      );
      await tester.pumpWidget(
        FirstDayBibleApp(
          store: MemorySettingsStore(),
          annotationStore: MemoryAnnotationStore(saved),
          bibleLoader: FakeBibleLoader().call,
          initialLink: 'https://firstdaysites.com/bible/pad/pad1',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StudyPadPage), findsOneWidget);
      expect(find.text('Sermon notes'), findsOneWidget);

      await _pushLink(tester, '/bible/pad/missing99');
      expect(find.byType(StudyPadPage), findsNothing);
      expect(
        find.text('That study pad is not on this device.'),
        findsOneWidget,
      );
    });

    testWidgets('note link opens the note dialog or explains when missing', (
      tester,
    ) async {
      final now = DateTime.utc(2026, 12, 10);
      final gen12 = VerseRef(bookByCode('GEN')!, 1, 2);
      final saved = encodeAnnotations([
        VerseMark(ref: gen12, note: 'Key verse', created: now),
      ]);
      await tester.pumpWidget(
        FirstDayBibleApp(
          store: MemorySettingsStore(),
          annotationStore: MemoryAnnotationStore(saved),
          bibleLoader: FakeBibleLoader().call,
          initialLink: 'firstdaybible://bible/note/GEN.1.2',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NoteDialog), findsOneWidget);
      expect(find.text('Key verse'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await _pushLink(tester, '/bible/note/JHN.3.16');
      expect(find.text('John 3'), findsOneWidget);
      expect(
        find.text('No note for John 3:16 on this device.'),
        findsOneWidget,
      );
    });
  });
}
