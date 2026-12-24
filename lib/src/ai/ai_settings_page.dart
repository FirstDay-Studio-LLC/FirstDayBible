// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ai_account.dart';
import 'ai_provider.dart';

/// Where the reader connects their own AI, or leaves it out.
class AiSettingsPage extends StatelessWidget {
  const AiSettingsPage({super.key, required this.account});

  final AiAccount account;

  static Future<void> open(BuildContext context, AiAccount account) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AiSettingsPage(account: account),
        ),
      );

  @override
  Widget build(BuildContext context) {
    unawaited(account.load());
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) {
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(title: const Text('Your own AI')),
          body: ListView(
            key: const ValueKey('ai-settings'),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  'FirstDay Bible has no AI of its own. If you have a Claude, '
                  'Gemini or ChatGPT account, you can bring it: make a key on '
                  "the company's site and paste it here.\n\n"
                  'The company may charge your account for each question. A '
                  'monthly plan such as Claude Pro or ChatGPT Plus is separate '
                  "and usually doesn't cover it.",
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              for (final p in AiProvider.values)
                _ProviderTile(account: account, provider: p),
              const Divider(height: 32),
              SwitchListTile(
                key: const ValueKey('ai-shown'),
                title: const Text('Show AI in the menus'),
                value: !account.hidden,
                onChanged: (v) => account.hidden = !v,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({required this.account, required this.provider});

  final AiAccount account;
  final AiProvider provider;

  @override
  Widget build(BuildContext context) {
    final p = provider;
    final connected = account.hasKey(p);
    final used = account.provider == p;
    final colors = Theme.of(context).colorScheme;
    void enterKey() => unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => _KeyDialog(account: account, provider: p),
      ),
    );
    return ListTile(
      key: ValueKey('ai-${p.name}'),
      leading: Icon(
        used ? Icons.check_circle : Icons.circle_outlined,
        color: used ? colors.primary : null,
        semanticLabel: used ? 'In use' : null,
      ),
      title: Text(p.label),
      subtitle: Text(
        connected
            ? account.modelOf(p)
            : 'Not connected. Uses your ${p.company} account.',
      ),
      onTap: () => connected ? account.choose(p) : enterKey(),
      trailing: !connected
          ? const Icon(Icons.chevron_right)
          : PopupMenuButton<VoidCallback>(
              key: ValueKey('ai-menu-${p.name}'),
              tooltip: 'Model and key',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => unawaited(
                    showDialog<void>(
                      context: context,
                      builder: (_) =>
                          _ModelDialog(account: account, provider: p),
                    ),
                  ),
                  child: const Text('Choose model'),
                ),
                PopupMenuItem(value: enterKey, child: const Text('New key')),
                PopupMenuItem(
                  key: ValueKey('ai-remove-${p.name}'),
                  value: () => unawaited(account.disconnect(p)),
                  child: const Text('Remove key'),
                ),
              ],
            ),
    );
  }
}

class _ModelDialog extends StatefulWidget {
  const _ModelDialog({required this.account, required this.provider});

  final AiAccount account;
  final AiProvider provider;

  @override
  State<_ModelDialog> createState() => _ModelDialogState();
}

class _ModelDialogState extends State<_ModelDialog> {
  late final Future<List<String>> _models = widget.account.modelsFor(
    widget.provider,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _models,
    builder: (context, snapshot) => SimpleDialog(
      title: Text('${widget.provider.label} model'),
      children: [
        if (snapshot.error case final error?)
          Padding(padding: const EdgeInsets.all(24), child: Text('$error'))
        else if (snapshot.data case final models?)
          for (final model in models)
            SimpleDialogOption(
              onPressed: () {
                widget.account.setModel(widget.provider, model);
                Navigator.of(context).pop();
              },
              child: Row(
                children: [
                  Expanded(child: Text(model)),
                  if (model == widget.account.modelOf(widget.provider))
                    const Icon(Icons.check, semanticLabel: 'In use'),
                ],
              ),
            )
        else
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    ),
  );
}

/// Asks for a key, saying plainly what will be sent and to whom.
class _KeyDialog extends StatefulWidget {
  const _KeyDialog({required this.account, required this.provider});

  final AiAccount account;
  final AiProvider provider;

  @override
  State<_KeyDialog> createState() => _KeyDialogState();
}

class _KeyDialogState extends State<_KeyDialog> {
  final TextEditingController _key = TextEditingController();
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final p = widget.provider;
    final key = _key.text.replaceAll(RegExp(r'\s'), '');
    if (key.isEmpty || !RegExp(r'^[\x21-\x7e]+$').hasMatch(key)) {
      setState(() => _error = "That doesn't look like a key.");
      return;
    }
    if (!key.startsWith(p.keyStart)) {
      setState(() => _error = '${p.label} keys start with ${p.keyStart}');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      await widget.account.connect(p, key);
      if (mounted) Navigator.of(context).pop();
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = e.message;
      });
    }
  }

  Future<void> _openKeyPage() async {
    final page = widget.provider.keyPage;
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(page),
        mode: LaunchMode.externalApplication,
      );
    } on Object {
      // Said below.
    }
    if (!opened && mounted) setState(() => _error = 'Go to $page');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    return AlertDialog(
      scrollable: true,
      title: Text('Bring your ${p.label}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'When you ask ${p.label} something, your question, the verse and '
            'the verses around it go from this device to ${p.company}, under '
            'your account and its terms. Nothing goes to FirstDay Studio. '
            'Your notes, highlights and bookmarks are never sent.\n\n'
            'The key is kept in this device\'s secure storage and is not in '
            'backups.',
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            key: const ValueKey('ai-key-page'),
            onPressed: () => unawaited(_openKeyPage()),
            icon: const Icon(Icons.open_in_new),
            label: Text('Get a key from ${p.company}'),
          ),
          TextField(
            key: const ValueKey('ai-key'),
            controller: _key,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: '${p.label} key',
              errorText: _error,
              errorMaxLines: 4,
            ),
            onSubmitted: (_) => unawaited(_save()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('ai-key-save'),
          onPressed: _checking ? null : () => unawaited(_save()),
          child: Text(_checking ? 'Checking' : 'Agree and connect'),
        ),
      ],
    );
  }
}
