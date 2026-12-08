// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Writes the bundled reading plans to assets/plans/<id>.txt. Days are
// balanced by the number of words in the bundled BSB text.
//
//   dart run tool/build_plans.dart

import 'dart:convert';
import 'dart:io';

import 'package:firstday_bible/src/bible/bible_text.dart';

import 'plan_definitions.dart';

void main() {
  final bsb = BibleText.parse(
    utf8.decode(
      gzip.decode(File('assets/bibles/BSB.fdb.gz').readAsBytesSync()),
    ),
  );
  Directory('assets/plans').createSync(recursive: true);
  for (final def in splitPlans) {
    final plan = def.build(bsb);
    File('assets/plans/${plan.id}.txt').writeAsStringSync(plan.toText());
    stdout.writeln('${plan.id}: ${plan.length} days');
  }
}
