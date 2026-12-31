// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/church/church_client.dart';
import 'package:firstday_bible/src/church/church_connection.dart';
import 'package:firstday_bible/src/church/church_page.dart';
import 'package:firstday_bible/src/church/sermon_notes.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../plans/fake_plans.dart';
import '../reader/fake_bible.dart';
import '../study/fake_interlinear.dart';
import '../study/fake_lexicon.dart';

void main() {
  group('My Church flow', () {
    testWidgets('connects, saves sermon note, jumps to reader, adds plan', (
      tester,
    ) async {
      final client = ChurchClient(
        httpGet: (uri) async {
          if (uri.path.endsWith('/app/api/v1/home')) {
            return Uint8List.fromList(
              utf8.encode(
                jsonEncode({
                  'church': {
                    'name': 'Oak Hill Congregation',
                    'color': '#183656',
                    'members_only': false,
                  },
                  'modules': {'sermons': true},
                  'sermons': [
                    {
                      'id': '7',
                      'title': 'Beginning of Creation',
                      'speaker': 'Brother Lee',
                      'date': '2026-12-06',
                      'date_label': 'Dec 6, 2026',
                      'scripture': 'Genesis 1:1',
                      'description': 'First chapter study.',
                    },
                  ],
                }),
              ),
            );
          }
          throw FormatException('Unexpected $uri');
        },
      );

      final store = MemorySettingsStore();
      await tester.pumpWidget(
        FirstDayBibleApp(
          store: store,
          bibleLoader: FakeBibleLoader().call,
          planLoader: fakePlanLoader,
          lexiconLoader: fakeLexiconLoader,
          interlinearLoader: fakeInterlinearLoader,
          churchClient: client,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('menu-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('menu-church')));
      await tester.tap(find.byKey(const ValueKey('menu-church')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('church-input')),
        'oakhill',
      );
      await tester.tap(find.byKey(const ValueKey('church-connect-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('church-name')), findsOneWidget);
      expect(find.text('Oak Hill Congregation'), findsOneWidget);
      expect(find.byKey(const ValueKey('sermon-7')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sermon-7')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('sermon-note-field')),
        'Remember Genesis 1:1 context.',
      );
      await tester.tap(find.byKey(const ValueKey('sermon-note-save')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('sermon-open-scripture')));
      await tester.pumpAndSettle();
      expect(find.text('Genesis 1'), findsOneWidget);

      // Re-open My Church and paste a #FDPLAN1 reading plan into Today.
      await tester.tap(find.byKey(const ValueKey('menu-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('menu-church')));
      await tester.tap(find.byKey(const ValueKey('menu-church')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('church-add-plan-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paste text'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('church-plan-input')),
        '#FDPLAN1\toakhill-plan\tOak Hill Plan\nD\tGEN.1\n',
      );
      await tester.tap(find.byKey(const ValueKey('church-plan-save')));
      await tester.pumpAndSettle();
      expect(find.text('Oak Hill Plan'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('menu-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('menu-today')));
      await tester.tap(find.byKey(const ValueKey('menu-today')));
      await tester.pumpAndSettle();

      expect(find.text('Oak Hill Plan'), findsOneWidget);
    });

    testWidgets(
      'deep link with church param offers non-silent connect prompt',
      (tester) async {
        await tester.pumpWidget(
          FirstDayBibleApp(
            store: MemorySettingsStore(),
            bibleLoader: FakeBibleLoader().call,
            planLoader: fakePlanLoader,
            lexiconLoader: fakeLexiconLoader,
            interlinearLoader: fakeInterlinearLoader,
            initialLink: 'https://firstdaysites.com/bible/GEN.1.1?church=grace',
            // My Church is on only with Sites live or a church client given
            churchClient: ChurchClient(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Connect to church "grace"?'), findsOneWidget);
      },
    );

    testWidgets('a link to another church offers it beside the old one', (
      tester,
    ) async {
      final asked = <String>[];
      final client = ChurchClient(
        httpGet: (uri) async {
          asked.add(uri.host);
          return utf8.encode(
            jsonEncode({
              'church': {'name': uri.host.split('.').first},
            }),
          );
        },
      );
      final church = ChurchStore(MemorySettingsStore());
      final notes = SermonNotesStore(MemorySettingsStore());
      addTearDown(church.dispose);
      addTearDown(notes.dispose);
      await church.saveConnection(
        ChurchConnection(
          input: 'oakhill',
          baseUrl: 'https://oakhill.firstdaysites.com',
          name: 'oakhill',
          themeColorHex: '',
          membersOnly: false,
          sermonsEnabled: true,
          readingPlanUrl: '',
          sermons: const [],
          lastSyncedUtc: DateTime.utc(2026),
        ),
      );
      Future<void> open(String slug) => tester.pumpWidget(
        MaterialApp(
          home: ChurchPage(
            key: ValueKey(slug),
            churchStore: church,
            sermonNotes: notes,
            client: client,
            initialInput: slug,
          ),
        ),
      );

      await open('oakhill');
      expect(find.byKey(const ValueKey('church-input')), findsNothing);

      await open('grace');
      expect(find.text('oakhill'), findsOneWidget);
      // Refresh stays with the church it belongs to.
      await tester.tap(find.byKey(const ValueKey('church-refresh-button')));
      await tester.pumpAndSettle();
      expect(asked, ['oakhill.firstdaysites.com']);
      expect(church.connection!.name, 'oakhill');

      await tester.tap(find.byKey(const ValueKey('church-connect-button')));
      await tester.pumpAndSettle();
      expect(church.connection!.name, 'grace');
      expect(find.byKey(const ValueKey('church-input')), findsNothing);
      expect(find.text('oakhill'), findsNothing);
    });
  });
}
