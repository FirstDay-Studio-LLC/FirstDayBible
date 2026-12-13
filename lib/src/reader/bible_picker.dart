// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/bundled_bibles.dart';
import '../sword/sword_conf.dart';

/// Selection returned from [BiblePicker.showWithExtras].
class BiblePickerChoice {
  const BiblePickerChoice.bundled(BundledBible bible)
    : bundled = bible,
      sword = null;
  const BiblePickerChoice.sword(SwordConf conf)
    : bundled = null,
      sword = conf;

  final BundledBible? bundled;
  final SwordConf? sword;
}

/// Sheet that slides up over the text to choose a Bible translation, with
/// a Recent tab (newest first) and an All tab. Pops with the choice, or
/// null if closed.
class BiblePicker extends StatelessWidget {
  const BiblePicker({
    super.key,
    required this.current,
    required this.recent,
    this.currentSwordId,
    this.extraBibles = const [],
  });

  /// The translation being read, shown selected.
  final BundledBible current;

  /// Active installed SWORD Bible module id, if any.
  final String? currentSwordId;

  /// Translations opened lately, newest first.
  final List<BundledBible> recent;

  /// Installed open-licensed SWORD Bibles shown alongside bundled ones.
  final List<SwordConf> extraBibles;

  /// Opens the picker for bundled translations and returns the choice.
  static Future<BundledBible?> show(
    BuildContext context, {
    required BundledBible current,
    required List<BundledBible> recent,
  }) async {
    final choice = await showModalBottomSheet<BiblePickerChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.6,
      ),
      builder: (_) => BiblePicker(current: current, recent: recent),
    );
    return choice?.bundled;
  }

  /// Opens the picker supporting both bundled translations and [extraBibles].
  static Future<BiblePickerChoice?> showWithExtras(
    BuildContext context, {
    required BundledBible current,
    String? currentSwordId,
    required List<BundledBible> recent,
    List<SwordConf> extraBibles = const [],
  }) => showModalBottomSheet<BiblePickerChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
    ),
    builder: (_) => BiblePicker(
      current: current,
      currentSwordId: currentSwordId,
      recent: recent,
      extraBibles: extraBibles,
    ),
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
                _list(context, recentList, const []),
                _list(context, BundledBible.values, extraBibles),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(
    BuildContext context,
    List<BundledBible> bibles,
    List<SwordConf> swords,
  ) {
    final theme = Theme.of(context);
    return ListView(
      shrinkWrap: true,
      children: [
        for (final bible in bibles)
          ListTile(
            key: ValueKey('bible-${bible.abbreviation}'),
            selected: currentSwordId == null && bible == current,
            leading: Icon(
              currentSwordId == null && bible == current
                  ? Icons.menu_book
                  : Icons.menu_book_outlined,
            ),
            title: Text(
              bible.abbreviation,
              style: TextStyle(
                fontWeight: currentSwordId == null && bible == current
                    ? FontWeight.bold
                    : null,
              ),
            ),
            subtitle: Text(bible.name),
            trailing: Text(
              'en',
              semanticsLabel: 'English',
              style: theme.textTheme.bodySmall,
            ),
            onTap: () =>
                Navigator.of(context).pop(BiblePickerChoice.bundled(bible)),
          ),
        for (final conf in swords)
          ListTile(
            key: ValueKey('bible-sword-${conf.id}'),
            selected: currentSwordId == conf.id,
            leading: Icon(
              currentSwordId == conf.id
                  ? Icons.menu_book
                  : Icons.menu_book_outlined,
            ),
            title: Text(
              conf.id,
              style: TextStyle(
                fontWeight: currentSwordId == conf.id ? FontWeight.bold : null,
              ),
            ),
            subtitle: Text(
              '${conf.title} (${conf.licenceDecision.shortLabel})',
            ),
            trailing: Text(conf.languageCode, style: theme.textTheme.bodySmall),
            onTap: () =>
                Navigator.of(context).pop(BiblePickerChoice.sword(conf)),
          ),
      ],
    );
  }
}
