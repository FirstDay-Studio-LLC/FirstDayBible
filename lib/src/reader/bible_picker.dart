// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/bundled_bibles.dart';

/// Sheet that slides up over the text to choose a Bible translation, with
/// a Recent tab (newest first) and an All tab. Pops with the choice, or
/// null if closed.
class BiblePicker extends StatelessWidget {
  const BiblePicker({super.key, required this.current, required this.recent});

  /// The translation being read, shown selected.
  final BundledBible current;

  /// Translations opened lately, newest first.
  final List<BundledBible> recent;

  /// Opens the picker and returns the choice.
  static Future<BundledBible?> show(
    BuildContext context, {
    required BundledBible current,
    required List<BundledBible> recent,
  }) => showModalBottomSheet<BundledBible>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
    ),
    builder: (_) => BiblePicker(current: current, recent: recent),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recentList = [current, ...recent.where((b) => b != current)];
    return DefaultTabController(
      length: 2,
      // Until a second translation has been read, All is more useful.
      initialIndex: recentList.length > 1 ? 0 : 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text('Bible', style: theme.textTheme.titleLarge),
                ),
                const CloseButton(),
              ],
            ),
          ),
          const TabBar(
            tabs: [
              Tab(key: ValueKey('bibles-recent'), text: 'Recent'),
              Tab(key: ValueKey('bibles-all'), text: 'All'),
            ],
          ),
          Flexible(
            child: TabBarView(
              children: [
                _list(context, recentList),
                _list(context, BundledBible.values),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, List<BundledBible> bibles) {
    final theme = Theme.of(context);
    return ListView(
      shrinkWrap: true,
      children: [
        for (final bible in bibles)
          ListTile(
            key: ValueKey('bible-${bible.abbreviation}'),
            selected: bible == current,
            leading: Icon(
              bible == current ? Icons.menu_book : Icons.menu_book_outlined,
            ),
            title: Text(
              bible.abbreviation,
              style: TextStyle(
                fontWeight: bible == current ? FontWeight.bold : null,
              ),
            ),
            subtitle: Text(bible.name),
            trailing: Text(
              'en',
              semanticsLabel: 'English',
              style: theme.textTheme.bodySmall,
            ),
            onTap: () => Navigator.of(context).pop(bible),
          ),
      ],
    );
  }
}
