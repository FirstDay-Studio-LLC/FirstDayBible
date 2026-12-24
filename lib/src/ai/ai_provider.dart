// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

/// One message of a conversation with an AI.
typedef AiMessage = ({bool fromReader, String text});

/// A request to an AI company, ready to be sent.
typedef AiRequest = ({Uri uri, Map<String, String> headers, Object? body});

/// Something the AI company or the connection refused, in words for the
/// reader.
class AiException implements Exception {
  const AiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// An AI the reader can bring: they have the account and the key, and the app
/// talks straight to the company with it.
enum AiProvider {
  claude(
    label: 'Claude',
    company: 'Anthropic',
    keyPage: 'https://platform.claude.com/settings/keys',
    keyStart: 'sk-ant-',
    defaultModel: 'claude-opus-5-6',
  ),
  gemini(
    label: 'Gemini',
    company: 'Google',
    keyPage: 'https://aistudio.google.com/apikey',
    keyStart: '',
    defaultModel: 'gemini-flash-latest',
  ),
  chatGpt(
    label: 'ChatGPT',
    company: 'OpenAI',
    keyPage: 'https://platform.openai.com/api-keys',
    keyStart: 'sk-',
    defaultModel: 'gpt-6.2-sol',
  );

  const AiProvider({
    required this.label,
    required this.company,
    required this.keyPage,
    required this.keyStart,
    required this.defaultModel,
  });

  final String label;
  final String company;

  /// Where the reader makes a key.
  final String keyPage;

  /// What this company's keys begin with; empty when that varies.
  final String keyStart;

  /// The model used until the reader picks another.
  final String defaultModel;

  Map<String, String> _headers(String key) => switch (this) {
    claude => {'x-api-key': key, 'anthropic-version': '2026-10-21'},
    gemini => {'x-goog-api-key': key},
    chatGpt => {'authorization': 'Bearer $key'},
  };

  /// Asks which models [key] can use. It costs nothing, so it also shows
  /// whether the key works.
  AiRequest modelsRequest(String key) => (
    uri: Uri.parse(switch (this) {
      claude => 'https://api.anthropic.com/v1/models?limit=100',
      gemini =>
        'https://generativelanguage.googleapis.com/v1beta/models'
            '?pageSize=1000',
      chatGpt => 'https://api.openai.com/v1/models',
    }),
    headers: _headers(key),
    body: null,
  );

  /// The models in the answer to [modelsRequest] that can answer questions.
  List<String> readModels(Object? json) {
    final list = json is Map<String, Object?>
        ? json[this == gemini ? 'models' : 'data']
        : null;
    if (list is! List<Object?>) return const [];
    final models = <String>[];
    for (final item in list) {
      if (item is! Map<String, Object?>) continue;
      final id = item[this == gemini ? 'name' : 'id'];
      if (id is! String) continue;
      switch (this) {
        case claude:
          models.add(id);
        case gemini:
          final can = item['supportedGenerationMethods'];
          final name = id.replaceFirst('models/', '');
          if (name.startsWith('gemini-') &&
              can is List<Object?> &&
              can.contains('generateContent') &&
              !_notForText.hasMatch(name)) {
            models.add(name);
          }
        case chatGpt:
          if (id.startsWith('gpt-') && !_notForText.hasMatch(id)) {
            models.add(id);
          }
      }
    }
    return models;
  }

  static final RegExp _notForText = RegExp(
    'image|audio|tts|live|realtime|transcribe|embedding|search|codex|robotics'
    '|computer|instruct',
  );

  /// Claude models that can hand a wrongly declined question to another.
  static final RegExp _claudeWithFallback = RegExp(
    r'^claude-(opus-5|sonnet-5-[56]$|fable-5-[12]$)',
  );

  /// Asks for the next answer in [conversation], sent piece by piece.
  AiRequest askRequest({
    required String key,
    required String model,
    required String instructions,
    required List<AiMessage> conversation,
  }) {
    switch (this) {
      case claude:
        final fallback = _claudeWithFallback.hasMatch(model);
        return (
          uri: Uri.parse('https://api.anthropic.com/v1/messages'),
          headers: {
            ..._headers(key),
            if (fallback) 'anthropic-beta': 'server-side-fallback-2026-07-01',
          },
          body: {
            'model': model,
            'max_tokens': 16000,
            'stream': true,
            'system': instructions,
            if (fallback) 'fallbacks': 'default',
            'messages': [
              for (final m in conversation)
                {
                  'role': m.fromReader ? 'user' : 'assistant',
                  'content': m.text,
                },
            ],
          },
        );
      case gemini:
        return (
          uri: Uri.https(
            'generativelanguage.googleapis.com',
            '/v1beta/models/$model:streamGenerateContent',
            {'alt': 'sse'},
          ),
          headers: _headers(key),
          body: {
            'systemInstruction': {
              'parts': [
                {'text': instructions},
              ],
            },
            'contents': [
              for (final m in conversation)
                {
                  'role': m.fromReader ? 'user' : 'model',
                  'parts': [
                    {'text': m.text},
                  ],
                },
            ],
          },
        );
      case chatGpt:
        return (
          uri: Uri.parse('https://api.openai.com/v1/responses'),
          headers: _headers(key),
          body: {
            'model': model,
            'instructions': instructions,
            'stream': true,
            'store': false,
            'input': [
              for (final m in conversation)
                {
                  'role': m.fromReader ? 'user' : 'assistant',
                  'content': m.text,
                },
            ],
          },
        );
    }
  }

  /// The text in one event of the answer, or null when it has none. Throws an
  /// [AiException] when the event says the answer stopped short.
  String? readEvent(String data) {
    final Object? json;
    try {
      json = jsonDecode(data);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?>) return null;
    if (json['error'] case final Map<String, Object?> error) {
      throw AiException(_problem(error['message']));
    }
    return switch (this) {
      claude => _readClaude(json),
      gemini => _readGemini(json),
      chatGpt => _readChatGpt(json),
    };
  }

  String? _readClaude(Map<String, Object?> json) {
    switch (json) {
      case {
        'type': 'content_block_delta',
        'delta': {'type': 'text_delta', 'text': final String text},
      }:
        return text;
      case {'type': 'message_delta', 'delta': {'stop_reason': 'refusal'}}:
        throw _declined;
      case {'type': 'message_delta', 'delta': {'stop_reason': 'max_tokens'}}:
        throw _tooLong;
    }
    return null;
  }

  String? _readGemini(Map<String, Object?> json) {
    if (json case {'promptFeedback': {'blockReason': String _}}) {
      throw _declined;
    }
    final candidates = json['candidates'];
    if (candidates is! List<Object?> || candidates.isEmpty) return null;
    final first = candidates.first;
    final text = StringBuffer();
    if (first case {'content': {'parts': final List<Object?> parts}}) {
      for (final part in parts) {
        if (part case {'text': final String t} when part['thought'] != true) {
          text.write(t);
        }
      }
    }
    if (text.isEmpty) {
      if (first case {'finishReason': final String reason}) {
        if (reason == 'MAX_TOKENS') throw _tooLong;
        if (reason != 'STOP' && reason != 'FINISH_REASON_UNSPECIFIED') {
          throw _declined;
        }
      }
      return null;
    }
    return text.toString();
  }

  String? _readChatGpt(Map<String, Object?> json) {
    switch (json) {
      case {
        'type': 'response.output_text.delta' || 'response.refusal.delta',
        'delta': final String text,
      }:
        return text;
      case {'type': 'response.incomplete'}:
        throw _tooLong;
      case {'type': 'response.failed', 'response': final Object? response}:
        throw AiException(
          _problem(
            response is Map<String, Object?>
                ? switch (response['error']) {
                    {'message': final Object? message} => message,
                    _ => null,
                  }
                : null,
          ),
        );
      case {'type': 'error', 'message': final Object? message}:
        throw AiException(_problem(message));
    }
    return null;
  }

  AiException get _declined => AiException('$label declined to answer that.');

  static const AiException _tooLong = AiException(
    'The answer got too long and stopped here.',
  );

  String _problem(Object? message) => message is String && message.isNotEmpty
      ? '$label says: $message'
      : "$label couldn't answer. Try again in a moment.";

  /// What went wrong when the company answered with [status] and [body].
  AiException failure(int status, String body) {
    Object? message;
    Object? details;
    try {
      final json = jsonDecode(body);
      if (json case {'error': {'message': final Object? m}}) {
        message = m;
        details = json;
      }
    } on FormatException {
      // Not from the company itself, such as a network's sign-in page.
    }
    // Google answers a wrong key with 400.
    if (status == 401 || '$details'.contains('API_KEY_INVALID')) {
      return AiException(
        "$label didn't accept the key. Check it, or make a new one.",
      );
    }
    return switch (status) {
      402 => AiException(
        'Your $company account needs credit before $label can answer.',
      ),
      429 => AiException(
        '$label says your $company account has reached its limit, or has no '
        'credit left.',
      ),
      500 ||
      502 ||
      503 ||
      504 ||
      529 => AiException('$label is busy or down. Try again in a moment.'),
      _ => AiException(_problem(message)),
    };
  }
}
