// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:firstday_bible/src/ai/ai_client.dart';
import 'package:firstday_bible/src/ai/ai_provider.dart';

/// Stands in for the AI companies: keeps what it was asked and answers with
/// [status] and [body].
class FakeAi {
  final List<AiRequest> requests = [];
  int status = 200;
  String body = '';

  /// Thrown in place of an answer.
  Exception? error;

  late final AiClient client = AiClient(
    send: (request) async {
      requests.add(request);
      if (error case final error?) throw error;
      // In small pieces, as a network may cut it anywhere.
      final bytes = utf8.encode(body);
      return (
        status: status,
        body: Stream.fromIterable([
          for (var i = 0; i < bytes.length; i += 7)
            bytes.sublist(i, i + 7 > bytes.length ? bytes.length : i + 7),
        ]),
      );
    },
  );

  /// Answers with these events.
  void events(List<Object> events) =>
      body = events.map((e) => 'data: ${jsonEncode(e)}\n\n').join();
}
