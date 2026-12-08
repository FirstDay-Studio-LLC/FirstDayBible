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
