// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../bible/bundled_bibles.dart';
import '../bible/reference.dart';
import '../settings/app_settings.dart';
import '../sword/sword_conf.dart';
import '../sword/sword_repository.dart';
import 'bible_choice.dart';
import 'reader_controller.dart';
import 'verse_in_bibles.dart';

export 'bible_choice.dart';

/// Sheet that slides up over the text to choose a Bible translation, with
/// a Recent tab (newest first) and an All tab. Pops with the choice, or
/// null if closed.
class BiblePicker extends StatelessWidget {
  const BiblePicker({
    super.key,
    required this.current,
    required this.recent,
    this.verse,
    this.sources = const [],
    this.currentSwordId,
    this.recentKeys,
    this.extraBibles = const [],
  });

  /// The verse being read, shown in each of [sources] on its own tab; null
  /// leaves the tab out.
  final VerseRef? verse;
  final List<VerseSource> sources;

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

  /// Opens the picker over [controller]'s reader and switches to the Bible
  /// chosen.
  static Future<void> choose(
    BuildContext context, {
    required ReaderController controller,
    required AppSettings settings,
    SwordModuleStore? store,
  }) async {
    final choice = await showWithExtras(
      context,
      current: controller.translation,
      currentSwordId: controller.customTranslation?.id,
      recent: settings.recentBibles,
      recentKeys: settings.recentBibleKeys,
      extraBibles: store?.installedBibles ?? const [],
      verse: controller.currentVerse,
      sources: VerseSource.all(controller, store),
    );
    if (choice != null) controller.read(choice);
  }

  /// Opens the picker supporting both bundled translations and [extraBibles].
  static Future<BiblePickerChoice?> showWithExtras(
    BuildContext context, {
    required BundledBible current,
    String? currentSwordId,
    required List<BundledBible> recent,
    List<String>? recentKeys,
    List<SwordConf> extraBibles = const [],
    VerseRef? verse,
    List<VerseSource> sources = const [],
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
      verse: verse,
      sources: sources,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recentList = _recentEntries();
    return DefaultTabController(
      length: verse == null ? 2 : 3,
      // Until a second translation has been read, All is more useful.
      initialIndex: recentList.length > 1
          ? 0
          : verse == null
          ? 1
          : 2,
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
          TabBar(
            tabs: [
              const Tab(key: ValueKey('bibles-recent'), text: 'Recent'),
              if (verse != null)
                const Tab(key: ValueKey('bibles-verse'), text: 'This verse'),
              const Tab(key: ValueKey('bibles-all'), text: 'All'),
            ],
          ),
          Flexible(
            child: TabBarView(
              children: [
                _list(context, recentList),
                if (verse case final verse?)
                  VerseInBibles(
                    verse: verse,
                    sources: sources,
                    onPick: Navigator.of(context).pop,
                  ),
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
