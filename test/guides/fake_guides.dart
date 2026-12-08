// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

/// A made-up guide pack for tests. Its text is placeholder only.
String fakeGuidePackJson({bool reviewed = true, String id = 'test-guides'}) =>
    jsonEncode({
      'format': 'fdguide1',
      'id': id,
      'title': 'Test guides',
      'reviewed': reviewed,
      'chapters': {
        'GEN.1': {
          'summary': 'Test summary one.',
          'quiz': [
            {
              'q': 'Test question one?',
              'choices': ['Alpha', 'Beta', 'Gamma'],
              'answer': 1,
              'explain': 'Test explanation one.',
            },
            {
              'q': 'Test question two?',
              'choices': ['Yes', 'No'],
              'answer': 0,
            },
          ],
        },
        'GEN.2': {'summary': 'Test summary two.'},
        'JHN.3': {
          'quiz': [
            {
              'q': 'Test question three?',
              'choices': ['One', 'Two'],
              'answer': 1,
            },
          ],
        },
      },
    });

/// A made-up pack with map places and timeline events. Names, places and
/// years are test values, not content.
String fakeMapGuidePackJson() => jsonEncode({
  'format': 'fdguide1',
  'id': 'test-maps',
  'title': 'Test maps',
  'reviewed': true,
  'chapters': {
    'GEN.12': {
      'places': [
        {'name': 'Place A', 'lat': 31.5, 'lon': 35.0, 'verse': 6},
        {'name': 'Place B', 'lat': 32.0, 'lon': 35.5},
      ],
      'events': [
        {'title': 'Event late', 'year': 30, 'circa': false},
        {'title': 'Event early', 'year': -1500, 'text': 'Test note.'},
      ],
    },
    'GEN.13': {
      'events': [
        {'title': 'Event early', 'year': -1500},
        {'title': 'Event middle', 'year': -500},
      ],
    },
  },
});
