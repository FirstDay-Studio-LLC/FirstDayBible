// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../settings/app_settings.dart';
import '../settings/settings_store.dart';

/// Most workspaces kept; together they stay well inside what a backup holds.
const int maxWorkspaces = 12;

/// Longest workspace name.
const int maxWorkspaceName = 40;

/// What the reader shows: the place, the Bibles and how the text looks.
@immutable
class WorkspaceView {
  const WorkspaceView({
    required this.place,
    required this.bible,
    this.compare,
    this.text = const {},
    this.windows = const [],
  });

  final ChapterPlace place;

  /// The Bible being read, as in `AppSettings.recentBibleKeys`.
  final String bible;

  /// The second Bible in split view, or null.
  final String? compare;

  /// The text settings (`AppSettings.view`).
  final Map<String, Object> text;

  /// The windows (`WindowState.encode`), when there are several.
  final List<String> windows;
}

/// A named [WorkspaceView] that can be come back to.
@immutable
class Workspace {
  const Workspace(this.id, this.name, this.view);

  final int id;
  final String name;
  final WorkspaceView view;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'at': view.place.code,
    'bible': view.bible,
    'compare': ?view.compare,
    'text': view.text,
    if (view.windows.isNotEmpty) 'windows': view.windows,
  };

  /// Reads [toJson]'s form; null when it is damaged.
  static Workspace? fromJson(Object? json) {
    if (json
        case {
          'id': final int id,
          'name': final String name,
          'at': final String at,
          'bible': final String bible,
        }
        when name.trim().isNotEmpty && id > 0) {
      final place = ChapterPlace.parse(at);
      if (place == null) return null;
      final compare = json['compare'];
      final text = json['text'];
      final windows = json['windows'];
      return Workspace(
        id,
        cleanName(name),
        WorkspaceView(
          place: place,
          bible: bible,
          compare: compare is String ? compare : null,
          text: {
            if (text is Map<String, Object?>)
              for (final key in AppSettings.viewKeys)
                if (text[key] case final Object value
                    when value is int || value is String)
                  key: value,
          },
          windows: [
            if (windows is List<Object?>) ...windows.whereType<String>(),
          ],
        ),
      );
    }
    return null;
  }

  static String cleanName(String name) {
    final text = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    return text.length > maxWorkspaceName
        ? text.substring(0, maxWorkspaceName).trim()
        : text;
  }
}

/// The reader's workspaces, saved with the settings. There is none until the
/// first is made; from then on one is always open.
class Workspaces extends ChangeNotifier {
  Workspaces(this._store) {
    _read();
  }

  final SettingsStore _store;
  List<Workspace> _all = [];
  int _openId = 0;

  List<Workspace> get all => List.unmodifiable(_all);

  /// The workspace that is open, or null when there are none.
  Workspace? get open => _all.where((w) => w.id == _openId).firstOrNull;

  bool get isFull => _all.length >= maxWorkspaces;

  void _read() {
    _all = [];
    _openId = 0;
    final saved = _store.values[SettingKeys.workspaces];
    if (saved is! String) return;
    final Object? json;
    try {
      json = jsonDecode(saved);
    } on FormatException {
      return;
    }
    if (json case {'open': final int open, 'list': final List<Object?> list}) {
      final ids = <int>{};
      for (final item in list.take(maxWorkspaces)) {
        final w = Workspace.fromJson(item);
        if (w != null && ids.add(w.id)) _all.add(w);
      }
      _openId = ids.contains(open) ? open : _all.firstOrNull?.id ?? 0;
    }
  }

  /// Reads the saved workspaces again, such as after restoring a backup.
  void reload() {
    _read();
    notifyListeners();
  }

  /// Keeps [now], what the reader shows, in the open workspace.
  void keep(WorkspaceView now) {
    final current = open;
    if (current == null) return;
    _replace(Workspace(current.id, current.name, now));
  }

  /// Makes a workspace that starts from [now] and opens it. The first time,
  /// what was being read becomes a workspace of its own too.
  void add(String name, WorkspaceView now) {
    if (isFull) return;
    if (_all.isEmpty) {
      _all.add(Workspace(1, 'Main', now));
    } else {
      keep(now);
    }
    final id = _all.fold(0, (max, w) => w.id > max ? w.id : max) + 1;
    _all.add(Workspace(id, Workspace.cleanName(name), now));
    _openId = id;
    _changed();
  }

  /// Opens [id], after keeping [now] in the one that was open. Returns what
  /// the reader should show, or null when it is open already.
  WorkspaceView? switchTo(int id, WorkspaceView now) {
    final next = _all.where((w) => w.id == id).firstOrNull;
    if (next == null || id == _openId) return null;
    keep(now);
    _openId = id;
    _changed();
    return next.view;
  }

  void rename(int id, String name) {
    final w = _all.where((w) => w.id == id).firstOrNull;
    final clean = Workspace.cleanName(name);
    if (w == null || clean.isEmpty) return;
    _replace(Workspace(id, clean, w.view));
  }

  /// Deletes a workspace; the open one can't be.
  void remove(int id) {
    if (id == _openId) return;
    _all.removeWhere((w) => w.id == id);
    _changed();
  }

  void _replace(Workspace w) {
    _all = [for (final old in _all) old.id == w.id ? w : old];
    _changed();
  }

  void _changed() {
    notifyListeners();
    unawaited(
      _store.setString(
        SettingKeys.workspaces,
        jsonEncode({
          'open': _openId,
          'list': [for (final w in _all) w.toJson()],
        }),
      ),
    );
  }
}

/// Lists the workspaces, to switch, add, rename and delete them.
class WorkspacesSheet extends StatelessWidget {
  const WorkspacesSheet({
    super.key,
    required this.workspaces,
    required this.now,
    required this.onOpen,
  });

  final Workspaces workspaces;

  /// What the reader shows at the moment.
  final WorkspaceView Function() now;

  /// Shows another workspace in the reader.
  final ValueChanged<WorkspaceView> onOpen;

  static Future<void> show(
    BuildContext context, {
    required Workspaces workspaces,
    required WorkspaceView Function() now,
    required ValueChanged<WorkspaceView> onOpen,
  }) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxWidth: 640,
      maxHeight: MediaQuery.sizeOf(context).height * 0.7,
    ),
    builder: (_) =>
        WorkspacesSheet(workspaces: workspaces, now: now, onOpen: onOpen),
  );

  Future<void> _add(BuildContext context) async {
    final name = await _askName(context, 'New workspace', '');
    if (name == null || !context.mounted) return;
    workspaces.add(name, now());
    Navigator.of(context).pop();
  }

  Future<void> _rename(BuildContext context, Workspace w) async {
    final name = await _askName(context, 'Rename workspace', w.name);
    if (name != null) workspaces.rename(w.id, name);
  }

  Future<void> _delete(BuildContext context, Workspace w) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('Delete ${w.name}?'),
        content: const Text(
          'Only the workspace is deleted. Your notes, highlights and '
          'bookmarks stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('workspace-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure ?? false) workspaces.remove(w.id);
  }

  static Future<String?> _askName(
    BuildContext context,
    String title,
    String initial,
  ) => showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(title: title, initial: initial),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListenableBuilder(
      listenable: workspaces,
      builder: (context, _) {
        final theme = Theme.of(context);
        final open = workspaces.open;
        return ListView(
          key: const ValueKey('workspaces-sheet'),
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text('Workspaces', style: theme.textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Each one keeps its own windows, place, Bibles and text options, such '
                'as one for class and one for your own reading.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final w in workspaces.all)
              ListTile(
                key: ValueKey('workspace-${w.id}'),
                selected: w == open,
                leading: Icon(
                  w == open
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: Text(w.name),
                subtitle: Text(_describe(w == open ? now() : w.view)),
                onTap: () {
                  final view = workspaces.switchTo(w.id, now());
                  Navigator.of(context).pop();
                  if (view != null) onOpen(view);
                },
                trailing: PopupMenuButton<VoidCallback>(
                  key: ValueKey('workspace-menu-${w.id}'),
                  tooltip: 'Rename or delete',
                  onSelected: (action) => action(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: () => unawaited(_rename(context, w)),
                      child: const Text('Rename'),
                    ),
                    if (w != open)
                      PopupMenuItem(
                        value: () => unawaited(_delete(context, w)),
                        child: const Text('Delete'),
                      ),
                  ],
                ),
              ),
            ListTile(
              key: const ValueKey('workspace-new'),
              enabled: !workspaces.isFull,
              leading: const Icon(Icons.add),
              title: const Text('New workspace'),
              subtitle: Text(
                workspaces.isFull
                    ? 'You have $maxWorkspaces, the most there can be'
                    : 'Starts from what you are reading now',
              ),
              onTap: () => unawaited(_add(context)),
            ),
          ],
        );
      },
    ),
  );

  static String _describe(WorkspaceView view) => [
    view.place.toString(),
    [
      view.bible,
      ?view.compare,
    ].map((k) => k.replaceFirst(AppSettings.swordRecentPrefix, '')).join(', '),
  ].join(' · ');
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = Workspace.cleanName(_name.text);
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: TextField(
      key: const ValueKey('workspace-name'),
      controller: _name,
      autofocus: true,
      maxLength: maxWorkspaceName,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        labelText: 'Name',
        hintText: 'Such as Sunday class',
      ),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      ValueListenableBuilder(
        valueListenable: _name,
        builder: (context, value, _) => TextButton(
          key: const ValueKey('workspace-save'),
          onPressed: value.text.trim().isEmpty ? null : _save,
          child: const Text('Save'),
        ),
      ),
    ],
  );
}
