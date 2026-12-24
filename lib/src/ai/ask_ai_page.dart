// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../annotations/annotations.dart';
import '../bible/bible_text.dart';
import '../bible/reference.dart';
import '../layout.dart';
import '../search/search_page.dart' show verseTextAt;
import 'ai_account.dart';
import 'ai_provider.dart';
import 'ai_settings_page.dart';

/// What the AI is told before the reader's question.
const String aiInstructions = '''
You help someone study the Bible inside a Bible reading app. They send you a verse with the verses around it.

Answer from the text of Scripture first, and give book, chapter and verse for other passages you lean on. Keep what the text says apart from what people conclude from it. Where faithful readers understand a passage differently, say so briefly and fairly instead of choosing for them. If you are not sure of a quotation, a Greek or Hebrew word or a historical detail, say so; never make one up.

Write in plain words for a general reader, in about 200 words unless they ask for more. Use short paragraphs or simple lists that begin with "- ", with no headings, tables, bold or other markup.''';

/// Questions offered for a verse.
const List<(String, String)> aiQuestions = [
  ('Explain this verse', 'Explain what this verse means.'),
  (
    'Context',
    'What is the context of this verse: who is speaking or writing, to whom, '
        'and how does it fit with what comes before and after?',
  ),
  (
    'Key words',
    'Which words in this verse matter most, and what do they mean in the '
        'original Greek or Hebrew?',
  ),
  (
    'Related passages',
    'Which other passages help to understand this verse, and how?',
  ),
  (
    'Class questions',
    'Write five questions about this verse for a Bible class to talk about.',
  ),
];

/// The verse and those around it, for the AI to read.
String aiVerseText(BibleText bible, VerseRef ref) {
  const around = 3;
  final lines = <String>[];
  for (var v = ref.verse - around; v <= ref.verse + around; v++) {
    if (v < 1) continue;
    final text = verseTextAt(bible, ref.book, ref.chapter, v);
    if (text.isNotEmpty) lines.add('$v $text');
  }
  return 'The verse is ${ref.label} (${bible.abbreviation}). '
      'The verses around it:\n${lines.join('\n')}';
}

/// [text] without the markup some models write anyway.
String plainAnswer(String text) => text
    .replaceAll(RegExp(r'\*\*|__|`'), '')
    .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
    .replaceAll(RegExp(r'^\s*[*•]\s+', multiLine: true), '- ')
    .trim();

/// Asks the reader's own AI about a verse.
class AskAiPage extends StatefulWidget {
  const AskAiPage({
    super.key,
    required this.account,
    required this.verse,
    required this.bible,
    required this.annotations,
  });

  final AiAccount account;
  final VerseRef verse;
  final BibleText bible;
  final Annotations annotations;

  @override
  State<AskAiPage> createState() => _AskAiPageState();
}

class _AskAiPageState extends State<AskAiPage> {
  final TextEditingController _question = TextEditingController();

  /// What was asked and answered so far, as shown.
  final List<AiMessage> _messages = [];
  StreamSubscription<String>? _answering;
  final StringBuffer _answer = StringBuffer();
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(widget.account.load());
  }

  @override
  void dispose() {
    unawaited(_answering?.cancel());
    _question.dispose();
    super.dispose();
  }

  String get _context => aiVerseText(widget.bible, widget.verse);

  void _ask(String question) {
    final text = question.trim();
    if (text.isEmpty || _answering != null) return;
    _question.clear();
    setState(() {
      _error = null;
      // A question that got no answer is asked again, not twice.
      if (_messages.lastOrNull?.fromReader ?? false) _messages.removeLast();
      _messages.add((fromReader: true, text: text));
      _answer.clear();
    });
    final conversation = [
      for (final (i, m) in _messages.indexed)
        i == 0 ? (fromReader: true, text: '$_context\n\n${m.text}') : m,
    ];
    _answering = widget.account
        .ask(instructions: aiInstructions, conversation: conversation)
        .listen(
          (piece) => setState(() => _answer.write(piece)),
          onError: (Object e) => _finish(
            e is AiException ? e.message : 'Something went wrong. Try again.',
          ),
          onDone: () => _finish(null),
          cancelOnError: true,
        );
  }

  void _finish(String? error) {
    if (!mounted) return;
    unawaited(_answering?.cancel());
    setState(() {
      _answering = null;
      final text = plainAnswer(_answer.toString());
      _answer.clear();
      if (text.isNotEmpty) _messages.add((fromReader: false, text: text));
      _error =
          error ??
          (text.isEmpty ? 'There was no answer. Try asking again.' : null);
    });
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  void _copy(String text) {
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    _say('Copied');
  }

  void _addToNote(String text) {
    final ref = widget.verse;
    final from = widget.account.provider?.label ?? 'AI';
    final old = widget.annotations[ref]?.note ?? '';
    widget.annotations.setNote(
      ref,
      [if (old.isNotEmpty) old, 'From $from:\n$text'].join('\n\n'),
    );
    _say('Added to your note on ${ref.label}');
  }

  Future<void> _report(String answer) async {
    final p = widget.account.provider;
    final mail = Uri(
      scheme: 'mailto',
      path: 'hello@firstdaystudio.app',
      query:
          'subject=${Uri.encodeComponent('FirstDay Bible: AI answer')}'
          '&body=${Uri.encodeComponent('What is wrong with it?\n\n\n'
          '${p?.label ?? 'AI'} on ${widget.verse.label}:\n$answer')}',
    );
    var opened = false;
    try {
      opened = await launchUrl(mail);
    } on Object {
      // Said below.
    }
    if (!opened && mounted) _say('Write to hello@firstdaystudio.app');
  }

  /// For readers with an AI app but no key: hands the question to that app.
  Future<void> _share(BuildContext button) async {
    // iPads show the share sheet from the button.
    final box = button.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: '$aiInstructions\n\n$_context\n\n${aiQuestions.first.$2}',
          sharePositionOrigin: origin,
        ),
      );
    } on Object {
      if (mounted) _say("Couldn't open the share sheet.");
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.account,
    builder: (context, _) {
      final provider = widget.account.provider;
      return Scaffold(
        appBar: AppBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${provider?.label ?? 'AI'}: ${widget.verse.label}'),
          ),
          actions: [
            IconButton(
              key: const ValueKey('ai-settings-button'),
              tooltip: 'Your own AI',
              icon: const Icon(Icons.tune),
              onPressed: () =>
                  unawaited(AiSettingsPage.open(context, widget.account)),
            ),
          ],
        ),
        body: SafeArea(
          child: provider == null ? _bringYourOwn(context) : _talk(context),
        ),
      );
    },
  );

  Widget _bringYourOwn(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      key: const ValueKey('ai-bring'),
      padding: const EdgeInsets.all(24),
      children: [
        Icon(Icons.auto_awesome, size: 48, color: theme.colorScheme.primary),
        const SizedBox(height: 16),
        Text(
          'Bring your own AI',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Text(
          'FirstDay Bible is free and has no AI of its own. Connect your '
          'Claude, Gemini or ChatGPT account to ask about a verse here.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        FilledButton(
          key: const ValueKey('ai-connect'),
          onPressed: () =>
              unawaited(AiSettingsPage.open(context, widget.account)),
          child: const Text('Connect Claude, Gemini or ChatGPT'),
        ),
        const SizedBox(height: 24),
        Text(
          'Have the Claude, Gemini or ChatGPT app but no key? Send the verse '
          'and a question to it instead.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        Builder(
          builder: (button) => OutlinedButton.icon(
            key: const ValueKey('ai-share'),
            onPressed: () => unawaited(_share(button)),
            icon: const Icon(Icons.ios_share),
            label: const Text('Send to my AI app'),
          ),
        ),
      ],
    );
  }

  Widget _talk(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _answering != null;
    final writing = plainAnswer(_answer.toString());
    return Column(
      children: [
        Expanded(
          child: ListView(
            key: const ValueKey('ai-talk'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              MaxWidth(
                maxWidth: readingWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      verseTextAt(
                        widget.bible,
                        widget.verse.book,
                        widget.verse.chapter,
                        widget.verse.verse,
                      ),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final m in _messages)
                      if (m.fromReader)
                        _asked(theme, m.text)
                      else
                        _answered(theme, m.text),
                    if (busy)
                      writing.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: LinearProgressIndicator(
                                semanticsLabel: 'Waiting for the answer',
                              ),
                            )
                          : Text(writing, style: theme.textTheme.bodyLarge),
                    if (_error case final error?)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          error,
                          key: const ValueKey('ai-error'),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colors.error,
                          ),
                        ),
                      ),
                    if (!busy) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final (i, (label, question))
                              in aiQuestions.indexed)
                            ActionChip(
                              key: ValueKey('ai-question-$i'),
                              label: Text(label),
                              onPressed: () => _ask(question),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text(
            'AI can be wrong. Check it against the Scriptures.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('ai-own-question'),
                  controller: _question,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Ask your own question',
                  ),
                  textInputAction: TextInputAction.send,
                  onSubmitted: _ask,
                ),
              ),
              IconButton(
                key: const ValueKey('ai-send'),
                tooltip: busy ? 'Stop' : 'Ask',
                icon: Icon(busy ? Icons.stop : Icons.send),
                onPressed: () =>
                    busy ? _finish('Stopped.') : _ask(_question.text),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _asked(ThemeData theme, String text) => Align(
    alignment: AlignmentDirectional.centerEnd,
    child: Container(
      margin: const EdgeInsets.only(left: 40, top: 8, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
    ),
  );

  Widget _answered(ThemeData theme, String text) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SelectableText(text, style: theme.textTheme.bodyLarge),
      Wrap(
        children: [
          TextButton(onPressed: () => _copy(text), child: const Text('Copy')),
          TextButton(
            key: const ValueKey('ai-to-note'),
            onPressed: () => _addToNote(text),
            child: const Text('Add to my note'),
          ),
          TextButton(
            key: const ValueKey('ai-report'),
            onPressed: () => unawaited(_report(text)),
            child: const Text('Report'),
          ),
        ],
      ),
    ],
  );
}
