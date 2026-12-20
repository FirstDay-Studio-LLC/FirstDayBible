// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/bundled_bibles.dart';
import '../sword/sword_conf.dart';

/// Selection returned from [BiblePicker.showWithExtras].
class BiblePickerChoice {
  const BiblePickerChoice.bundled(BundledBible bible)
    : bundled = bible,
      sword = null;
  const BiblePickerChoice.sword(SwordConf conf) : bundled = null, sword = conf;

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
    this.recentKeys,
    this.extraBibles = const [],
  });

  /// The translation being read, shown selected.
  final BundledBible current;

  /// Active installed SWORD Bible module id, if any.
  final String? currentSwordId;

  /// Translations opened lately, newest first.
  final List<BundledBible> recent;

  /// Every Bible opened lately, newest first, as saved by
  /// `AppSettings.recentBibleKeys`: bundled abbreviations and `sword:` ids.
  /// When given, the Recent tab also lists installed modules from
  /// [extraBibles] that were used lately.
  final List<String>? recentKeys;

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
    List<String>? recentKeys,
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
      recentKeys: recentKeys,
      extraBibles: extraBibles,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recentList = _recentEntries();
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
                _list(context, [
                  for (final b in BundledBible.values)
                    (bundled: b, sword: null),
                  for (final c in extraBibles) (bundled: null, sword: c),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The Recent tab: the Bible being read first, then the others opened
  /// lately, newest first. Modules no longer installed are left out.
  List<_Entry> _recentEntries() {
    final swordId = currentSwordId;
    final currentSword = swordId == null
        ? null
        : extraBibles.where((c) => c.id == swordId).firstOrNull;
    final entries = <_Entry>[
      if (currentSword != null)
        (bundled: null, sword: currentSword)
      else
        (bundled: current, sword: null),
    ];
    bool isCurrent(_Entry e) =>
        (currentSword == null && e.bundled == current) ||
        (currentSword != null && e.sword?.id == currentSword.id);
    final keys = recentKeys;
    if (keys == null) {
      for (final b in recent) {
        final e = (bundled: b, sword: null);
        if (!isCurrent(e)) entries.add(e);
      }
      return entries;
    }
    for (final key in keys) {
      _Entry? e;
      if (key.startsWith(swordKeyPrefix)) {
        final id = key.substring(swordKeyPrefix.length);
        final conf = extraBibles.where((c) => c.id == id).firstOrNull;
        if (conf != null) e = (bundled: null, sword: conf);
      } else {
        final b = BundledBible.values
            .where((b) => b.abbreviation == key)
            .firstOrNull;
        if (b != null) e = (bundled: b, sword: null);
      }
      if (e != null && !isCurrent(e)) entries.add(e);
    }
    return entries;
  }

  /// Marks an installed module in [recentKeys]; the same prefix as
  /// `AppSettings.swordRecentPrefix`.
  static const String swordKeyPrefix = 'sword:';

  Widget _list(BuildContext context, List<_Entry> entries) {
    final theme = Theme.of(context);
    return ListView(
      shrinkWrap: true,
      children: [
        for (final entry in entries)
          if (entry.bundled case final bible?)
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
            )
          else if (entry.sword case final conf?)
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
                  fontWeight: currentSwordId == conf.id
                      ? FontWeight.bold
                      : null,
                ),
              ),
              subtitle: Text('${conf.title} (${conf.useDecision.shortLabel})'),
              trailing: Text(
                conf.languageCode,
                style: theme.textTheme.bodySmall,
              ),
              onTap: () =>
                  Navigator.of(context).pop(BiblePickerChoice.sword(conf)),
            ),
      ],
    );
  }
}

typedef _Entry = ({BundledBible? bundled, SwordConf? sword});
