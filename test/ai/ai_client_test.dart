// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';

import 'package:firstday_bible/src/ai/ai_account.dart';
import 'package:firstday_bible/src/ai/ai_provider.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_ai.dart';

void main() {
  late FakeAi ai;
  setUp(() => ai = FakeAi());

  const talk = <AiMessage>[
    (fromReader: true, text: 'One?'),
    (fromReader: false, text: 'Yes.'),
    (fromReader: true, text: 'Two?'),
  ];

  Future<String> ask(AiProvider p, {String? model}) => ai.client
      .ask(
        p,
        key: 'secret',
        model: model ?? p.defaultModel,
        instructions: 'Be kind.',
        conversation: talk,
      )
      .join();

  Matcher says(String text) => throwsA(
    isA<AiException>().having((e) => e.message, 'message', contains(text)),
  );

  test('Claude: request and streamed answer', () async {
    ai.events([
      {'type': 'message_start', 'message': <String, Object?>{}},
      {
        'type': 'content_block_delta',
        'delta': {'type': 'thinking_delta', 'thinking': 'hm'},
      },
      {
        'type': 'content_block_delta',
        'delta': {'type': 'text_delta', 'text': 'λόγος '},
      },
      {
        'type': 'content_block_delta',
        'delta': {'type': 'text_delta', 'text': 'word'},
      },
      {
        'type': 'message_delta',
        'delta': {'stop_reason': 'end_turn'},
      },
    ]);
    expect(await ask(AiProvider.claude), 'λόγος word');
    final r = ai.requests.single;
    expect('${r.uri}', 'https://api.anthropic.com/v1/messages');
    expect(r.headers['x-api-key'], 'secret');
    expect(r.headers['anthropic-version'], '2026-10-21');
    final body = r.body! as Map<String, Object?>;
    expect(body['system'], 'Be kind.');
    expect(body['fallbacks'], 'default');
    expect(body['messages'], [
      {'role': 'user', 'content': 'One?'},
      {'role': 'assistant', 'content': 'Yes.'},
      {'role': 'user', 'content': 'Two?'},
    ]);

    await ask(AiProvider.claude, model: 'claude-haiku-5-5');
    expect(ai.requests.last.body.toString(), isNot(contains('fallbacks')));
    expect(ai.requests.last.headers, isNot(contains('anthropic-beta')));
  });

  test('Gemini: request and streamed answer without its thoughts', () async {
    ai.events([
      {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'hm', 'thought': true},
                {'text': 'In the '},
              ],
            },
          },
        ],
      },
      {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'beginning'},
              ],
            },
            'finishReason': 'STOP',
          },
        ],
      },
    ]);
    expect(await ask(AiProvider.gemini), 'In the beginning');
    final r = ai.requests.single;
    expect(
      '${r.uri}',
      'https://generativelanguage.googleapis.com/v1beta/models/'
          'gemini-flash-latest:streamGenerateContent?alt=sse',
    );
    // The key is never in the address, which can end up in logs.
    expect(r.headers['x-goog-api-key'], 'secret');
    expect(jsonEncode(r.body), contains('"role":"model"'));
  });

  test('ChatGPT: request and streamed answer', () async {
    ai.events([
      {'type': 'response.created'},
      {'type': 'response.output_text.delta', 'delta': 'Hel'},
      {'type': 'response.output_text.delta', 'delta': 'lo'},
      {'type': 'response.completed', 'response': <String, Object?>{}},
    ]);
    expect(await ask(AiProvider.chatGpt), 'Hello');
    final r = ai.requests.single;
    expect('${r.uri}', 'https://api.openai.com/v1/responses');
    expect(r.headers['authorization'], 'Bearer secret');
    expect((r.body! as Map<String, Object?>)['store'], isFalse);
  });

  test('says why there is no answer', () async {
    ai.events([
      {
        'type': 'message_delta',
        'delta': {'stop_reason': 'refusal'},
      },
    ]);
    await expectLater(ask(AiProvider.claude), says('Claude declined'));

    ai.events([
      {
        'promptFeedback': {'blockReason': 'SAFETY'},
      },
    ]);
    await expectLater(ask(AiProvider.gemini), says('Gemini declined'));

    ai.events([
      {
        'type': 'response.failed',
        'response': {
          'error': {'message': 'Broken.'},
        },
      },
    ]);
    await expectLater(ask(AiProvider.chatGpt), says('ChatGPT says: Broken.'));

    ai.events([
      {
        'type': 'error',
        'error': {'type': 'overloaded_error', 'message': 'Overloaded'},
      },
    ]);
    await expectLater(ask(AiProvider.claude), says('Overloaded'));

    ai
      ..status = 401
      ..body = '{}';
    await expectLater(ask(AiProvider.claude), says("didn't accept the key"));
    ai
      ..status = 400
      ..body = jsonEncode({
        'error': {
          'message': 'API key not valid.',
          'details': [
            {'reason': 'API_KEY_INVALID'},
          ],
        },
      });
    await expectLater(ask(AiProvider.gemini), says("didn't accept the key"));
    ai
      ..status = 429
      ..body = '<html>';
    await expectLater(ask(AiProvider.chatGpt), says('no credit left'));

    ai.error = const SocketException('off');
    await expectLater(ask(AiProvider.claude), says('No connection'));
  });

  test('lists only models that answer in text', () {
    expect(
      AiProvider.chatGpt.readModels({
        'data': [
          {'id': 'gpt-6.2-sol'},
          {'id': 'gpt-image-2'},
          {'id': 'whisper-1'},
        ],
      }),
      ['gpt-6.2-sol'],
    );
    expect(
      AiProvider.gemini.readModels({
        'models': [
          {
            'name': 'models/gemini-3-pro',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-embedding-1',
            'supportedGenerationMethods': ['embedContent'],
          },
        ],
      }),
      ['gemini-3-pro'],
    );
    expect(AiProvider.claude.readModels('nonsense'), isEmpty);
  });

  group('account', () {
    late MemorySettingsStore settings;
    late MemoryAiKeyStore keys;
    late AiAccount account;
    setUp(() {
      settings = MemorySettingsStore();
      keys = MemoryAiKeyStore();
      account = AiAccount(settings, keys, client: ai.client);
    });
    tearDown(() => account.dispose());

    void models(List<String> ids) => ai.body = jsonEncode({
      'data': [
        for (final id in ids) {'id': id},
      ],
    });

    test('keeps a key that works, out of the settings', () async {
      models(['claude-opus-5-6', 'claude-haiku-5-5']);
      expect(account.provider, isNull);
      await account.connect(AiProvider.claude, 'secret');
      expect(account.provider, AiProvider.claude);
      expect(keys.keys, {AiProvider.claude: 'secret'});
      expect('${settings.values}', isNot(contains('secret')));

      final later = AiAccount(settings, keys, client: ai.client);
      addTearDown(later.dispose);
      await later.load();
      expect(later.provider, AiProvider.claude);

      await account.disconnect(AiProvider.claude);
      expect(account.provider, isNull);
      expect(keys.keys, isEmpty);
    });

    test('does not keep a key that is refused', () async {
      ai.status = 401;
      await expectLater(
        account.connect(AiProvider.claude, 'wrong'),
        throwsA(isA<AiException>()),
      );
      expect(keys.keys, isEmpty);
      expect(account.provider, isNull);
    });

    test('uses a model the key has', () async {
      models(['claude-next']);
      await account.connect(AiProvider.claude, 'secret');
      expect(account.modelOf(AiProvider.claude), 'claude-next');
      expect(
        account.modelOf(AiProvider.gemini),
        AiProvider.gemini.defaultModel,
      );
    });
  });
}
