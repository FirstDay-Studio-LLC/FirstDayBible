// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../sword/sword_conf.dart';
import '../sword/sword_repository.dart';

/// Lists every installed SWORD module (downloaded, or imported from a backup
/// or another Bible app's modules backup) and lets the reader uninstall it.
class InstalledModulesPage extends StatefulWidget {
  const InstalledModulesPage({super.key, required this.swordStore});

  final SwordModuleStore swordStore;

  @override
  State<InstalledModulesPage> createState() => _InstalledModulesPageState();
}

class _InstalledModulesPageState extends State<InstalledModulesPage> {
  final Set<String> _removing = {};

  @override
  void initState() {
    super.initState();
    widget.swordStore.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.swordStore.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _confirmUninstall(SwordConf conf) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Uninstall ${conf.id}?'),
        content: Text(
          '${conf.title} will be removed from this device. Your bookmarks, '
          'notes and highlights are kept. You can import or download it '
          'again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm-uninstall'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Uninstall'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _removing.add(conf.id));
    try {
      await widget.swordStore.remove(conf.id);
      messenger.showSnackBar(
        SnackBar(content: Text('Uninstalled ${conf.id}.')),
      );
    } on Object {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not uninstall ${conf.id}.')),
      );
    } finally {
      if (mounted) setState(() => _removing.remove(conf.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final modules = [...widget.swordStore.installedModules]
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: const Text('Installed modules')),
      body: modules.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No modules are installed. Bibles, commentaries and '
                  'dictionaries you import or download will be listed here.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Modules imported from a backup or downloaded. The Bibles '
                    'that come with the app are always kept.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final conf in modules) _tile(conf),
              ],
            ),
    );
  }

  Widget _tile(SwordConf conf) {
    final doc = conf.toLibraryDocument(installed: true);
    final removing = _removing.contains(conf.id);
    return ListTile(
      key: ValueKey('installed-module-${conf.id}'),
      leading: Icon(doc.type.icon),
      title: Text(conf.title),
      subtitle: Text('${conf.id} · ${doc.type.label} · ${doc.language.label}'),
      trailing: removing
          ? const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : IconButton(
              key: ValueKey('uninstall-module-${conf.id}'),
              tooltip: 'Uninstall ${conf.id}',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => unawaited(_confirmUninstall(conf)),
            ),
    );
  }
}
