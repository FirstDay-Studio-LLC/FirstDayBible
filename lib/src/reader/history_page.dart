// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../settings/app_settings.dart';

/// The chapters read lately, newest first. Tapping one opens it.
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.settings, required this.onOpen});

  final AppSettings settings;
  final ValueChanged<ChapterPlace> onOpen;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final history = settings.history;
        return Scaffold(
          appBar: AppBar(
            title: const Text('History'),
            actions: [
              if (history.isNotEmpty)
                IconButton(
                  key: const ValueKey('clear-history'),
                  tooltip: 'Clear history',
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: settings.clearHistory,
                ),
            ],
          ),
          body: history.isEmpty
              ? const Center(child: Text('Chapters you read show up here.'))
              : ListView(
                  children: [
                    for (final place in history)
                      ListTile(
                        leading: const Icon(Icons.history),
                        title: Text('$place'),
                        onTap: () => onOpen(place),
                      ),
                  ],
                ),
        );
      },
    );
  }
}
