// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/rendering.dart' show RenderFlex;
import 'package:material_ui/material_ui.dart';

import '../sword/sword_conf.dart';
import '../sword/sword_repository.dart';
import 'commentary_view.dart';
import 'reader_windows.dart';

/// The reader's windows, below each other on a tall screen and side by side
/// on a wide one.
class WindowsArea extends StatelessWidget {
  const WindowsArea({
    super.key,
    required this.windows,
    required this.buildText,
    required this.store,
    required this.textSize,
    this.showBars = true,
  });

  final ReaderWindows windows;

  /// Builds a window's Bible text.
  final Widget Function(ReaderWindow window) buildText;

  final SwordModuleStore? store;

  /// Size of a commentary's text.
  final double textSize;

  /// Whether each window has its title bar; full screen hides them.
  final bool showBars;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: windows,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final axis = box.maxWidth > box.maxHeight
            ? Axis.horizontal
            : Axis.vertical;
        final visible = windows.visible;
        final several = windows.all.length > 1;
        return Column(
          children: [
            Expanded(
              child: Flex(
                direction: axis,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, w) in visible.indexed) ...[
                    if (i > 0)
                      _Divider(
                        key: ValueKey('window-divider-${w.id}'),
                        axis: axis,
                        windows: windows,
                        before: visible[i - 1],
                        after: w,
                      ),
                    Expanded(
                      key: ValueKey('window-${w.id}'),
                      flex: (w.size * 1000).round(),
                      child: _window(w, several: several, axis: axis),
                    ),
                  ],
                ],
              ),
            ),
            if (showBars && windows.hidden.isNotEmpty) _HiddenBar(windows),
          ],
        );
      },
    ),
  );

  Widget _window(ReaderWindow w, {required bool several, required Axis axis}) =>
      Listener(
        onPointerDown: (_) => windows.activate(w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (several && showBars)
              _WindowBar(windows: windows, window: w, store: store, axis: axis),
            Expanded(
              key: const ValueKey('window-text'),
              child: ClipRect(
                child: NotificationListener<ScrollEndNotification>(
                  onNotification: (n) {
                    if (n.metrics.axis == Axis.vertical &&
                        w == windows.active &&
                        w.commentary == null) {
                      windows.align();
                    }
                    return false;
                  },
                  child: switch (w.commentary) {
                    final id? when store != null => CommentaryView(
                      key: ValueKey('commentary-window-$id'),
                      controller: w.controller,
                      store: store!,
                      id: id,
                      textSize: textSize,
                    ),
                    _ => buildText(w),
                  },
                ),
              ),
            ),
          ],
        ),
      );
}

/// What a window shows, such as `KJV · John 3`.
String windowLabel(ReaderWindow w) {
  final c = w.controller;
  final what = w.commentary ?? [c.translationId, ?c.compareWithId].join(' + ');
  return '$what · ${c.book.name} ${c.chapter}';
}

class _WindowBar extends StatelessWidget {
  const _WindowBar({
    required this.windows,
    required this.window,
    required this.store,
    required this.axis,
  });

  final ReaderWindows windows;
  final ReaderWindow window;
  final SwordModuleStore? store;

  /// Which way the windows are lined up.
  final Axis axis;

  Future<void> _chooseCommentary(BuildContext context) async {
    final all = store?.installedCommentaries ?? const <SwordConf>[];
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Show in this window'),
        children: [
          SimpleDialogOption(
            key: const ValueKey('window-show-bible'),
            onPressed: () => Navigator.of(context).pop(''),
            child: Text('Bible (${window.controller.translationId})'),
          ),
          for (final conf in all)
            SimpleDialogOption(
              key: ValueKey('window-show-${conf.id}'),
              onPressed: () => Navigator.of(context).pop(conf.id),
              child: Text('${conf.id}: ${conf.title}'),
            ),
          if (all.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Text(
                'Commentaries you add in Manage Modules can be shown here '
                'too.',
              ),
            ),
        ],
      ),
    );
    if (id != null) windows.setCommentary(window, id.isEmpty ? null : id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: window.controller,
    builder: (context, _) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final active = window == windows.active;
      final w = window;
      final seen = windows.visible;
      final at = seen.indexOf(w);
      final alone = windows.alone == w;
      final down = axis == Axis.vertical;
      return Material(
        color: active ? colors.secondaryContainer : colors.surfaceContainer,
        child: SizedBox(
          height: 40,
          child: Row(
            children: [
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  selected: active,
                  child: Text(
                    windowLabel(w),
                    key: ValueKey('window-title-${w.id}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: active
                          ? colors.onSecondaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('window-pin-${w.id}'),
                iconSize: 18,
                tooltip: w.pinned ? 'Unpin window' : 'Keep on screen',
                icon: Icon(w.pinned ? Icons.push_pin : Icons.push_pin_outlined),
                onPressed: () => windows.setPinned(w, pinned: !w.pinned),
              ),
              PopupMenuButton<VoidCallback>(
                key: ValueKey('window-menu-${w.id}'),
                iconSize: 18,
                tooltip: 'Window options',
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  CheckedPopupMenuItem(
                    key: const ValueKey('window-pinned'),
                    checked: w.pinned,
                    value: () => windows.setPinned(w, pinned: !w.pinned),
                    child: const Text('Keep on screen (pinned)'),
                  ),
                  CheckedPopupMenuItem(
                    key: const ValueKey('window-together'),
                    checked: w.together,
                    value: () => windows.setTogether(w, together: !w.together),
                    child: const Text('Follow the other windows'),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    key: const ValueKey('window-content'),
                    value: () => _chooseCommentary(context),
                    child: const Text('Show a commentary or Bible'),
                  ),
                  PopupMenuItem(
                    key: const ValueKey('window-fill'),
                    value: () => windows.fill(alone ? null : w),
                    child: Text(
                      alone ? 'Show all windows' : 'Show only this one',
                    ),
                  ),
                  if (at > 0)
                    PopupMenuItem(
                      key: const ValueKey('window-move-back'),
                      value: () => windows.move(w, -1),
                      child: Text(down ? 'Move up' : 'Move left'),
                    ),
                  if (at < seen.length - 1)
                    PopupMenuItem(
                      key: const ValueKey('window-move-on'),
                      value: () => windows.move(w, 1),
                      child: Text(down ? 'Move down' : 'Move right'),
                    ),
                  if (seen.length > 1)
                    PopupMenuItem(
                      key: const ValueKey('window-hide'),
                      value: () => windows.hide(w),
                      child: const Text('Hide for now'),
                    ),
                  PopupMenuItem(
                    key: const ValueKey('window-close'),
                    value: () => windows.close(w),
                    child: const Text('Close window'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Buttons for the windows that are put away.
class _HiddenBar extends StatelessWidget {
  const _HiddenBar(this.windows);

  final ReaderWindows windows;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: SizedBox(
      height: 48,
      child: ListView(
        key: const ValueKey('hidden-windows'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          for (final w in windows.hidden)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Center(
                child: ActionChip(
                  key: ValueKey('window-show-${w.id}'),
                  avatar: Icon(
                    w.pinned ? Icons.push_pin : Icons.web_asset,
                    size: 16,
                  ),
                  label: Text(windowLabel(w)),
                  tooltip: 'Show this window',
                  onPressed: () => windows.show(w),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Dragged to give one window more room and the next one less.
class _Divider extends StatelessWidget {
  const _Divider({
    super.key,
    required this.axis,
    required this.windows,
    required this.before,
    required this.after,
  });

  final Axis axis;
  final ReaderWindows windows;
  final ReaderWindow before;
  final ReaderWindow after;

  void _drag(BuildContext context, double by) {
    final row = context.findAncestorRenderObjectOfType<RenderFlex>();
    if (row == null) return;
    final room = axis == Axis.vertical ? row.size.height : row.size.width;
    final total = windows.visible.fold(0.0, (sum, w) => sum + w.size);
    final both = before.size + after.size;
    if (room <= 0 || both <= 0) return;
    windows.resize(before, after, (before.size + by * total / room) / both);
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outlineVariant;
    final vertical = axis == Axis.vertical;
    return MouseRegion(
      cursor: vertical
          ? SystemMouseCursors.resizeRow
          : SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: vertical
            ? (d) => _drag(context, d.delta.dy)
            : null,
        onHorizontalDragUpdate: vertical
            ? null
            : (d) => _drag(context, d.delta.dx),
        child: SizedBox(
          width: vertical ? null : 14,
          height: vertical ? 14 : null,
          child: Center(
            child: Container(
              width: vertical ? 40 : 4,
              height: vertical ? 4 : 40,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
