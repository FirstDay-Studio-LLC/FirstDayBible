// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

import 'package:firstday_bible/src/church/church_client.dart';
import 'package:firstday_bible/src/church/church_connection.dart';
import 'package:firstday_bible/src/church/sermon_notes.dart';
import 'package:firstday_bible/src/plans/reading_plan.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Church URL & scripture helpers', () {
    test('normalizes church slugs and validates HTTPS URLs', () {
      expect(
        normalizeChurchBaseUrl('grace'),
        'https://grace.firstdaysites.com',
      );
      expect(
        normalizeChurchBaseUrl('gracechurch.org/'),
        'https://gracechurch.org',
      );
      expect(
        normalizeChurchBaseUrl('https://OakHill.Example.org/c/main/'),
        'https://oakhill.example.org/c/main',
      );
      expect(normalizeChurchBaseUrl('http://gracechurch.org'), isNull);
      expect(normalizeChurchBaseUrl(''), isNull);
      expect(normalizeChurchBaseUrl('grace?bad=1'), isNull);
    });

    test('parses human and USFM scripture references', () {
      final jhn = parseChurchScripture('John 3:16-18');
      expect(jhn?.code, 'JHN.3.16-18');

      final psa = parseChurchScripture('Psalm 23');
      expect(psa?.code, 'PSA.23');

      final usfm = parseChurchScripture('1CO.13.4');
      expect(usfm?.code, '1CO.13.4');

      expect(parseChurchScripture('Not a book 99:1'), isNull);
    });
  });

  group('ChurchClient, ChurchStore & SermonNotesStore', () {
    test(
      'fetches home, searches sermons, and loads church reading plan',
      () async {
        final uris = <Uri>[];
        final client = ChurchClient(
          httpGet: (uri) async {
            uris.add(uri);
            if (uri.path.endsWith('/app/api/v1/home')) {
              return Uint8List.fromList(
                utf8.encode(
                  jsonEncode({
                    'church': {
                      'name': 'Grace Church',
                      'color': '#1F7A72',
                      'members_only': false,
                    },
                    'modules': {'sermons': true},
                    'sermons': [
                      {
                        'id': '10',
                        'title': 'Shepherd Care',
                        'speaker': 'Elder Smith',
                        'date': '2026-12-06',
                        'date_label': 'Dec 6, 2026',
                        'scripture': 'Psalm 23',
                        'description': 'Morning lesson.',
                      },
                    ],
                  }),
                ),
              );
            }
            if (uri.path.endsWith('/app/api/v1/sermons')) {
              return Uint8List.fromList(
                utf8.encode(
                  jsonEncode({
                    'sermons': [
                      {
                        'id': '11',
                        'title': 'Light of the World',
                        'scripture': 'John 8:12',
                      },
                    ],
                    'more': false,
                    'next': 30,
                  }),
                ),
              );
            }
            if (uri.path.endsWith('/plan.fdplan')) {
              return Uint8List.fromList(
                utf8.encode(
                  '#FDPLAN1\tgrace-advent\tGrace Reading Plan\n'
                  '#description\tCongregation weekly readings\n'
                  'D\tPSA.23\n'
                  'D\tJHN.1\n',
                ),
              );
            }
            throw FormatException('Unexpected $uri');
          },
        );

        final home = await client.fetchHome('https://grace.firstdaysites.com');
        expect(home.name, 'Grace Church');
        expect(home.sermons.single.title, 'Shepherd Care');

        final search = await client.fetchSermons(
          'https://grace.firstdaysites.com',
          query: 'light',
        );
        expect(uris.last.queryParameters['q'], 'light');
        expect(search.sermons.single.title, 'Light of the World');

        final plan = ReadingPlan.parse(
          await client.fetchReadingPlanSource(
            Uri.parse('https://grace.firstdaysites.com/plan.fdplan'),
          ),
        );
        expect(plan.id, 'grace-advent');
        expect(plan.length, 2);

        await expectLater(
          client.fetchReadingPlanSource(
            Uri.parse('http://grace.firstdaysites.com/p'),
          ),
          throwsFormatException,
        );
      },
    );

    test(
      'persists church connection, reading plan, and offline sermon notes',
      () async {
        final store = MemorySettingsStore({
          SettingKeys.churchConnection: '{not-valid-json',
          SettingKeys.sermonNotes: '[bad',
        });
        final churchStore = ChurchStore(store);
        final notesStore = SermonNotesStore(store);
        expect(churchStore.connection, isNull);
        expect(notesStore.allNotes, isEmpty);

        await churchStore.saveConnection(
          ChurchConnection(
            input: 'grace',
            baseUrl: 'https://grace.firstdaysites.com',
            name: 'Grace Church',
          ),
        );
        await churchStore.saveReadingPlan(
          '#FDPLAN1\tgrace-plan\tGrace Plan\nD\tJHN.1\n',
        );
        await notesStore.saveNote(
          churchUrl: 'https://grace.firstdaysites.com',
          sermonId: '42',
          sermonTitle: 'Grace Upon Grace',
          scripture: 'John 1:16',
          body: 'Saved offline reflection.',
          now: DateTime.utc(2026, 12, 12),
        );

        final reloadedChurch = ChurchStore(store);
        final reloadedNotes = SermonNotesStore(store);
        expect(reloadedChurch.connection?.name, 'Grace Church');
        expect(reloadedChurch.readingPlan?.id, 'grace-plan');
        expect(
          reloadedNotes.noteFor('https://grace.firstdaysites.com', '42')?.body,
          'Saved offline reflection.',
        );
      },
    );
  });
}
