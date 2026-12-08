// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/guides/chapter_guide.dart';
import 'package:firstday_bible/src/guides/guide_page.dart';
import 'package:firstday_bible/src/guides/place_map.dart';
import 'package:firstday_bible/src/guides/timeline_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_guides.dart';

void main() {
  final pack = GuidePack.parse(fakeMapGuidePackJson());

  String withChapter(Map<String, Object?> chapter) => jsonEncode({
    'format': 'fdguide1',
    'id': 'x',
    'title': 'X',
    'reviewed': true,
    'chapters': {'GEN.12': chapter},
  });

  group('format', () {
    test('reads places and events', () {
      final gen12 = pack.chapters['GEN.12']!;
      expect(gen12.summary, isNull);
      expect(gen12.quiz, isEmpty);
      expect(gen12.places.map((p) => p.name), ['Place A', 'Place B']);
      expect(gen12.places.first.latitude, 31.5);
      expect(gen12.places.first.verse, 6);
      expect(gen12.places.last.verse, isNull);
      expect(gen12.events.first.circa, isFalse);
      expect(gen12.events.last.circa, isTrue);
      expect(gen12.events.last.text, 'Test note.');
    });

    test('a chapter with only places is not empty', () {
      final p = GuidePack.parse(
        withChapter({
          'places': [
            {'name': 'A', 'lat': 1, 'lon': 2},
          ],
        }),
      );
      expect(p.chapters['GEN.12']!.places.single.longitude, 2.0);
    });

    test('refuses bad places and events', () {
      for (final bad in <Map<String, Object?>>[
        {'places': 'A'},
        {
          'places': [
            {'name': 'A', 'lat': 91, 'lon': 0},
          ],
        },
        {
          'places': [
            {'name': 'A', 'lat': 0, 'lon': -181},
          ],
        },
        {
          'places': [
            {'name': 'A', 'lat': '1', 'lon': 0},
          ],
        },
        {
          'places': [
            {'name': '', 'lat': 0, 'lon': 0},
          ],
        },
        {
          'places': [
            {'name': 'A', 'lat': 0, 'lon': 0, 'verse': 0},
          ],
        },
        {
          'places': [
            for (var i = 0; i <= maxGuidePlaces; i++)
              {'name': 'A', 'lat': 0, 'lon': 0},
          ],
        },
        {
          'events': [
            {'title': 'A', 'year': 0},
          ],
        },
        {
          'events': [
            {'title': 'A', 'year': -5000},
          ],
        },
        {
          'events': [
            {'title': 'A', 'year': 30.5},
          ],
        },
        {
          'events': [
            {'title': 'A', 'year': 30, 'circa': 'yes'},
          ],
        },
        {'places': <Object?>[], 'events': <Object?>[]},
      ]) {
        expect(
          () => GuidePack.parse(withChapter(bad)),
          throwsA(isA<GuidePackFormatException>()),
          reason: '$bad',
        );
      }
    });
  });

  group('timeline', () {
    test('formats years', () {
      expect(formatTimelineYear(-1446, circa: true), 'c. 1446 BC');
      expect(formatTimelineYear(30), 'AD 30');
    });

    test('sorts by year and drops repeats', () {
      final events = [for (final g in pack.chapters.values) ...g.events];
      expect(sortedTimelineEvents(events).map((e) => e.title), [
        'Event early',
        'Event middle',
        'Event late',
      ]);
    });

    test('places years on the bar', () {
      expect(timelineFraction(-2200, -2200, 100), 0);
      expect(timelineFraction(100, -2200, 100), 1);
      expect(timelineFraction(5000, -2200, 100), 1);
      // 1 BC and AD 1 are next to each other.
      expect(
        timelineFraction(1, -10, 10) - timelineFraction(-1, -10, 10),
        closeTo(1 / 19, 1e-9),
      );
    });
  });

  group('map', () {
    test('bounds hold every place and keep a sensible shape', () {
      final places = pack.chapters['GEN.12']!.places;
      final bounds = MapBounds.around(places);
      expect(places.every(bounds.contains), isTrue);
      expect(bounds.aspectRatio, inInclusiveRange(0.74, 1.61));
      final a = bounds.project(places.first, const Size(100, 100));
      final b = bounds.project(places.last, const Size(100, 100));
      // Place B is north-east of place A.
      expect(b.dx, greaterThan(a.dx));
      expect(b.dy, lessThan(a.dy));
    });

    test('one place still gets a map', () {
      final bounds = MapBounds.around([
        GuidePlace(name: 'A', latitude: 31, longitude: 35),
      ]);
      expect(bounds.north - bounds.south, greaterThanOrEqualTo(1));
    });

    test('uses a base map only if it covers every place', () {
      final places = pack.chapters['GEN.12']!.places;
      const small = BaseMap(
        asset: 'small.png',
        bounds: MapBounds(south: 31, north: 31.8, west: 34, east: 36),
      );
      const big = BaseMap(
        asset: 'big.png',
        bounds: MapBounds(south: 29, north: 34, west: 33, east: 37),
      );
      expect(PlaceMap(places: places, baseMaps: const [small]).baseMap, isNull);
      expect(
        PlaceMap(places: places, baseMaps: const [small, big]).baseMap,
        same(big),
      );
    });
  });

  testWidgets('guide page shows the map and timeline', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final library = GuideLibrary([pack]);
    await tester.pumpWidget(
      MaterialApp(
        home: ChapterGuidePage(
          title: 'Genesis 12-13',
          guides: library.forPassage(Passage.tryParse('GEN.12.1-13.18')!),
        ),
      ),
    );
    expect(find.text('Map'), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-map')), findsOneWidget);
    expect(find.text('Place A'), findsOneWidget);
    expect(find.text('Genesis 12:6'), findsOneWidget);
    expect(find.bySemanticsLabel('Map of Place A, Place B'), findsOneWidget);
    expect(find.text('Timeline'), findsOneWidget);
    expect(find.text('c. 1500 BC'), findsOneWidget);
    expect(find.text('AD 30'), findsOneWidget);
    expect(find.text('Event middle'), findsOneWidget);
    // No quiz in this pack, so no score.
    expect(find.byKey(const ValueKey('quiz-score')), findsNothing);
    semantics.dispose();
  });

  testWidgets('guide page without places or events has no map', (tester) async {
    final other = GuidePack.parse(fakeGuidePackJson());
    await tester.pumpWidget(
      MaterialApp(
        home: ChapterGuidePage(
          title: 'Genesis 2',
          guides: GuideLibrary([other]).forPassage(Passage.tryParse('GEN.2')!),
        ),
      ),
    );
    expect(find.text('Map'), findsNothing);
    expect(find.text('Timeline'), findsNothing);
  });
}
