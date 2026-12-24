// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:firstday_bible/src/ai/ai_account.dart';
import 'package:firstday_bible/src/ai/ai_provider.dart';
import 'package:firstday_bible/src/ai/ask_ai_page.dart';
import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/app.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../plans/fake_plans.dart';
import '../reader/fake_bible.dart';
import '../study/fake_interlinear.dart';
import '../study/fake_lexicon.dart';
import 'fake_ai.dart';

void main() {
  late FakeAi ai;
  late MemoryAiKeyStore keys;
  late MemorySettingsStore store;
  late MemoryAnnotationStore notes;
  setUp(() {
    ai = FakeAi();
    keys = MemoryAiKeyStore();
    store = MemorySettingsStore();
    notes = MemoryAnnotationStore();
  });

  Future<void> start(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FirstDayBibleApp(
        key: UniqueKey(),
        store: store,
        annotationStore: notes,
        aiKeys: keys,
        aiClient: ai.client,
        bibleLoader: FakeBibleLoader().call,
        planLoader: fakePlanLoader,
        lexiconLoader: fakeLexiconLoader,
        interlinearLoader: fakeInterlinearLoader,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
    // The end of an answer arrives outside the test's own clock.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> openAi(WidgetTester tester) async {
    await tap(tester, 'reader-more');
    await tap(tester, 'ai-menu');
  }

  void answer(String text) => ai.events([
    {
      'type': 'content_block_delta',
      'delta': {'type': 'text_delta', 'text': text},
    },
  ]);

  testWidgets('without a key it says to bring your own and sends nothing', (
    tester,
  ) async {
    await start(tester);
    await openAi(tester);
    expect(find.text('Bring your own AI'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-share')), findsOneWidget);

    await tap(tester, 'ai-connect');
    expect(find.text('Claude'), findsOneWidget);
    expect(find.text('Gemini'), findsOneWidget);
    expect(find.text('ChatGPT'), findsOneWidget);
    expect(find.textContaining('has no AI of its own'), findsOneWidget);
    expect(ai.requests, isEmpty);
  });

  testWidgets('connects a key and asks about the verse', (tester) async {
    await start(tester);
    await openAi(tester);
    await tap(tester, 'ai-connect');
    await tap(tester, 'ai-claude');
    // Says who gets what before the key is taken.
    expect(find.textContaining('to Anthropic, under your'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('ai-key')), 'sk-other');
    await tap(tester, 'ai-key-save');
    expect(find.text('Claude keys start with sk-ant-'), findsOneWidget);
    expect(ai.requests, isEmpty);

    ai.body = jsonEncode({
      'data': [
        {'id': 'claude-opus-5-6'},
      ],
    });
    await tester.enterText(find.byKey(const ValueKey('ai-key')), ' sk-ant-1\n');
    await tap(tester, 'ai-key-save');
    expect(keys.keys[AiProvider.claude], 'sk-ant-1');
    expect(find.text('claude-opus-5-6'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    answer('## Plain\n**Bold** words');
    await tap(tester, 'ai-question-0');
    expect(find.text('Plain\nBold words'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-report')), findsOneWidget);
    var sent = jsonEncode(ai.requests.last.body);
    expect(sent, contains('The verse is Genesis 1:1 (KJV)'));
    expect(sent, contains('2 Beta two.'));

    answer('More.');
    await tester.enterText(
      find.byKey(const ValueKey('ai-own-question')),
      'And then?',
    );
    await tap(tester, 'ai-send');
    expect(find.text('More.'), findsOneWidget);
    sent = jsonEncode(ai.requests.last.body);
    expect(sent, contains('And then?'));
    expect(sent, contains('Bold words'));
    expect('The verse is'.allMatches(sent), hasLength(1));

    await tester.ensureVisible(find.byKey(const ValueKey('ai-to-note')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-to-note')).last);
    await tester.pumpAndSettle();
    expect(find.text('Added to your note on Genesis 1:1'), findsOneWidget);
    expect('${await notes.read()}', contains('From Claude'));
  });

  testWidgets('shows what went wrong and lets the reader ask again', (
    tester,
  ) async {
    keys.keys[AiProvider.claude] = 'sk-ant-1';
    await start(tester);
    await openAi(tester);
    ai
      ..status = 529
      ..body = '';
    await tap(tester, 'ai-question-0');
    expect(find.textContaining('Claude is busy or down'), findsOneWidget);
    ai.status = 200;
    answer('Now it works.');
    await tap(tester, 'ai-question-0');
    expect(find.byKey(const ValueKey('ai-error')), findsNothing);
    expect(find.text('Now it works.'), findsOneWidget);
    final body = ai.requests.last.body! as Map<String, Object?>;
    expect(body['messages'], hasLength(1));
  });

  testWidgets('AI can be left out of the menus', (tester) async {
    await store.setInt(SettingKeys.aiHidden, 1);
    await start(tester);
    await tap(tester, 'reader-more');
    expect(find.byKey(const ValueKey('ai-menu')), findsNothing);
  });

  test('answers lose their markup', () {
    expect(plainAnswer('# Title\n* **a** `b`\n'), 'Title\n- a b');
  });
}
