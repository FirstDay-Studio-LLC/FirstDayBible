// Asks for a rating with iPhone's own question, only after the app has been useful on several days, once a year. iPhone
// decides whether it is shown, and people can turn these questions off in its Settings. The days are kept in a small file
// on this device; nothing is sent. Android isn't asked: Google's question needs Google's own closed library.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class RatingAsk {
  RatingAsk({
    Future<File> Function()? file,
    Future<void> Function()? ask,
    DateTime Function()? now,
  }) : _file = file ?? _ownFile,
       _ask = ask ?? _askPhone,
       _now = now ?? DateTime.now;

  final Future<File> Function() _file;
  final Future<void> Function() _ask;
  final DateTime Function() _now;

  /// Different days the app did its job before it asks.
  static const days = 4;

  /// The app did its job just now, and this is a quiet moment. Never throws.
  Future<void> good() async {
    try {
      final file = await _file();
      Object? saved;
      try {
        saved = jsonDecode(await file.readAsString());
      } on Object {
        // none yet, or damaged: start over
      }
      final map = saved is Map ? saved : const <Object?, Object?>{};
      final list = [
        for (final d in map['days'] is List ? map['days'] as List : const [])
          if (d is String) d,
      ];
      var asked = map['asked'];
      final n = _now(), today = '${n.year}-${n.month}-${n.day}';
      final fresh = !list.contains(today);
      if (fresh) list.add(today);
      final due = list.length >= days && asked != n.year;
      if (due) asked = n.year;
      if (!fresh && !due) return;
      if (list.length > days) list.removeRange(0, list.length - days);
      await file.writeAsString(
        jsonEncode({'days': list, 'asked': asked}),
        flush: true,
      );
      if (due) await _ask();
    } on Object {
      // a rating is never worth an error
    }
  }

  static Future<File> _ownFile() async => File(
    '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}rating.json',
  );

  static Future<void> _askPhone() async {
    if (!Platform.isIOS) return;
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    await const MethodChannel('app.firstdaystudio.bible/rating')
        .invokeMethod<void>('ask');
  }
}
