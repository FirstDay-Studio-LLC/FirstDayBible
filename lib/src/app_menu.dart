// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

/// The side menu opened from the reader's top-left button: every part of
/// the app in one list, with settings at the bottom.
class AppMenu extends StatelessWidget {
  const AppMenu({
    super.key,
    required this.onChooseBible,
    required this.onFind,
    required this.onReadAloud,
    required this.onBookmarks,
    required this.onStudyPads,
    required this.onMemoryVerses,
    required this.onDailyReading,
    required this.onStudyTools,
    required this.onProgress,
    required this.onHistory,
    this.onChurch,
    required this.onBackup,
    required this.onSettings,
    required this.onDownloads,
    required this.onCopyrights,
    required this.onPrivacy,
    this.permanent = false,
  });

  /// Whether the menu stays open beside the reader (tablets) instead of
  /// sliding over it.
  final bool permanent;

  final VoidCallback onChooseBible;
  final VoidCallback onFind;
  final VoidCallback onReadAloud;
  final VoidCallback onBookmarks;
  final VoidCallback onStudyPads;
  final VoidCallback onMemoryVerses;
  final VoidCallback onDailyReading;
  final VoidCallback onStudyTools;
  final VoidCallback onProgress;
  final VoidCallback onHistory;
  final VoidCallback? onChurch;
  final VoidCallback onBackup;
  final VoidCallback onSettings;
  final VoidCallback onDownloads;
  final VoidCallback onCopyrights;
  final VoidCallback onPrivacy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget item(String key, IconData icon, String label, VoidCallback onTap) =>
        ListTile(
          key: ValueKey(key),
          leading: Icon(icon),
          title: Text(label),
          onTap: onTap,
        );
    return Drawer(
      key: ValueKey(permanent ? 'app-menu-panel' : 'app-menu'),
      elevation: permanent ? 0 : null,
      shape: permanent ? const RoundedRectangleBorder() : null,
      backgroundColor: permanent ? theme.colorScheme.surfaceContainerLow : null,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 16, 12),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              'assets/brand/app-icon.png',
                              width: 56,
                              height: 56,
                              excludeFromSemantics: true,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox(width: 56, height: 56),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              'FirstDay Bible',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    item(
                      'menu-bible',
                      Icons.library_books_outlined,
                      'Choose Bible',
                      onChooseBible,
                    ),
                    item('menu-find', Icons.search, 'Find', onFind),
                    item(
                      'menu-read-aloud',
                      Icons.headphones_outlined,
                      'Read Aloud',
                      onReadAloud,
                    ),
                    item(
                      'marks-tile',
                      Icons.bookmark,
                      'Bookmarks',
                      onBookmarks,
                    ),
                    item('pads-tile', Icons.notes, 'Study Pads', onStudyPads),
                    item(
                      'memory-tile',
                      Icons.psychology_outlined,
                      'Memory Verses',
                      onMemoryVerses,
                    ),
                    item(
                      'menu-today',
                      Icons.event_note_outlined,
                      'Daily Reading',
                      onDailyReading,
                    ),
                    item(
                      'menu-study',
                      Icons.local_library_outlined,
                      'Study Tools',
                      onStudyTools,
                    ),
                    item(
                      'menu-downloads',
                      Icons.extension_outlined,
                      'Manage Modules',
                      onDownloads,
                    ),
                    item(
                      'menu-progress',
                      Icons.bar_chart,
                      'Reading Progress',
                      onProgress,
                    ),
                    item('menu-history', Icons.history, 'History', onHistory),
                    if (onChurch case final church?)
                      item(
                        'menu-church',
                        Icons.church_outlined,
                        'My Church',
                        church,
                      ),
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 16, 4),
                      child: Text(
                        'Manage',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    item(
                      'backup-tile',
                      Icons.backup_outlined,
                      'Backup and restore',
                      onBackup,
                    ),
                    item(
                      'settings-tile',
                      Icons.settings_outlined,
                      'Settings',
                      onSettings,
                    ),
                    item(
                      'menu-copyrights',
                      Icons.copyright_outlined,
                      'Copyrights',
                      onCopyrights,
                    ),
                    item(
                      'menu-privacy',
                      Icons.privacy_tip_outlined,
                      'Privacy',
                      onPrivacy,
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Free and offline',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
