import 'dart:io';

import 'package:firstday_bible/src/rating.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('asks for a rating on the fourth useful day, once a year', () async {
    final dir = await Directory.systemTemp.createTemp('rating');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/rating.json');
    var asked = 0, day = 1, year = 2026;
    RatingAsk at() => RatingAsk(
      file: () async => file,
      ask: () async => asked++,
      now: () => DateTime(year, 12, day),
    );
    for (day = 1; day <= 3; day++) {
      await at().good();
      await at().good(); // twice in a day counts once
    }
    expect(asked, 0);
    day = 9;
    await at().good();
    expect(asked, 1);
    day = 10;
    await at().good();
    expect(asked, 1);
    year = 2027;
    await at().good();
    expect(asked, 2);
    await file.writeAsString('{broken');
    await at().good(); // a damaged file starts over, without an error
    expect(asked, 2);
  });
}
