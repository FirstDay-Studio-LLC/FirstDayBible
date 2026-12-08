// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/memorize/memory_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Made-up sentence, not Bible text.
  const text = 'The quick, brown fox "jumps" over the lazy dog — again!';

  group('splitWords', () {
    test('keeps punctuation beside the word', () {
      final parts = splitWords(text);
      expect(parts[1], ('', 'quick', ','));
      expect(parts[4], ('"', 'jumps', '"'));
      expect(parts[9], ('—', '', ''));
      expect(parts.last, ('', 'again', '!'));
    });

    test('keeps an apostrophe inside a word', () {
      expect(splitWords("the Lord's day").elementAt(1), ('', "Lord's", ''));
    });
  });

  group('hideWords', () {
    test('read level hides nothing, blank hides every word', () {
      expect(hideWords(text, MemoryLevel.read).where((w) => w.hidden), isEmpty);
      final blank = hideWords(text, MemoryLevel.blank);
      expect(
        blank.where((w) => w.hidden).length,
        blank.where((w) => w.word.isNotEmpty).length,
      );
      // The dash alone is never hidden.
      expect(blank[9].hidden, isFalse);
    });

    test('each level hides what the one before hid, and more', () {
      Set<int> hiddenAt(MemoryLevel level) {
        final words = hideWords(text, level, seed: 7);
        return {
          for (var i = 0; i < words.length; i++)
            if (words[i].hidden) i,
        };
      }

      var before = <int>{};
      for (final level in MemoryLevel.values.skip(1)) {
        final now = hiddenAt(level);
        expect(now.containsAll(before), isTrue, reason: level.name);
        expect(now.length, greaterThanOrEqualTo(before.length));
        before = now;
      }
      expect(hiddenAt(MemoryLevel.half).length, 5); // 10 words / 2
      expect(hiddenAt(MemoryLevel.some).length, 3); // ceil(10 / 4)
    });

    test('the same seed hides the same words', () {
      final a = hideWords(text, MemoryLevel.half, seed: stableSeed('JHN.3.16'));
      final b = hideWords(text, MemoryLevel.half, seed: stableSeed('JHN.3.16'));
      expect([for (final w in a) w.hidden], [for (final w in b) w.hidden]);
      expect(stableSeed('JHN.3.16'), isNot(stableSeed('JHN.3.17')));
    });

    test('shows a blank, or the first letter', () {
      const word = MemoryWord('"', 'jumps', '",', hidden: true);
      expect(word.shown(firstLetter: false), '"_____",');
      expect(word.shown(firstLetter: true), '"j____",');
      const short = MemoryWord('', 'a', '', hidden: true);
      expect(short.shown(firstLetter: false), '__');
      const shown = MemoryWord('', 'dog', '.', hidden: false);
      expect(shown.shown(firstLetter: true), 'dog.');
    });
  });

  group('MemoryLevel', () {
    test('steps and saved index', () {
      expect(MemoryLevel.read.easier, isNull);
      expect(MemoryLevel.blank.harder, isNull);
      expect(MemoryLevel.some.harder, MemoryLevel.half);
      expect(MemoryLevel.fromIndex(2), MemoryLevel.half);
      expect(MemoryLevel.fromIndex(99), MemoryLevel.read);
      expect(MemoryLevel.fromIndex('2'), MemoryLevel.read);
    });
  });

  group('checkRecitation', () {
    test('word for word ignores case and punctuation', () {
      final r = checkRecitation(
        text,
        'the quick brown fox jumps over the lazy dog again',
      );
      expect(r.matched, 10);
      expect(r.total, 10);
      expect(r.extra, 0);
      expect(r.percent, 100);
    });

    test('a missed word only costs that word', () {
      final r = checkRecitation(
        text,
        'The quick fox jumps over the lazy dog again',
      );
      expect(r.matched, 9);
      expect(
        [
          for (final (w, got) in r.words)
            if (!got) w.word,
        ],
        ['brown'],
      );
      expect(r.percent, 90);
    });

    test('extra words lower the score', () {
      final r = checkRecitation('one two three four', 'one two and three four');
      expect(r.matched, 4);
      expect(r.extra, 1);
      expect(r.percent, 88); // (4 - 0.5) / 4
    });

    test('words out of order', () {
      final r = checkRecitation('one two three four', 'four three two one');
      expect(r.matched, 1);
      expect(r.score, 0);
    });

    test('empty and huge answers are safe', () {
      expect(checkRecitation(text, '').percent, 0);
      expect(checkRecitation('', 'anything').score, 0);
      final huge = List.filled(5000, 'word').join(' ');
      final r = checkRecitation('word word', huge);
      expect(r.matched, 2);
      expect(r.score, 0);
    });
  });
}
