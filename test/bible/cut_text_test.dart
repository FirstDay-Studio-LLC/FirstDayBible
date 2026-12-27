// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/cut_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a cut never leaves half an emoji', () {
    expect(cutText('abc', 3), 'abc');
    expect(cutText('abcd', 3), 'abc');
    expect(cutText('ab\u{1F600}', 3), 'ab');
    expect(cutText('ab\u{1F600}c', 4), 'ab\u{1F600}');
  });
}
