// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/reference.dart';
import 'church_client.dart';
import 'church_connection.dart';
import 'sermon_notes.dart';

/// Connects FirstDay Bible to a congregation's FirstDay Sites server for
/// church reading plans and sermons with personal offline sermon notes.
class ChurchPage extends StatefulWidget {
  const ChurchPage({
    super.key,
    required this.churchStore,
    required this.sermonNotes,
    this.client,
    this.onOpenPassage,
    this.initialInput,
  });

  final ChurchStore churchStore;
  final SermonNotesStore sermonNotes;
  final ChurchClient? client;
  final ValueChanged<Passage>? onOpenPassage;
  final String? initialInput;

  @override
  State<ChurchPage> createState() => _ChurchPageState();
}

class _ChurchPageState extends State<ChurchPage> {
  late final TextEditingController _input = TextEditingController(
    text: widget.initialInput ?? widget.churchStore.connection?.input ?? '',
  );
  final TextEditingController _search = TextEditingController();
  late final ChurchClient _client = widget.client ?? ChurchClient();

  /// Whether the page was opened from a link to a church other than the one
  /// connected now, which is then offered beside it.
  late bool _offersOther = switch ((
    widget.initialInput,
    widget.churchStore.connection,
  )) {
    (final input?, final conn?) =>
      normalizeChurchBaseUrl(input) != conn.baseUrl,
    _ => false,
  };

  bool _busy = false;
  String? _error;
  List<ChurchSermon>? _filteredSermons;

  @override
  void dispose() {
    _input.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _connect([String? input]) async {
    final raw = input ?? _input.text;
    final baseUrl = normalizeChurchBaseUrl(raw);
    if (baseUrl == null) {
      setState(
        () => _error = 'Enter a church slug (for example "grace") or website.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _filteredSermons = null;
    });
    try {
      final home = await _client.fetchHome(baseUrl);
      final existing = widget.churchStore.connection;
      await widget.churchStore.saveConnection(
        ChurchConnection(
          input: raw.trim(),
          baseUrl: baseUrl,
          name: home.name,
          themeColorHex: home.themeColorHex,
          membersOnly: home.membersOnly,
          sermonsEnabled: home.sermonsEnabled,
          readingPlanUrl: existing?.baseUrl == baseUrl
              ? existing!.readingPlanUrl
              : '',
          sermons: home.sermons,
          lastSyncedUtc: DateTime.now().toUtc(),
        ),
      );
      if (mounted && input == null) setState(() => _offersOther = false);
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Could not reach that FirstDay Sites church.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _searchSermons(ChurchConnection conn) async {
    final query = _search.text.trim();
    if (query.isEmpty) {
      setState(() => _filteredSermons = null);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = await _client.fetchSermons(conn.baseUrl, query: query);
      if (mounted) setState(() => _filteredSermons = page.sermons);
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Could not search church sermons.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importPlanDialog(ChurchConnection? conn) async {
    final messenger = ScaffoldMessenger.of(context);
    final initial = conn?.readingPlanUrl ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _ChurchPlanDialog(initialUrl: initial),
    );
    if (result == null || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (result.startsWith('URL:')) {
        final rawUrl = result.substring(4).trim();
        final uri = Uri.tryParse(rawUrl);
        if (uri == null) throw const FormatException('Invalid plan URL');
        final source = await _client.fetchReadingPlanSource(uri);
        final saved = await widget.churchStore.saveReadingPlan(source);
        if (conn != null) {
          await widget.churchStore.saveConnection(
            ChurchConnection(
              input: conn.input,
              baseUrl: conn.baseUrl,
              name: conn.name,
              themeColorHex: conn.themeColorHex,
              membersOnly: conn.membersOnly,
              sermonsEnabled: conn.sermonsEnabled,
              readingPlanUrl: rawUrl,
              sermons: conn.sermons,
              lastSyncedUtc: conn.lastSyncedUtc,
            ),
          );
        }
        messenger.showSnackBar(
          SnackBar(content: Text('Added "${saved?.name ?? 'plan'}" to Today.')),
        );
      } else {
        final rawText = result.substring(4);
        final saved = await widget.churchStore.saveReadingPlan(rawText);
        messenger.showSnackBar(
          SnackBar(content: Text('Added "${saved?.name ?? 'plan'}" to Today.')),
        );
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) setState(() => _error = 'Could not load reading plan.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('My Church')),
      body: ListenableBuilder(
        listenable: Listenable.merge([widget.churchStore, widget.sermonNotes]),
        builder: (context, _) {
          final conn = widget.churchStore.connection;
          final plan = widget.churchStore.readingPlan;
          final notes = widget.sermonNotes.allNotes;
          final sermons = _filteredSermons ?? conn?.sermons ?? const [];

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (conn == null || _offersOther) ...[
                Card.outlined(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Connect to a FirstDay Sites church',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Follow your church’s reading plan in Today, browse '
                          'sermons with tappable passages, and keep personal '
                          'sermon notes offline on this device.',
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const ValueKey('church-input'),
                          controller: _input,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: 'Church slug or website',
                            hintText: 'grace or gracechurch.org',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => unawaited(_connect()),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          key: const ValueKey('church-connect-button'),
                          onPressed: _busy ? null : _connect,
                          icon: const Icon(Icons.church_outlined),
                          label: Text(_busy ? 'Connecting...' : 'Connect'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (conn != null) ...[
                if (_offersOther) const SizedBox(height: 16),
                Card.outlined(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                conn.name,
                                key: const ValueKey('church-name'),
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            IconButton(
                              key: const ValueKey('church-refresh-button'),
                              tooltip: 'Refresh',
                              icon: const Icon(Icons.refresh),
                              onPressed: _busy
                                  ? null
                                  : () => _connect(conn.input),
                            ),
                          ],
                        ),
                        Text(
                          conn.baseUrl,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(
                            key: const ValueKey('church-disconnect-button'),
                            onPressed: _busy
                                ? null
                                : () {
                                    unawaited(widget.churchStore.disconnect());
                                  },
                            child: const Text('Disconnect'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Card.outlined(
                key: const ValueKey('church-plan-card'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Church reading plan',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (plan == null)
                        const Text(
                          'No church reading plan loaded. Load one from your '
                          'church website to follow it under Daily Reading.',
                        )
                      else ...[
                        Text(plan.name, style: theme.textTheme.titleSmall),
                        if (plan.description.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(plan.description),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          '${plan.length} days · ${plan.chapterCount} chapters',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('church-add-plan-button'),
                            onPressed: _busy
                                ? null
                                : () => unawaited(_importPlanDialog(conn)),
                            icon: const Icon(Icons.playlist_add),
                            label: Text(
                              plan == null ? 'Load reading plan' : 'Replace',
                            ),
                          ),
                          if (plan != null)
                            TextButton(
                              key: const ValueKey('church-remove-plan-button'),
                              onPressed: () => unawaited(
                                widget.churchStore.saveReadingPlan(null),
                              ),
                              child: const Text('Remove'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (conn != null && conn.sermonsEnabled) ...[
                const SizedBox(height: 20),
                Text('Sermons', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('church-sermons-search'),
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: 'Search sermons',
                    hintText: 'Title, speaker or passage',
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _search.clear();
                              setState(() => _filteredSermons = null);
                            },
                          ),
                  ),
                  onSubmitted: (_) => unawaited(_searchSermons(conn)),
                ),
                const SizedBox(height: 8),
                if (sermons.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: Text('No sermons found.')),
                  )
                else
                  for (final s in sermons)
                    ListTile(
                      key: ValueKey('sermon-${s.id}'),
                      leading: const Icon(Icons.mic_none),
                      title: Text(s.title),
                      subtitle: Text(
                        [
                          if (s.dateLabel.isNotEmpty) s.dateLabel,
                          if (s.speaker.isNotEmpty) s.speaker,
                          if (s.scripture.isNotEmpty) s.scripture,
                        ].join(' · '),
                      ),
                      trailing:
                          widget.sermonNotes.noteFor(conn.baseUrl, s.id) != null
                          ? const Icon(Icons.sticky_note_2)
                          : const Icon(Icons.chevron_right),
                      onTap: () => unawaited(
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SermonDetailPage(
                              churchUrl: conn.baseUrl,
                              sermon: s,
                              sermonNotes: widget.sermonNotes,
                              onOpenPassage: widget.onOpenPassage,
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'Saved sermon notes',
                  key: const ValueKey('saved-sermon-notes'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final n in notes)
                  ListTile(
                    key: ValueKey('saved-note-${n.id}'),
                    leading: const Icon(Icons.sticky_note_2_outlined),
                    title: Text(n.sermonTitle),
                    subtitle: Text(
                      n.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Delete note',
                      onPressed: () =>
                          unawaited(widget.sermonNotes.deleteNote(n.id)),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Shows one sermon's details, a tappable passage link into the Bible reader,
/// and an offline personal note editor.
class SermonDetailPage extends StatefulWidget {
  const SermonDetailPage({
    super.key,
    required this.churchUrl,
    required this.sermon,
    required this.sermonNotes,
    this.onOpenPassage,
  });

  final String churchUrl;
  final ChurchSermon sermon;
  final SermonNotesStore sermonNotes;
  final ValueChanged<Passage>? onOpenPassage;

  @override
  State<SermonDetailPage> createState() => _SermonDetailPageState();
}

class _SermonDetailPageState extends State<SermonDetailPage> {
  late final TextEditingController _note = TextEditingController(
    text: _initialNoteBody(),
  );

  String _initialNoteBody() =>
      widget.sermonNotes.noteFor(widget.churchUrl, widget.sermon.id)?.body ??
      '';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    await widget.sermonNotes.saveNote(
      churchUrl: widget.churchUrl,
      sermonId: widget.sermon.id,
      sermonTitle: widget.sermon.title,
      speaker: widget.sermon.speaker,
      date: widget.sermon.date,
      scripture: widget.sermon.scripture,
      body: _note.text,
    );
    if (!mounted) return;
    messenger.showSnackBar(const SnackBar(content: Text('Sermon note saved.')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.sermon;
    final passage = parseChurchScripture(s.scripture);
    return Scaffold(
      appBar: AppBar(title: Text(s.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (s.dateLabel.isNotEmpty || s.speaker.isNotEmpty)
            Text(
              [
                if (s.dateLabel.isNotEmpty) s.dateLabel,
                if (s.speaker.isNotEmpty) s.speaker,
              ].join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (s.scripture.isNotEmpty) ...[
            const SizedBox(height: 12),
            if (passage != null && widget.onOpenPassage != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ActionChip(
                  key: const ValueKey('sermon-open-scripture'),
                  avatar: const Icon(Icons.menu_book_outlined, size: 18),
                  label: Text('Read ${s.scripture}'),
                  onPressed: () {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    widget.onOpenPassage!(passage);
                  },
                ),
              )
            else
              Text(s.scripture, style: theme.textTheme.titleSmall),
          ],
          if (s.description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(s.description, style: theme.textTheme.bodyLarge),
          ],
          const Divider(height: 32),
          Text(
            'Your sermon notes (saved offline)',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('sermon-note-field'),
            controller: _note,
            minLines: 4,
            maxLines: 12,
            decoration: const InputDecoration(
              hintText: 'Write personal notes for this sermon...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.icon(
              key: const ValueKey('sermon-note-save'),
              onPressed: () => unawaited(_save()),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save note'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChurchPlanDialog extends StatefulWidget {
  const _ChurchPlanDialog({required this.initialUrl});

  final String initialUrl;

  @override
  State<_ChurchPlanDialog> createState() => _ChurchPlanDialogState();
}

class _ChurchPlanDialogState extends State<_ChurchPlanDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialUrl,
  );
  bool _urlMode = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add church reading plan'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Link')),
                  ButtonSegment(value: false, label: Text('Paste text')),
                ],
                selected: {_urlMode},
                onSelectionChanged: (sel) {
                  setState(() => _urlMode = sel.first);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('church-plan-input'),
                controller: _controller,
                maxLines: _urlMode ? 1 : 6,
                decoration: InputDecoration(
                  labelText: _urlMode
                      ? 'HTTPS reading plan URL'
                      : 'FirstDay reading plan (#FDPLAN1)',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('church-plan-save'),
          onPressed: () {
            final prefix = _urlMode ? 'URL:' : 'RAW:';
            Navigator.of(context).pop('$prefix${_controller.text}');
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
