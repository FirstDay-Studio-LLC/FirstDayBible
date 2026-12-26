// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:io' show File;
import 'dart:isolate';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../documents/installed_modules_page.dart';
import '../plans/plan_progress.dart' show dateCode;
import '../sword/sword_repository.dart';
import 'andbible_import.dart';
import 'andbible_modules_import.dart';
import 'backup.dart';
import 'backup_files.dart';
import 'backup_service.dart';
import 'import_file_kind.dart';

/// Lets the reader save a backup file, share it, or import one after
/// previewing its contents and choosing to merge or replace.
class BackupPage extends StatefulWidget {
  const BackupPage({
    super.key,
    required this.service,
    this.fileIO = const DeviceBackupFileIO(),
    this.swordStore,
  });

  final BackupService service;
  final BackupFileIO fileIO;
  final SwordModuleStore? swordStore;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

enum _ImportMode { merge, replace }

class _BackupPageState extends State<BackupPage> {
  final GlobalKey _saveButton = GlobalKey();
  final GlobalKey _shareButton = GlobalKey();
  bool _busy = false;

  late final Listenable _dataChanges = Listenable.merge([
    widget.service.annotations,
    widget.service.memory,
    widget.service.plans,
    widget.service.settings,
  ]);

  Rect? _originFor(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

  void _notify(ScaffoldMessengerState messenger, String message) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveBackup() async {
    final messenger = ScaffoldMessenger.of(context);
    final origin = _originFor(_saveButton);
    setState(() => _busy = true);
    try {
      final snapshot = widget.service.exportSnapshot();
      final saved = await widget.fileIO.saveTextFile(
        encodeBackup(snapshot),
        fileName: widget.service.suggestedFileName(snapshot.created),
        origin: origin,
      );
      if (saved) _notify(messenger, 'Backup saved.');
    } on Object {
      _notify(messenger, 'Backup could not be saved.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareBackup() async {
    final messenger = ScaffoldMessenger.of(context);
    final origin = _originFor(_shareButton);
    setState(() => _busy = true);
    try {
      final snapshot = widget.service.exportSnapshot();
      await widget.fileIO.shareTextFile(
        encodeBackup(snapshot),
        fileName: widget.service.suggestedFileName(snapshot.created),
        origin: origin,
      );
    } on Object {
      _notify(messenger, 'Backup could not be shared.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Imports whatever backup the reader picks: a FirstDay Bible backup, a
  /// notes backup archive or a modules backup archive, told apart by the
  /// file's contents rather than its name.
  Future<void> _importBackup() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    PickedFile? picked;
    try {
      picked = await widget.fileIO.openBinaryFileToDisk();
      if (picked == null) return;
      final path = picked.path;
      switch (await detectImportFileKindInFileInBackground(path)) {
        case ImportFileKind.modulesArchive:
          final report = await readAndBibleModulesBackupFileInBackground(path);
          if (mounted) setState(() => _busy = false);
          if (!mounted) return;
          await _installModules(
            report,
            archivePath: path,
            messenger: messenger,
          );
        case ImportFileKind.notesArchive:
          // Check the copy on disk, not the size the picker reported.
          if (await File(path).length() > maxBackupFileLength) {
            throw const FormatException(
              'Backups larger than 48 MB cannot be imported.',
            );
          }
          final report = await _inBackground(path, readAndBibleBackup);
          if (mounted) setState(() => _busy = false);
          if (!mounted) return;
          await _confirmAndApplyBackup(
            report.backup,
            messenger: messenger,
            notices: report.notices,
          );
        case ImportFileKind.firstDayBackup:
          if (await File(path).length() > maxBackupFileLength) {
            throw const FormatException('Backup file is too large');
          }
          final incoming = await _inBackground(path, readBackupBytes);
          if (mounted) setState(() => _busy = false);
          if (!mounted) return;
          await _confirmAndApplyBackup(incoming, messenger: messenger);
      }
    } on FormatException catch (e) {
      _notify(messenger, e.message);
    } on Object {
      _notify(messenger, 'Backup file could not be read.');
    } finally {
      if (mounted) setState(() => _busy = false);
      final path = picked?.path;
      if (path != null) {
        try {
          await File(path).delete();
        } on Object {
          // The cache folder is cleared by the system too.
        }
      }
    }
  }

  Future<void> _installModules(
    AndBibleModulesReport report, {
    required String archivePath,
    required ScaffoldMessengerState messenger,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _ModulesPreviewDialog(report: report),
    );
    if (confirmed != true || !mounted || report.installable.isEmpty) return;

    final store = widget.swordStore;
    if (store == null) {
      _notify(messenger, 'Module storage is not available.');
      return;
    }

    final needed = report.installable.fold<int>(
      0,
      (sum, c) => sum + c.unpackedBytes,
    );
    final free = await widget.fileIO.freeSpaceBytes();
    if (free != null && needed + _freeSpaceMargin > free) {
      final mb = (needed / (1024 * 1024)).ceil();
      _notify(
        messenger,
        'There is not enough free space. These modules need about $mb MB.',
      );
      return;
    }
    if (!mounted) return;

    setState(() => _busy = true);
    var installed = 0;
    final failed = <String>[];
    try {
      // One damaged module must not stop the others.
      for (final candidate in report.installable) {
        try {
          if (candidate.archiveEntries.isNotEmpty) {
            await store.installFromArchive(
              candidate.conf,
              archivePath,
              candidate.archiveEntries,
            );
          } else {
            await store.installFromFiles(candidate.conf, candidate.files);
          }
          installed++;
        } on Object {
          failed.add(candidate.conf.id);
        }
      }
      final done = installed == 1
          ? 'Installed 1 module.'
          : 'Installed $installed modules.';
      _notify(
        messenger,
        failed.isEmpty
            ? done
            : installed == 0
            ? 'The modules could not be installed (${failed.join(', ')}).'
            : '$done These could not be installed: ${failed.join(', ')}.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Space left free after installing modules.
  static const int _freeSpaceMargin = 64 * 1024 * 1024;

  Future<void> _confirmAndApplyBackup(
    Backup incoming, {
    required ScaffoldMessengerState messenger,
    String title = 'Backup preview',
    List<String> notices = const [],
  }) async {
    final mode = await showDialog<_ImportMode>(
      context: context,
      builder: (_) => _BackupPreviewDialog(
        title: title,
        summary: incoming.summary,
        notices: notices,
      ),
    );
    if (mode == null || !mounted) return;

    if (mode == _ImportMode.replace &&
        !widget.service.exportSnapshot().summary.isEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => const _ConfirmReplaceDialog(),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _busy = true);
    try {
      await widget.service.applyBackup(
        incoming,
        replace: mode == _ImportMode.replace,
      );
      _notify(
        messenger,
        mode == _ImportMode.replace ? 'Backup restored.' : 'Backup merged.',
      );
    } on Object {
      _notify(messenger, 'Backup could not be restored.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Backup and restore')),
      body: ListenableBuilder(
        listenable: _dataChanges,
        builder: (context, _) {
          final summary = widget.service.exportSnapshot().summary;
          final hasLoadError = widget.service.annotations.loadError != null;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 72),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasLoadError)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      color: theme.colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: theme.colorScheme.onErrorContainer,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Saved bookmarks and notes could not be read. '
                                'Importing a backup will restore them.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Card(
                  key: const ValueKey('device-backup-summary'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'On this device',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        _SummaryList(summary: summary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Back up',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Save a single backup file of your bookmarks, highlights, '
                  'notes, labels, study pads, memory verses, reading plans and '
                  'settings anywhere your file picker can reach, such as your '
                  "phone's files or a cloud storage app. Backups work between "
                  'Android and iPhone.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: _saveButton,
                      onPressed: _busy ? null : _saveBackup,
                      icon: const Icon(Icons.save_alt),
                      label: const Text('Save backup file'),
                    ),
                    OutlinedButton.icon(
                      key: _shareButton,
                      onPressed: _busy ? null : _shareBackup,
                      icon: const Icon(Icons.share),
                      label: const Text('Share backup'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 16),
                Text(
                  'Restore',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose a backup file to preview what it holds before '
                  'importing. Backups of notes or Bible modules made by other '
                  'Bible apps can be imported here too.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('import-backup-button'),
                      onPressed: _busy ? null : _importBackup,
                      icon: const Icon(Icons.file_open_outlined),
                      label: const Text('Import backup or modules'),
                    ),
                    if (widget.swordStore case final store?)
                      OutlinedButton.icon(
                        key: const ValueKey('installed-modules-button'),
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      InstalledModulesPage(swordStore: store),
                                ),
                              ),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Uninstall modules'),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BackupPreviewDialog extends StatelessWidget {
  const _BackupPreviewDialog({
    required this.title,
    required this.summary,
    this.notices = const [],
  });

  final String title;
  final BackupSummary summary;
  final List<String> notices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final savedOn = dateCode(summary.created.toLocal());
    return AlertDialog(
      key: const ValueKey('backup-preview-dialog'),
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Saved on $savedOn', style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            _SummaryList(summary: summary),
            if (notices.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Not imported',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 4),
              Column(
                key: const ValueKey('backup-import-notices'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final notice in notices)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• $notice',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Merge keeps your current data and adds or updates items from '
              'the backup. Replace overwrites everything on this device.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('backup-cancel-button'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('backup-replace-button'),
          onPressed: () => Navigator.of(context).pop(_ImportMode.replace),
          child: const Text('Replace all'),
        ),
        FilledButton(
          key: const ValueKey('backup-merge-button'),
          onPressed: () => Navigator.of(context).pop(_ImportMode.merge),
          child: const Text('Merge'),
        ),
      ],
    );
  }
}

class _ConfirmReplaceDialog extends StatelessWidget {
  const _ConfirmReplaceDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      key: const ValueKey('backup-replace-confirm-dialog'),
      title: const Text('Replace all current data?'),
      content: const Text(
        'This will replace your current bookmarks, highlights, notes, '
        'labels, study pads, memory verses, reading plans and settings '
        'with the chosen backup.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('backup-confirm-replace-button'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Replace'),
        ),
      ],
    );
  }
}

class _SummaryList extends StatelessWidget {
  const _SummaryList({required this.summary});

  final BackupSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = [
      ('Bookmarks', summary.bookmarks),
      ('Highlights', summary.highlights),
      ('Notes', summary.notes),
      ('Labels', summary.labels),
      ('Study pads', summary.studyPads),
      ('Memory verses', summary.memoryVerses),
      ('Reading plans', summary.readingPlans),
      ('Settings', summary.settings),
    ];
    final nonZero = rows.where((r) => r.$2 > 0).toList();
    if (nonZero.isEmpty) {
      return Text(
        'No bookmarks, notes, plans or settings saved yet.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (label, count) in nonZero)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(child: Text(label)),
                Text(
                  '$count',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ModulesPreviewDialog extends StatelessWidget {
  const _ModulesPreviewDialog({required this.report});

  final AndBibleModulesReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const ValueKey('abmd-preview-dialog'),
      title: const Text('Modules in this backup'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (report.installable.isEmpty)
              const Text(
                'No modules FirstDay Bible can read were found in this backup.',
              )
            else ...[
              Text(
                'Ready to install (${report.installable.length}):',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              for (final item in report.installable)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    item.conf.title == item.conf.id
                        ? '• ${item.conf.id}'
                        : '• ${item.conf.title} (${item.conf.id})',
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'These come from your own backup and are installed for your '
                'use on this device only.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (report.skipped.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Skipped (${report.skipped.length}):',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              for (final skip in report.skipped)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '• ${skip.moduleId}: ${skip.reason}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        if (report.installable.isNotEmpty)
          FilledButton(
            key: const ValueKey('abmd-install-button'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Install'),
          ),
      ],
    );
  }
}

/// Reads the file at [path] with [read] away from the screen, which a big
/// backup would freeze.
Future<T> _inBackground<T>(String path, T Function(Uint8List bytes) read) =>
    Isolate.run(() => read(File(path).readAsBytesSync()));
