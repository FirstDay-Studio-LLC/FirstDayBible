// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ai_provider.dart';

/// Sends a request and returns the status and the answer as it arrives.
typedef AiTransport = Future<({int status, Stream<List<int>> body})> Function(
  AiRequest request,
);

/// Talks to the reader's AI, straight from the device with their key.
class AiClient {
  const AiClient({this.send = _send});

  final AiTransport send;

  /// Longest wait for the next piece of an answer. Some models think for a
  /// while before they write.
  static const Duration patience = Duration(minutes: 3);

  static const AiException _offline = AiException(
    'No connection. AI needs the internet; everything else here works '
    'without it.',
  );

  /// The models [key] can use. Throws an [AiException] when it doesn't work.
  Future<List<String>> models(AiProvider provider, String key) async {
    try {
      final answer = await send(provider.modelsRequest(key)).timeout(patience);
      final text = await utf8.decodeStream(answer.body).timeout(patience);
      if (answer.status != 200) throw provider.failure(answer.status, text);
      return provider.readModels(jsonDecode(text));
    } on IOException {
      throw _offline;
    } on TimeoutException {
      throw _offline;
    } on FormatException {
      throw _offline;
    }
  }

  /// The answer, piece by piece. Its errors are [AiException]s.
  Stream<String> ask(
    AiProvider provider, {
    required String key,
    required String model,
    required String instructions,
    required List<AiMessage> conversation,
  }) async* {
    try {
      final answer = await send(
        provider.askRequest(
          key: key,
          model: model,
          instructions: instructions,
          conversation: conversation,
        ),
      ).timeout(patience);
      if (answer.status != 200) {
        throw provider.failure(
          answer.status,
          await utf8.decodeStream(answer.body).timeout(patience),
        );
      }
      final lines = utf8.decoder
          .bind(answer.body.timeout(patience))
          .transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        final text = provider.readEvent(line.substring(5).trim());
        if (text != null && text.isNotEmpty) yield text;
      }
    } on IOException {
      throw _offline;
    } on TimeoutException {
      throw _offline;
    } on FormatException {
      throw _offline;
    }
  }

  static Future<({int status, Stream<List<int>> body})> _send(
    AiRequest request,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final body = request.body;
      final r = body == null
          ? await client.getUrl(request.uri)
          : await client.postUrl(request.uri);
      // The key goes to the company only, never on to another address.
      r.followRedirects = false;
      request.headers.forEach(r.headers.set);
      if (body != null) {
        r.headers.contentType = ContentType.json;
        r.add(utf8.encode(jsonEncode(body)));
      }
      final response = await r.close();
      return (status: response.statusCode, body: _closing(client, response));
    } on Object {
      client.close(force: true);
      rethrow;
    }
  }

  /// [body], closing [client] when it ends or the reader stops it.
  static Stream<List<int>> _closing(
    HttpClient client,
    Stream<List<int>> body,
  ) async* {
    try {
      yield* body;
    } finally {
      client.close(force: true);
    }
  }
}
