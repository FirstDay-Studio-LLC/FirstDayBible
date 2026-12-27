// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ai/ai_account.dart';
import '../ai/ask_ai_page.dart';
import '../annotations/annotations.dart';
import '../annotations/verse_actions.dart';
import '../annotations/verse_mark.dart';
import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../bible/bundled_bibles.dart';
import '../bible/reference.dart';
import '../layout.dart';
import '../progress/chapters_read.dart';
import '../rating.dart';
import '../search/search_page.dart';
import '../settings/app_settings.dart';
import '../settings/text_options.dart';
import '../share/share_page.dart';
import '../study/cross_references.dart' show CrossReferenceLoader;
import '../study/cross_references_page.dart';
import '../study/interlinear.dart' show InterlinearLoader;
import '../study/lexicon.dart'
    show
        LexiconLoader,
        StrongsDictionary,
        loadBriefLexicon,
        loadBundledStrongsDictionary;
import '../study/strong_definition_page.dart';
import '../study/strongs_inline.dart';
import '../study/study_page.dart' show FindVerses;
import '../study/tagged_text.dart'
    show TaggedText, TaggedTextLoader, TaggedWord, loadBundledStrongs;
import '../study/verse_study_sheet.dart';
import '../study/verse_words_page.dart';
import '../sword/sword_conf.dart';
import '../sword/sword_repository.dart';
import 'bible_picker.dart';
import 'chapter_layout.dart';
import 'chapter_pager.dart';
import 'compare_layout.dart';
import 'continuous_chapters.dart';
import 'full_screen.dart';
import 'passage_picker.dart';
import 'read_aloud.dart';
import 'reader_controller.dart';
import 'reading_style.dart';
import 'tilt_scroll.dart';
import 'verse_finder.dart';
import 'verse_in_bibles.dart';
import 'verse_note_sheet.dart';
import 'verse_selection.dart';

/// The Read screen: one chapter of one translation. The top bar shows the
/// place and the translation (tap either to change it), buttons for the
/// Bible picker, study tools and the original languages, and a menu with
/// read aloud, find and split view.
class ReaderPage extends StatelessWidget {
  const ReaderPage({
    super.key,
    required this.controller,
    required this.settings,
    required this.annotations,
    required this.readAloud,
    this.onMemorize,
    this.onOriginal,
    this.onCommentaries,
    this.swordStore,
    this.interlinearLoader,
    this.crossReferenceLoader,
    this.strongsLoader,
    this.lexiconLoader,
    this.onFindVerses,
    this.drawer,
    this.onStudy,
    this.onToday,
    this.studyPane,
    this.fullScreen,
    this.tilt,
    this.onWorkspaces,
    this.chapters,
    this.body,
    this.onLink,
    this.onNewWindow,
    this.ai,
  });

  /// The reader's own AI; null hides everything about it.
  final AiAccount? ai;

  /// Shown in place of the text, such as several windows of it.
  final Widget? body;

  /// Opens the passage of a note or cross reference; null opens it here.
  final ValueChanged<Passage>? onLink;

  /// Opens another window; null hides the choice.
  final VoidCallback? onNewWindow;

  /// Scrolls the text while the device is tilted; null hides the choice.
  final TiltScroll? tilt;

  /// Opens the list of workspaces; null hides the choice.
  final VoidCallback? onWorkspaces;

  /// The chapters marked as read; null hides the choice.
  final ChaptersRead? chapters;

  /// Double-tapping empty space turns this on and off; null leaves double taps
  /// alone.
  final FullScreen? fullScreen;

  /// On tablets in landscape, verse study tools (cross references and
  /// original words) open here, beside the text. Null always opens them
  /// over the reader.
  final StudyPane? studyPane;

  /// The side menu opened from the top-left button; null hides the button.
  final Widget? drawer;

  /// Opens the study tools; null hides the button.
  final VoidCallback? onStudy;

  /// Opens today's reading from the bottom bar; null hides it.
  final VoidCallback? onToday;

  /// Loads the cross references; null uses the bundled file.
  final CrossReferenceLoader? crossReferenceLoader;

  /// Loads a translation's Strong's numbers; null uses the bundled files.
  final TaggedTextLoader? strongsLoader;

  /// Loads a lexicon; null uses the bundled files.
  final LexiconLoader? lexiconLoader;

  /// Lists the verses that use a word; null hides that button.
  final FindVerses? onFindVerses;

  /// Loads the interlinears for a search by Strong's number; null uses the
  /// bundled files.
  final InterlinearLoader? interlinearLoader;

  final ReaderController controller;

  /// Reads the chapter aloud and marks the verse being read.
  final ReadAloud readAloud;

  /// Opens memorizing practice for a verse; null hides the choice.
  final ValueChanged<VerseRef>? onMemorize;

  /// Opens a chapter in Hebrew (Old Testament) or Greek (New Testament);
  /// null hides the button.
  final void Function(BibleBook book, int chapter)? onOriginal;

  /// Opens installed commentaries for a verse, or just the one with id
  /// `only`; null hides the choice.
  final void Function(VerseRef ref, {String? only})? onCommentaries;

  /// Optional installed SWORD module store for Bibles in split/picker views.
  final SwordModuleStore? swordStore;

  /// Bookmarks, highlights and notes shown on the text.
  final Annotations annotations;

  /// Supplies the Bible text size.
  final AppSettings settings;

  Future<void> _pickPassage(BuildContext context) async {
    final choice = await PassagePicker.show(
      context,
      current: controller.book,
      verses: settings.pickVerse ? _verseNumbers : null,
      downColumns: settings.booksDownColumns,
    );
    if (choice == null) return;
    final verse = choice.verse;
    if (verse == null) {
      controller.goTo(choice.book, choice.chapter);
    } else {
      controller.openPassage(
        Passage.verses(VerseRef(choice.book, choice.chapter, verse)),
      );
    }
  }

  /// The verse numbers of a chapter in the translation being read.
  List<int> _verseNumbers(BibleBook book, int chapter) {
    final items = controller.text?.chapter(book, chapter) ?? const [];
    return <int>{
      for (final v in items.whereType<Verse>())
        if (v.first > 0) v.first,
    }.toList();
  }

  Future<void> _openSearch(BuildContext context) async {
    final bible = controller.text;
    if (bible == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchPage(
          bible: bible,
          currentBook: controller.book,
          onOpen: controller.openPassage,
          interlinearLoader: interlinearLoader,
        ),
      ),
    );
  }

  Future<void> _pickBible(BuildContext context) => BiblePicker.choose(
    context,
    controller: controller,
    settings: settings,
    store: swordStore,
  );

  Future<void> _pickCompare(BuildContext context) async {
    final extras = swordStore?.installedBibles ?? const <SwordConf>[];
    // Values are bundled indexes >= 0, -1 for off, or <= -2 for SWORD modules.
    final choice = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        key: const ValueKey('compare-dialog'),
        title: const Text('Compare two Bibles'),
        children: [
          _compareOption(
            context,
            -1,
            'One translation',
            controller.compareWithId == null,
          ),
          for (final bible in BundledBible.values)
            if (controller.customTranslation != null ||
                bible != controller.translation)
              _compareOption(
                context,
                bible.index,
                'Compare with ${bible.abbreviation}',
                controller.customCompareWith == null &&
                    controller.compareWith == bible,
              ),
          for (final (idx, conf) in extras.indexed)
            if (controller.customTranslation?.id != conf.id)
              _compareOption(
                context,
                -2 - idx,
                'Compare with ${conf.id}',
                controller.customCompareWith?.id == conf.id,
              ),
        ],
      ),
    );
    if (choice == null) return;
    if (choice == -1) {
      controller.setCompareWith(null);
    } else if (choice >= 0) {
      controller.setCompareWith(BundledBible.values[choice]);
    } else {
      controller.setSwordCompareWith(extras[-choice - 2]);
    }
  }

  Widget _compareOption(
    BuildContext context,
    int value,
    String label,
    bool checked,
  ) => SimpleDialogOption(
    key: ValueKey('compare-$value'),
    onPressed: () => Navigator.of(context).pop(value),
    child: Row(
      children: [
        Icon(checked ? Icons.radio_button_checked : Icons.radio_button_off),
        const SizedBox(width: 16),
        Expanded(child: Text(label)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        settings,
        annotations,
        readAloud,
        ?studyPane,
        ?fullScreen,
        ?tilt,
        ?ai,
        ?chapters,
      ]),
      builder: (context, _) {
        final text = body ?? _body(context);
        final theme = Theme.of(context);
        final title = '${controller.book.name} ${controller.chapter}';
        final subtitle = controller.subtitleLabel;
        final oldTestament = controller.book.testament == Testament.old;
        // Phones: the everyday places are in a bar at the bottom, and the
        // study choices move into the menu so the title has room. Tablets
        // keep everything along the top, beside their side menu.
        final phone = drawer != null;
        final hasStrongs = controller.hasStrongs;
        final pane = studyPane;
        final paneShown =
            pane != null && pane.isOpen && showsStudyPane(context);
        final mainBody = paneShown
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: text),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    key: const ValueKey('study-pane'),
                    width: studyPaneWidth,
                    child: StudyPaneView(pane: pane),
                  ),
                ],
              )
            : text;
        final bodyWithWarning =
            annotations.loadError == null && annotations.saveError == null
            ? mainBody
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _annotationsErrorBanner(theme),
                  Expanded(child: mainBody),
                ],
              );
        final full = fullScreen?.isOn ?? false;
        final scaffold = Scaffold(
          drawer: drawer,
          appBar: full
              ? null
              : AppBar(
                  leading: drawer == null
                      ? null
                      : Builder(
                          builder: (context) => IconButton(
                            key: const ValueKey('menu-button'),
                            tooltip: 'Menu',
                            icon: const Icon(Icons.menu),
                            onPressed: () => Scaffold.of(context).openDrawer(),
                          ),
                        ),
                  titleSpacing: drawer == null ? null : 0,
                  // Only the place opens the book chooser. The translation name
                  // below it is just a label: the Bible button changes it.
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        key: const ValueKey('passage-button'),
                        onTap: () => _pickPassage(context),
                        borderRadius: BorderRadius.circular(8),
                        // The whole book name on one line: long names such as
                        // "1 Thessalonians 5" shrink to fit instead of being cut
                        // off or split.
                        child: FittedBox(
                          key: const ValueKey('passage-title'),
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            title,
                            maxLines: 1,
                            softWrap: false,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 19,
                            ),
                          ),
                        ),
                      ),
                      Text(
                        subtitle,
                        key: const ValueKey('translation-subtitle'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    if (phone)
                      Tooltip(
                        message: 'Choose Bible',
                        child: TextButton(
                          key: const ValueKey('translation-menu'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () => _pickBible(context),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 96),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    controller.translationId,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const Icon(Icons.arrow_drop_down, size: 20),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      IconButton(
                        key: const ValueKey('translation-menu'),
                        tooltip: 'Choose Bible',
                        icon: const Icon(Icons.menu_book),
                        onPressed: () => _pickBible(context),
                      ),
                    if (!phone && hasStrongs)
                      IconButton(
                        key: const ValueKey('strongs-button'),
                        tooltip:
                            "Strong's numbers: ${settings.strongsDisplay.label}",
                        // The icon shows the current choice; dimmed when off.
                        icon: Icon(
                          switch (settings.strongsDisplay) {
                            StrongsDisplay.numbers => Icons.tag,
                            StrongsDisplay.words => Icons.format_underlined,
                            StrongsDisplay.off => Icons.tag,
                          },
                          color: settings.strongsDisplay == StrongsDisplay.off
                              ? theme.colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.5,
                                )
                              : null,
                        ),
                        onPressed: () =>
                            unawaited(_pickStrongsDisplay(context)),
                      ),
                    if (!phone && onStudy != null)
                      IconButton(
                        key: const ValueKey('study-button'),
                        tooltip: 'Study tools',
                        icon: const Icon(Icons.local_library_outlined),
                        onPressed: onStudy,
                      ),
                    if (!phone && onOriginal != null)
                      IconButton(
                        key: const ValueKey('original-button'),
                        tooltip: oldTestament
                            ? 'Hebrew interlinear'
                            : 'Greek interlinear',
                        icon: Text(
                          oldTestament ? 'אב' : 'αβ',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onPressed: () =>
                            onOriginal!(controller.book, controller.chapter),
                      ),
                    PopupMenuButton<_ReaderAction>(
                      key: const ValueKey('reader-more'),
                      tooltip: 'More',
                      onSelected: (action) {
                        switch (action) {
                          case _ReaderAction.readAloud:
                            if (readAloud.isActive) {
                              readAloud.stop();
                            } else {
                              readAloud
                                ..use(controller)
                                ..start();
                            }
                          case _ReaderAction.search:
                            unawaited(_openSearch(context));
                          case _ReaderAction.compare:
                            unawaited(_pickCompare(context));
                          case _ReaderAction.strongs:
                            unawaited(_pickStrongsDisplay(context));
                          case _ReaderAction.original:
                            onOriginal!(controller.book, controller.chapter);
                          case _ReaderAction.study:
                            _studyVerse(context);
                          case _ReaderAction.askAi:
                            _openAi(context, controller.currentVerse);
                          case _ReaderAction.textOptions:
                            unawaited(showTextOptions(context, settings));
                          case _ReaderAction.fullScreen:
                            fullScreen!.toggle();
                          case _ReaderAction.tilt:
                            _toggleTilt(context);
                          case _ReaderAction.newWindow:
                            onNewWindow!();
                          case _ReaderAction.workspaces:
                            onWorkspaces!();
                          case _ReaderAction.markRead:
                            _toggleRead(context);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          key: const ValueKey('read-aloud-button'),
                          value: _ReaderAction.readAloud,
                          enabled:
                              readAloud.isActive || controller.items.isNotEmpty,
                          child: ListTile(
                            leading: Icon(
                              readAloud.isActive
                                  ? Icons.volume_off_outlined
                                  : Icons.headphones_outlined,
                            ),
                            title: Text(
                              readAloud.isActive
                                  ? 'Stop reading'
                                  : 'Read aloud',
                            ),
                          ),
                        ),
                        PopupMenuItem(
                          key: const ValueKey('search-button'),
                          value: _ReaderAction.search,
                          enabled: controller.text != null,
                          child: const ListTile(
                            leading: Icon(Icons.search),
                            title: Text('Find'),
                          ),
                        ),
                        PopupMenuItem(
                          key: const ValueKey('study-verse-menu'),
                          value: _ReaderAction.study,
                          enabled: controller.text != null,
                          child: const ListTile(
                            leading: Icon(Icons.manage_search),
                            title: Text('Study this verse'),
                          ),
                        ),
                        PopupMenuItem(
                          key: const ValueKey('compare-menu'),
                          value: _ReaderAction.compare,
                          child: ListTile(
                            leading: Icon(
                              controller.compareWithId == null
                                  ? Icons.vertical_split_outlined
                                  : Icons.vertical_split,
                            ),
                            title: const Text('Compare two Bibles'),
                          ),
                        ),
                        if (phone && onOriginal != null)
                          PopupMenuItem(
                            key: const ValueKey('original-button'),
                            value: _ReaderAction.original,
                            child: ListTile(
                              leading: const Icon(Icons.translate),
                              title: Text(
                                oldTestament
                                    ? 'Hebrew word by word'
                                    : 'Greek word by word',
                              ),
                            ),
                          ),
                        if (phone && hasStrongs)
                          PopupMenuItem(
                            key: const ValueKey('strongs-button'),
                            value: _ReaderAction.strongs,
                            child: ListTile(
                              leading: const Icon(Icons.tag),
                              title: const Text("Strong's numbers"),
                              subtitle: Text(settings.strongsDisplay.label),
                            ),
                          ),
                        if (_showsAi)
                          PopupMenuItem(
                            key: const ValueKey('ai-menu'),
                            value: _ReaderAction.askAi,
                            enabled: controller.text != null,
                            child: const ListTile(
                              leading: Icon(Icons.auto_awesome),
                              title: Text('Ask my AI'),
                            ),
                          ),
                        const PopupMenuItem(
                          key: ValueKey('text-options-menu'),
                          value: _ReaderAction.textOptions,
                          child: ListTile(
                            leading: Icon(Icons.format_size),
                            title: Text('Text options'),
                          ),
                        ),
                        if (fullScreen != null)
                          const PopupMenuItem(
                            key: ValueKey('full-screen-menu'),
                            value: _ReaderAction.fullScreen,
                            child: ListTile(
                              leading: Icon(Icons.fullscreen),
                              title: Text('Full screen'),
                            ),
                          ),
                        if (tilt case final tilt?)
                          PopupMenuItem(
                            key: const ValueKey('tilt-menu'),
                            value: _ReaderAction.tilt,
                            child: ListTile(
                              leading: const Icon(Icons.screen_rotation_alt),
                              title: const Text('Tilt to scroll'),
                              trailing: tilt.isOn
                                  ? const Icon(Icons.check, semanticLabel: 'On')
                                  : null,
                            ),
                          ),
                        if (onNewWindow != null)
                          const PopupMenuItem(
                            key: ValueKey('new-window-menu'),
                            value: _ReaderAction.newWindow,
                            child: ListTile(
                              leading: Icon(Icons.add_to_photos_outlined),
                              title: Text('Open another window'),
                            ),
                          ),
                        if (onWorkspaces != null)
                          const PopupMenuItem(
                            key: ValueKey('workspaces-menu'),
                            value: _ReaderAction.workspaces,
                            child: ListTile(
                              leading: Icon(Icons.dashboard_outlined),
                              title: Text('Workspaces'),
                              subtitle: Text('Saved screen setups'),
                            ),
                          ),
                        if (chapters case final chapters?)
                          PopupMenuItem(
                            key: const ValueKey('mark-read-menu'),
                            value: _ReaderAction.markRead,
                            child: ListTile(
                              leading: Icon(
                                chapters.isRead(
                                      controller.book,
                                      controller.chapter,
                                    )
                                    ? Icons.check_circle
                                    : Icons.check_circle_outline,
                              ),
                              title: Text(
                                chapters.isRead(
                                      controller.book,
                                      controller.chapter,
                                    )
                                    ? 'Mark chapter as unread'
                                    : 'Mark chapter as read',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
          // Without the top bar the text has to clear the camera cut-out.
          body: SafeArea(
            top: full,
            left: full,
            right: full,
            bottom: false,
            child: bodyWithWarning,
          ),
          bottomNavigationBar: _bottomBar(context, phone: phone && !full),
          // Shown in full screen too, where there is no menu.
          floatingActionButton: tilt?.isOn ?? false
              ? FloatingActionButton.small(
                  key: const ValueKey('tilt-stop'),
                  tooltip: 'Stop scrolling by tilt',
                  onPressed: tilt!.stop,
                  child: const Icon(Icons.stop),
                )
              : null,
        );
        // Back stops picking verses, then closes the study pane, then leaves
        // full screen, before it leaves the reader. Always in the tree, so
        // the text stays where it was scrolled when one of these changes.
        final picking = controller.selection != null;
        return PopScope(
          canPop: !picking && !paneShown && !full,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (picking) {
              controller.endSelection();
            } else if (paneShown) {
              pane.close();
            } else {
              fullScreen?.leave();
            }
          },
          child: scaffold,
        );
      },
    );
  }

  /// Read, Search, Today and Study on phones, with the read-aloud controls
  /// above them while it reads; or the choices for the verses being picked.
  Widget? _bottomBar(BuildContext context, {required bool phone}) {
    if (controller.selection != null) {
      return VerseSelectionBar(reader: controller, annotations: annotations);
    }
    final aloud = readAloud.isActive
        ? ReadAloudBar(readAloud: readAloud, settings: settings)
        : null;
    // A phone turned sideways has too little height for the bar.
    final tall = MediaQuery.sizeOf(context).height >= 480;
    if (!phone || !tall || onToday == null) return aloud;
    final places = <(String, IconData, String, VoidCallback?)>[
      ('nav-read', Icons.menu_book, 'Read', null),
      (
        'nav-search',
        Icons.search,
        'Search',
        () => unawaited(_openSearch(context)),
      ),
      ('nav-today', Icons.event_note_outlined, 'Today', onToday),
      if (onStudy != null)
        ('study-button', Icons.local_library_outlined, 'Study', onStudy),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?aloud,
        NavigationBar(
          key: const ValueKey('bottom-bar'),
          height: 64,
          selectedIndex: 0,
          onDestinationSelected: (i) => places[i].$4?.call(),
          destinations: [
            for (final (key, icon, label, _) in places)
              NavigationDestination(
                key: ValueKey(key),
                icon: Icon(icon),
                label: label,
              ),
          ],
        ),
      ],
    );
  }

  Widget _annotationsErrorBanner(ThemeData theme) => Material(
    key: const ValueKey('annotations-load-error'),
    color: theme.colorScheme.errorContainer,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_outlined,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              annotations.loadError != null
                  ? 'Your saved bookmarks and notes could not be opened. '
                        'Changes made now will not be saved.'
                  : 'Your newest bookmarks and notes could not be saved. '
                        'Your device may be out of space.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  void _copyVerse(BuildContext context, VerseRef ref) {
    final bible = controller.text;
    if (bible == null) return;
    final text = verseTextAt(bible, ref.book, ref.chapter, ref.verse);
    if (text.isEmpty) return;
    final formatted = '$text\n— ${ref.label} (${controller.translationId})';
    unawaited(Clipboard.setData(ClipboardData(text: formatted)));
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(content: Text('Copied ${ref.label}')));
  }

  void _shareVerse(BuildContext context, VerseRef ref) {
    final bible = controller.text;
    if (bible == null) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SharePreviewPage.verse(bible: bible, ref: ref),
        ),
      ),
    );
  }

  /// Opens a verse study page in the study pane on wide screens, or else
  /// over the reader. Returns false when it wasn't opened in the pane.
  bool _openInPane(BuildContext context, Widget page) {
    final pane = studyPane;
    if (pane == null || !showsStudyPane(context)) return false;
    pane.open(page);
    return true;
  }

  void _toggleTilt(BuildContext context) {
    tilt!.toggle();
    if (!tilt!.isOn) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Hold your device as you like to read. Tip the top away to go '
            'on, or toward you to go back. Touch the text to rest.',
          ),
          duration: Duration(seconds: 8),
        ),
      );
  }

  void _toggleRead(BuildContext context) {
    final (book, chapter) = (controller.book, controller.chapter);
    final read = !chapters!.isRead(book, chapter);
    chapters!.setRead(book, chapter, read: read);
    if (read) unawaited(RatingAsk().good());
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${book.name} $chapter marked as ${read ? 'read' : 'unread'}',
          ),
        ),
      );
  }

  /// Opens what there is to study on the verse at the top of the screen, or
  /// the one jumped to.
  void _studyVerse(BuildContext context) {
    final ref = controller.currentVerse;
    unawaited(
      VerseStudySheet.show(
        context,
        verse: ref,
        annotations: annotations,
        store: swordStore,
        onCommentary: onCommentaries == null
            ? null
            : (id) => onCommentaries!(ref, only: id),
        onCompare: () => _openTranslations(context, ref),
        onCrossReferences: () => _openCrossReferences(context, ref),
        onWords: () => _openWords(context, ref),
        onAskAi: _showsAi ? () => _openAi(context, ref) : null,
      ),
    );
  }

  bool get _showsAi => ai != null && !ai!.hidden;

  /// Asks the reader's own AI about [ref].
  void _openAi(BuildContext context, VerseRef ref) {
    final bible = controller.text;
    if (bible == null) return;
    final page = AskAiPage(
      key: ValueKey('ai ${ref.code}'),
      account: ai!,
      verse: ref,
      bible: bible,
      annotations: annotations,
    );
    if (_openInPane(context, page)) return;
    unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
    );
  }

  /// Opens [ref] in every Bible on the device.
  void _openTranslations(BuildContext context, VerseRef ref) {
    final verses = _verseNumbers(ref.book, ref.chapter);
    CompareTranslationsPage page({required bool pop}) =>
        CompareTranslationsPage(
          key: ValueKey('translations ${ref.code}'),
          verse: ref,
          sources: VerseSource.all(controller, swordStore),
          lastVerse: verses.lastOrNull ?? ref.verse,
          popOnPick: pop,
          onPick: (choice, verse) {
            controller
              ..read(choice)
              ..openPassage(Passage.verses(verse));
          },
        );
    if (_openInPane(context, page(pop: false))) return;
    unawaited(
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => page(pop: true))),
    );
  }

  void _link(Passage passage) => (onLink ?? controller.openPassage)(passage);

  void _openCrossReferences(BuildContext context, VerseRef ref) {
    final bible = controller.text;
    if (bible == null) return;
    final inPane = _openInPane(
      context,
      CrossReferencesPage(
        key: const ValueKey('pane-cross-references'),
        verse: ref,
        bible: bible,
        onOpen: _link,
        loader: crossReferenceLoader,
        popOnOpen: false,
      ),
    );
    if (inPane) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CrossReferencesPage(
            verse: ref,
            bible: bible,
            onOpen: _link,
            loader: crossReferenceLoader,
          ),
        ),
      ),
    );
  }

  void _verseActions(BuildContext context, String number, {String? word}) {
    final ref = VerseRef(
      controller.book,
      controller.chapter,
      verseStart(number),
    );
    unawaited(
      VerseActionsSheet.show(
        context,
        ref: ref,
        annotations: annotations,
        onCopy: () => _copyVerse(context, ref),
        onSelectMore: controller.compareWithId != null
            ? null
            : () => controller.startSelection(ref.book, ref.chapter, ref.verse),
        onReadAloud: () => readAloud
          ..use(controller)
          ..start(fromVerse: ref.verse),
        onMemorize: onMemorize == null ? null : () => onMemorize!(ref),
        onShare: () => _shareVerse(context, ref),
        onCrossReferences: () => _openCrossReferences(context, ref),
        onCommentaries: onCommentaries == null
            ? null
            : () => onCommentaries!(ref),
        onCompare: () => _openTranslations(context, ref),
        onWords: () => _openWords(context, ref),
        word: word,
        onWord: word == null
            ? null
            : () => _openWords(context, ref, word: word),
        reader: controller,
        isJumpMarked: () => _jumpMarked(ref, number),
        onClearJumpMark: controller.clearFocus,
      ),
    );
  }

  /// Whether verse [number] of [ref]'s chapter is marked because the
  /// reader jumped to it. The verse being read aloud doesn't count.
  bool _jumpMarked(VerseRef ref, String number) {
    final start = controller.focusStart;
    if (start == null ||
        controller.focusQuiet ||
        controller.focusPlace != (ref.book, ref.chapter)) {
      return false;
    }
    return overlapsFocus(number, (start, controller.focusEnd ?? start));
  }

  void _openWords(BuildContext context, VerseRef ref, {String? word}) {
    final page = VerseWordsPage(
      verse: ref,
      // Translations without Strong's numbers show the KJV's words.
      bible: controller.customTranslation == null && controller.hasStrongs
          ? controller.translation
          : BundledBible.kjv,
      // Installed Bibles carry their own.
      words: controller.customTranslation != null && controller.hasStrongs
          ? _ownWords(ref)
          : null,
      wordsFrom: controller.translationName,
      word: word,
      loader: strongsLoader,
      lexiconLoader: lexiconLoader,
      settings: settings,
      onFindVerses: onFindVerses,
    );
    if (_openInPane(context, page)) return;
    unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
    );
  }

  /// The words with Strong's numbers that an installed Bible has for [ref].
  List<TaggedWord> _ownWords(VerseRef ref) => [
    for (final v
        in controller.text?.verses(ref.book, ref.chapter) ?? const <Verse>[])
      if (v.first == ref.verse) ...v.words,
  ];

  /// The verse being read aloud, or else the verses the reader was asked
  /// to show, or null.
  (int, int)? get _focus => _focusFor(controller.book, controller.chapter);

  /// The verse being read aloud in [chapter] of [book], or else the
  /// verses the reader was asked to show, or null.
  (int, int)? _focusFor(BibleBook book, int chapter) {
    final reading = readAloud.verse;
    if (reading != null &&
        readAloud.reader == controller &&
        readAloud.book == book &&
        readAloud.chapter == chapter) {
      return (reading, reading);
    }
    final start = controller.focusStart;
    if (start == null || controller.focusPlace != (book, chapter)) return null;
    return (start, controller.focusEnd ?? start);
  }

  /// Whether the marked verses on screen are the ones jumped to, not the
  /// verse being read aloud.
  bool get _showsJumpMark {
    final start = controller.focusStart;
    return start != null &&
        !controller.focusQuiet &&
        _focus == (start, controller.focusEnd ?? start);
  }

  /// Whether the verses in [_focusFor] are marked, not just scrolled to.
  bool get _marksFocus =>
      !controller.focusQuiet ||
      (readAloud.verse != null && readAloud.reader == controller);

  Widget _body(BuildContext context) {
    if (controller.error != null || controller.compareError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "This Bible couldn't be opened.",
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: controller.retry,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    final compareId = controller.compareWithId;
    final style = settings.readingStyle;
    if (controller.text == null ||
        (compareId != null && controller.compareText == null)) {
      return const Center(child: CircularProgressIndicator());
    }
    if (compareId != null) {
      final compareName =
          controller.customCompareWith?.title ??
          controller.compareWith?.name ??
          compareId;
      return _paged(
        CompareView(
          key: ValueKey(
            '${controller.translationId} $compareId '
            '${controller.book.code} ${controller.chapter}',
          ),
          leftTitle: controller.translationId,
          rightTitle: compareId,
          rows: pairVerses(controller.items, controller.compareItems),
          footer: '${controller.translationName} · $compareName',
          place: (controller.book, controller.chapter),
          textSize: settings.textSize,
          style: style,
          focus: _focus,
          markFocus: _marksFocus,
          focusRequest: controller.focusRequest,
          onClearFocus: _showsJumpMark ? controller.clearFocus : null,
          onPrevious: controller.hasPrevious ? controller.previous : null,
          onNext: controller.hasNext ? controller.next : null,
          startAtEnd: controller.openAtEnd,
        ),
      );
    }
    final display = _strongsDisplay;
    // An installed Bible has its Strong's numbers in its own text.
    if (display == StrongsDisplay.off || controller.customTranslation != null) {
      return _chapter(context, display, null);
    }
    return FutureBuilder<TaggedText?>(
      future: (strongsLoader ?? loadBundledStrongs)(controller.translation),
      builder: (context, snapshot) => _chapter(context, display, snapshot.data),
    );
  }

  Widget _chapter(
    BuildContext context,
    StrongsDisplay display,
    TaggedText? tagged,
  ) {
    final text = controller.text!;
    return _paged(
      pull: false,
      ContinuousChapters(
        key: ValueKey('${controller.translationId} ${controller.navigation}'),
        anchor: (controller.book, controller.chapter),
        hasText: (book, chapter) => text.chapter(book, chapter).isNotEmpty,
        footer: controller.translationName,
        margin: settings.readingStyle.margin.size,
        onVisible: (c) => controller.showChapter(c.$1, c.$2),
        onClearFocus: _showsJumpMark ? controller.clearFocus : null,
        buildChapter: (book, chapter) =>
            _chapterText(context, display, tagged, book, chapter),
      ),
    );
  }

  /// One chapter's text inside the continuous scroll.
  Widget _chapterText(
    BuildContext context,
    StrongsDisplay display,
    TaggedText? tagged,
    BibleBook book,
    int chapter,
  ) {
    final style = settings.readingStyle;
    // Taps act on the chapter they were made in.
    void here() => controller.showChapter(book, chapter);
    final picking = controller.selection;
    // While verses are being picked, a tap anywhere on one picks or drops it.
    void pick(String number) =>
        controller.toggleSelected(book, chapter, verseStart(number));
    return ChapterView(
      key: ValueKey('chapter ${book.code} $chapter'),
      embedded: true,
      heading: ChapterHeading(book: book, chapter: chapter),
      blocks: layoutChapter(
        controller.text!.chapter(book, chapter),
        versePerLine: style.versePerLine,
        notes: style.notes,
      ),
      place: (book, chapter),
      footer: controller.translationName,
      textSize: settings.textSize,
      style: style,
      onNoteTap: (verse, note) {
        if (picking != null) return pick(verse);
        unawaited(
          showVerseNote(
            context,
            verse: VerseRef(book, chapter, verseStart(verse)),
            note: note,
            bible: controller.text!,
            onOpen: _link,
          ),
        );
      },
      marks: annotations.inChapter(book, chapter),
      focus: _focusFor(book, chapter),
      markFocus: _marksFocus,
      focusRequest: controller.focusRequest,
      selected:
          picking != null && picking.book == book && picking.chapter == chapter
          ? {...picking.verses}
          : const {},
      onVerseTap: (number) {
        if (picking != null) return pick(number);
        here();
        _verseActions(context, number);
      },
      // Only translations with Strong's numbers can look a word up.
      onWordTap: controller.hasStrongs
          ? (number, word) {
              if (picking != null) return pick(number);
              here();
              _verseActions(context, number, word: word);
            }
          : null,
      strongsDisplay: display,
      taggedWords: controller.customTranslation != null
          ? (verse) => _ownWords(VerseRef(book, chapter, verse))
          : tagged == null
          ? null
          : (verse) => tagged.forVerse(VerseRef(book, chapter, verse)),
      onStrongTap: (strong) {
        if (picking == null) _openStrong(context, strong);
      },
      onTaggedWordTap: (verse, word) {
        if (picking != null) return pick(verse);
        if (word.strongs.length == 1) {
          _openStrong(context, word.strongs.single);
          return;
        }
        here();
        _openWords(
          context,
          VerseRef(book, chapter, verseStart(verse)),
          word: word.text,
        );
      },
    );
  }

  /// Lets the reader choose how Strong's numbers show in the text.
  Future<void> _pickStrongsDisplay(BuildContext context) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => SafeArea(
          child: ListenableBuilder(
            listenable: settings,
            builder: (context, _) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final d in [
                    StrongsDisplay.numbers,
                    StrongsDisplay.words,
                    StrongsDisplay.off,
                  ])
                    ListTile(
                      key: ValueKey('strongs-display-${d.name}'),
                      title: Text(d.label),
                      subtitle: Text(d.description),
                      trailing: settings.strongsDisplay == d
                          ? const Icon(Icons.check)
                          : null,
                      selected: settings.strongsDisplay == d,
                      onTap: () {
                        settings.strongsDisplay = d;
                        Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      );

  /// How Strong's numbers show in the current translation.
  StrongsDisplay get _strongsDisplay =>
      controller.hasStrongs ? settings.strongsDisplay : StrongsDisplay.off;

  /// Opens a Strong's number's definition in the chosen dictionary.
  void _openStrong(BuildContext context, String strong) {
    final page = StrongDefinitionPage(
      strong: strong,
      settings: settings,
      loader: (dictionary, language) => dictionary == StrongsDictionary.brief
          ? (lexiconLoader ?? loadBriefLexicon)(language)
          : loadBundledStrongsDictionary(dictionary, language),
      onFindVerses: onFindVerses,
    );
    if (_openInPane(context, page)) return;
    unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
    );
  }

  /// Lets the reader pull past either end of [view], or swipe sideways,
  /// to change chapter.
  Widget _paged(Widget view, {bool pull = true}) => ChapterPager(
    swipe: settings.swipeChapters,
    pull: pull,
    onPrevious: controller.hasPrevious
        ? () => controller.previous(atEnd: true)
        : null,
    onSwipePrevious: controller.hasPrevious ? controller.previous : null,
    onNext: controller.hasNext ? controller.next : null,
    child: DoubleTapEmptySpace(
      // While verses are being picked, each tap picks or drops one.
      onDoubleTap: controller.selection == null ? fullScreen?.toggle : null,
      child: TiltScroller(
        tilt: tilt,
        child: VerseFinder(controller: controller, child: view),
      ),
    ),
  );
}

/// Choices in the reader's overflow menu.
/// Just the text of [page], without its bars: what one window shows.
class ReaderText extends StatelessWidget {
  const ReaderText(this.page, {super.key});

  final ReaderPage page;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      page.controller,
      page.settings,
      page.annotations,
      page.readAloud,
    ]),
    builder: (context, _) => page._body(context),
  );
}

enum _ReaderAction {
  readAloud,
  search,
  compare,
  strongs,
  original,
  study,
  askAi,
  textOptions,
  fullScreen,
  tilt,
  newWindow,
  workspaces,
  markRead,
}

/// Controls shown while a chapter is read aloud: what is being read,
/// pause or go on, speed, and stop.
class ReadAloudBar extends StatelessWidget {
  const ReadAloudBar({
    super.key,
    required this.readAloud,
    required this.settings,
  });

  final ReadAloud readAloud;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = readAloud.book;
    final verse = readAloud.verse;
    final where = book == null
        ? ''
        : '${book.name} ${readAloud.chapter}${verse == null ? '' : ':$verse'}';
    final playing = readAloud.state == ReadAloudState.playing;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  playing ? 'Reading $where' : 'Paused at $where',
                  key: const ValueKey('read-aloud-status'),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              PopupMenuButton<ReadAloudSpeed>(
                key: const ValueKey('read-aloud-speed'),
                tooltip: 'Reading speed',
                initialValue: settings.readAloudSpeed,
                onSelected: (speed) => settings.readAloudSpeed = speed,
                itemBuilder: (context) => [
                  for (final speed in ReadAloudSpeed.values)
                    CheckedPopupMenuItem(
                      value: speed,
                      checked: speed == settings.readAloudSpeed,
                      child: Text(speed.label),
                    ),
                ],
                icon: const Icon(Icons.speed),
              ),
              IconButton(
                key: const ValueKey('read-aloud-pause'),
                tooltip: playing ? 'Pause' : 'Go on reading',
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                onPressed: playing ? readAloud.pause : readAloud.resume,
              ),
              IconButton(
                key: const ValueKey('read-aloud-stop'),
                tooltip: 'Stop reading',
                icon: const Icon(Icons.stop),
                onPressed: readAloud.stop,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a laid-out chapter, with previous and next buttons at the end.
/// Highlights, bookmarks and notes from [marks] are drawn on their verses,
/// and tapping a verse calls [onVerseTap] with its number.
class ChapterView extends StatefulWidget {
  const ChapterView({
    super.key,
    required this.blocks,
    required this.footer,
    this.textSize = defaultTextSize,
    this.style = const ReadingStyle(),
    this.place,
    this.onNoteTap,
    this.marks = const {},
    this.selected = const {},
    this.focus,
    this.markFocus = true,
    this.focusRequest = 0,
    this.onClearFocus,
    this.onVerseTap,
    this.onWordTap,
    this.strongsDisplay = StrongsDisplay.off,
    this.taggedWords,
    this.onStrongTap,
    this.onTaggedWordTap,
    this.onPrevious,
    this.onNext,
    this.startAtEnd = false,
    this.embedded = false,
    this.heading,
  });

  /// Opens scrolled to the end of the chapter.
  final bool startAtEnd;

  /// Whether the chapter is one of many in a [ContinuousChapters] scroll:
  /// it then doesn't scroll by itself and has no previous and next
  /// buttons, only [heading] above it.
  final bool embedded;

  /// Shown above the text when [embedded], such as "Chapter 3".
  final Widget? heading;

  /// How Strong's numbers are shown; needs [taggedWords].
  final StrongsDisplay strongsDisplay;

  /// A verse's Strong's-tagged words, by verse number; null when the
  /// translation has none or they are not loaded yet.
  final List<TaggedWord> Function(int verse)? taggedWords;

  /// Called with a Strong's number (such as `H7225`) when one is tapped.
  final ValueChanged<String>? onStrongTap;

  /// Called when an underlined tagged word is tapped.
  final void Function(String verse, TaggedWord word)? onTaggedWordTap;

  final List<ChapterBlock> blocks;

  /// First and last verse to scroll to and mark, or null.
  final (int, int)? focus;

  /// Whether [focus] is marked, not only scrolled to.
  final bool markFocus;

  /// Changes each time the reader is asked to show [focus] again.
  final int focusRequest;

  /// Removes the mark on [focus]; called when the reader taps space that
  /// holds no verse. Null leaves the mark alone.
  final VoidCallback? onClearFocus;

  /// Small text under the chapter, such as the translation's name.
  final String footer;

  /// Size of the Bible text in logical pixels.
  final double textSize;

  /// Spacing, typeface and what is shown.
  final ReadingStyle style;

  /// The chapter's book and number, so its verses can be found on screen.
  final (BibleBook, int)? place;

  /// Called with the verse number when a footnote or cross-reference mark is
  /// tapped.
  final void Function(String verse, VerseNote note)? onNoteTap;

  /// Marks on this chapter's verses, by verse number.
  final Map<int, VerseMark> marks;

  /// Verses being picked, shown marked.
  final Set<int> selected;

  /// Called with the verse number (such as `16`) when a verse is tapped.
  final ValueChanged<String>? onVerseTap;

  /// Called with the verse number and the word when a word is tapped; when
  /// set, each word gets its own tap instead of the whole verse.
  final void Function(String verse, String word)? onWordTap;

  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  State<ChapterView> createState() => _ChapterViewState();
}

class _ChapterViewState extends State<ChapterView> with _ScrollToFocus {
  final Map<String, TapGestureRecognizer> _taps = {};
  final Map<int, TapGestureRecognizer> _wordTaps = {};

  @override
  void initState() {
    super.initState();
    if (widget.startAtEnd) {
      scrollToEndAfterLayout();
    } else {
      scrollToFocusAfterLayout(alignment: widget.markFocus ? 0.1 : 0);
    }
  }

  @override
  void didUpdateWidget(ChapterView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusRequest != oldWidget.focusRequest ||
        widget.focus != oldWidget.focus) {
      scrollToFocusAfterLayout(alignment: widget.markFocus ? 0.1 : 0);
    }
  }

  TapGestureRecognizer? _tapFor(String? verse) {
    if (verse == null || widget.onVerseTap == null) return null;
    return _taps[verse] ??= TapGestureRecognizer()
      ..onTap = () => widget.onVerseTap?.call(verse);
  }

  @override
  void dispose() {
    for (final r in [..._taps.values, ..._wordTaps.values]) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = widget.style;
    final body = style.apply(
      theme.textTheme.bodyLarge!.copyWith(fontSize: widget.textSize),
    );
    final numberStyle = body.copyWith(
      fontSize: (widget.textSize * 2 / 3).roundToDouble(),
      fontWeight: FontWeight.bold,
      color: theme.colorScheme.primary,
    );
    final blocks = widget.blocks;

    VerseMark? markOf(String? verse) =>
        verse == null ? null : widget.marks[verseStart(verse)];

    final focus = widget.focus;
    bool inFocus(String? verse) =>
        verse != null && focus != null && overlapsFocus(verse, focus);
    // The first verse number in the focus gets the anchor to scroll to.
    var anchored = false;
    final focusColor = theme.colorScheme.secondaryContainer;
    // Word taps are numbered through the chapter so each keeps its recognizer.
    var wordIndex = 0;

    bool isSelected(String? verse) =>
        verse != null && widget.selected.contains(verseStart(verse));
    final selectedStyle = TextStyle(
      backgroundColor: theme.colorScheme.primaryContainer,
      color: theme.colorScheme.onPrimaryContainer,
    );

    TextStyle? textStyle(String? verse) => switch (markOf(verse)?.highlight) {
      _ when isSelected(verse) => selectedStyle,
      final c? => TextStyle(backgroundColor: c.backgroundFor(theme.brightness)),
      null when widget.markFocus && inFocus(verse) => TextStyle(
        backgroundColor: focusColor,
      ),
      null => null,
    };

    // How far each verse's tagged words have been placed, for verses split
    // over several lines.
    final tagCursor = <String, int>{};
    final strongStyle = body.copyWith(
      fontSize: (widget.textSize * 0.72).roundToDouble(),
      color: theme.colorScheme.tertiary,
    );

    /// Superscript mark of a footnote or cross reference.
    InlineSpan noteMark(VerseNote note, String verse) {
      final dark = theme.brightness == Brightness.dark;
      return WidgetSpan(
        alignment: PlaceholderAlignment.top,
        child: Semantics(
          button: true,
          label: note.isCrossReference ? 'cross references' : 'footnote',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onNoteTap?.call(verse, note),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(3, 0, 3, 4),
              child: Text(
                note.label,
                style: TextStyle(
                  fontSize: widget.textSize * 0.66,
                  height: 1.2,
                  color: switch ((note.isCrossReference, dark)) {
                    (true, true) => const Color(0xFFFFB74D),
                    (true, false) => const Color(0xFF9A5B00),
                    (false, true) => const Color(0xFFCE93D8),
                    (false, false) => const Color(0xFF7B1FA2),
                  },
                ),
              ),
            ),
          ),
        ),
      );
    }

    InlineSpan plainSpan(String text, String? verse) {
      final onWordTap = widget.onWordTap;
      if (onWordTap == null || verse == null) {
        return TextSpan(
          text: text,
          recognizer: _tapFor(verse),
          style: textStyle(verse),
        );
      }
      return TextSpan(
        style: textStyle(verse),
        children: [
          for (final part in wordsWithSpaces(text))
            TextSpan(
              text: part,
              recognizer: (_wordTaps[wordIndex++] ??= TapGestureRecognizer())
                ..onTap = () => onWordTap(verse, part.trim()),
            ),
        ],
      );
    }

    TapGestureRecognizer tap(VoidCallback onTap) =>
        (_wordTaps[wordIndex++] ??= TapGestureRecognizer())..onTap = onTap;

    /// The spans of one piece of text: its words, the Strong's numbers that
    /// go with them and the marks of its notes.
    List<InlineSpan> textSpans(TextPiece piece) {
      final TextPiece(:text, :verse, :notes) = piece;
      if (verse == null) return [plainSpan(text, verse)];
      var nextNote = 0;
      // Splits [part], which starts at [from] in the piece, around its notes.
      List<InlineSpan> marked(
        String part,
        int from,
        InlineSpan Function(String text) span,
      ) {
        final out = <InlineSpan>[];
        var done = 0;
        for (; nextNote < notes.length; nextNote++) {
          final (at, note) = notes[nextNote];
          if (at >= from + part.length) break;
          if (at - from > done) {
            out.add(span(part.substring(done, at - from)));
            done = at - from;
          }
          out.add(noteMark(note, verse));
        }
        if (done < part.length) out.add(span(part.substring(done)));
        return out;
      }

      final display = widget.strongsDisplay;
      final words = display == StrongsDisplay.off
          ? const <TaggedWord>[]
          : widget.taggedWords?.call(verseStart(verse)) ?? const [];
      final (runs, next) = words.isEmpty
          ? ([StrongsRun(text)], 0)
          : alignTaggedWords(text, words, tagCursor[verse] ?? 0);
      tagCursor[verse] = next;
      final spans = <InlineSpan>[];
      var at = 0;
      for (final run in runs) {
        final word = run.word;
        if (word != null && display == StrongsDisplay.words) {
          spans.addAll(
            marked(
              run.text,
              at,
              (text) => TextSpan(
                text: text,
                style: TextStyle(
                  decoration: TextDecoration.underline,
                  decorationStyle: TextDecorationStyle.dotted,
                  decorationColor: theme.colorScheme.onSurfaceVariant,
                ),
                recognizer: tap(
                  () => widget.onTaggedWordTap?.call(verse, word),
                ),
              ),
            ),
          );
        } else {
          spans.addAll(marked(run.text, at, (text) => plainSpan(text, verse)));
          if (word != null) {
            for (final (n, strong) in word.strongs.indexed) {
              spans.add(
                TextSpan(
                  text: '${n == 0 ? ' ' : ','}${shortStrong(strong)}',
                  style: strongStyle,
                  semanticsLabel: "Strong's $strong",
                  recognizer: tap(() => widget.onStrongTap?.call(strong)),
                ),
              );
            }
          }
        }
        at += run.text.length;
      }
      for (; nextNote < notes.length; nextNote++) {
        spans.add(noteMark(notes[nextNote].$2, verse));
      }
      return spans;
    }

    InlineSpan verseSpan(TextPiece piece) {
      final spans = textSpans(piece);
      final verse = piece.verse;
      final marked = verse == null || spans.length < 2
          ? spans
          : [TextSpan(style: textStyle(verse), children: spans)];
      final place = widget.place;
      return verse == null || place == null
          ? TextSpan(children: marked)
          : VerseSpan(
              VerseRef(place.$1, place.$2, verseStart(verse)),
              children: marked,
            );
    }

    InlineSpan numberSpan(String number) {
      final mark = markOf(number);
      final icons = [
        if (mark?.bookmarked ?? false) (Icons.bookmark, 'bookmarked'),
        if (mark?.hasNote ?? false) (Icons.sticky_note_2_outlined, 'note'),
      ];
      final anchor = !anchored && inFocus(number);
      if (anchor) anchored = true;
      return TextSpan(
        recognizer: _tapFor(number),
        children: [
          if (anchor) WidgetSpan(child: SizedBox.shrink(key: focusAnchor)),
          for (final (icon, label) in icons)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Icon(
                  icon,
                  size: numberStyle.fontSize,
                  color: theme.colorScheme.primary,
                  semanticLabel: label,
                ),
              ),
            ),
          if (style.verseNumbers)
            TextSpan(
              text: '$number ',
              style: isSelected(number)
                  ? numberStyle.merge(selectedStyle)
                  : widget.markFocus && inFocus(number)
                  ? numberStyle.copyWith(backgroundColor: focusColor)
                  : numberStyle,
              semanticsLabel: 'verse $number ',
            ),
        ],
      );
    }

    Widget blockWidget(ChapterBlock block) => switch (block) {
      final HeadingBlock h => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(
          h.text,
          style: h.isPsalmTitle
              ? body.copyWith(fontStyle: FontStyle.italic)
              : theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
        ),
      ),
      final ParagraphBlock p => Padding(
        padding: EdgeInsets.only(bottom: style.versePerLine ? 6 : 10),
        child: Text.rich(
          textAlign: style.justify ? TextAlign.justify : null,
          TextSpan(
            style: body,
            children: [
              for (final piece in p.pieces)
                switch (piece) {
                  VerseNumberPiece(:final number) => numberSpan(number),
                  final TextPiece text => verseSpan(text),
                },
            ],
          ),
        ),
      ),
    };

    final children = [
      if (widget.embedded) ?widget.heading,
      for (final block in blocks)
        if (style.headings || block is! HeadingBlock || block.isPsalmTitle)
          blockWidget(block),
      if (!widget.embedded)
        ChapterEnd(
          footer: widget.footer,
          onPrevious: widget.onPrevious,
          onNext: widget.onNext,
        ),
    ];
    for (final k in _wordTaps.keys.where((k) => k >= wordIndex).toList()) {
      _wordTaps.remove(k)?.dispose();
    }
    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }

    // A chapter is short enough (Psalm 119 is the longest) to build all at
    // once, which lets the reader scroll straight to any verse.
    return ClearMarkOnEmptyTap(
      onClear: widget.onClearFocus,
      child: SingleChildScrollView(
        key: const ValueKey('chapter-scroll'),
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          style.margin.size,
          12,
          style.margin.size,
          24,
        ),
        child: MaxWidth(
          maxWidth: readingWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// Two translations of a chapter side by side, verse by verse, with
/// previous and next buttons at the end.
class CompareView extends StatefulWidget {
  const CompareView({
    super.key,
    required this.leftTitle,
    required this.rightTitle,
    required this.rows,
    required this.footer,
    this.place,
    this.textSize = defaultTextSize,
    this.style = const ReadingStyle(),
    this.focus,
    this.markFocus = true,
    this.focusRequest = 0,
    this.onClearFocus,
    this.onPrevious,
    this.onNext,
    this.startAtEnd = false,
  });

  /// Opens scrolled to the end of the chapter.
  final bool startAtEnd;

  /// Called when a marked row is tapped, to remove the mark; marked rows
  /// can't be tapped when null.
  final VoidCallback? onClearFocus;

  /// Short names of the two translations, shown above each column.
  final String leftTitle;
  final String rightTitle;

  final List<CompareRow> rows;

  /// Small text under the chapter, such as the translations' names.
  final String footer;

  /// The chapter's book and number, so its verses can be found on screen.
  final (BibleBook, int)? place;

  /// Spacing and typeface.
  final ReadingStyle style;

  /// Size of the Bible text in logical pixels.
  final double textSize;

  /// First and last verse to scroll to and mark, or null.
  final (int, int)? focus;

  /// Whether [focus] is marked, not only scrolled to.
  final bool markFocus;

  /// Changes each time the reader is asked to show [focus] again.
  final int focusRequest;

  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  State<CompareView> createState() => _CompareViewState();
}

class _CompareViewState extends State<CompareView> with _ScrollToFocus {
  @override
  void initState() {
    super.initState();
    if (widget.startAtEnd) {
      scrollToEndAfterLayout();
    } else {
      scrollToFocusAfterLayout(alignment: widget.markFocus ? 0.1 : 0);
    }
  }

  @override
  void didUpdateWidget(CompareView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusRequest != oldWidget.focusRequest ||
        widget.focus != oldWidget.focus) {
      scrollToFocusAfterLayout(alignment: widget.markFocus ? 0.1 : 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final CompareView(
      :leftTitle,
      :rightTitle,
      :rows,
      :footer,
      :place,
      :textSize,
      :style,
      :focus,
      :onClearFocus,
      :onPrevious,
      :onNext,
    ) = widget;
    final theme = Theme.of(context);
    final body = style.apply(
      theme.textTheme.bodyLarge!.copyWith(fontSize: textSize),
    );
    final numberStyle = body.copyWith(
      fontSize: (textSize * 2 / 3).roundToDouble(),
      fontWeight: FontWeight.bold,
      color: theme.colorScheme.primary,
    );
    final titleStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.bold,
      color: theme.colorScheme.primary,
    );

    Widget side(List<Verse> verses, CompareRow row) {
      if (verses.isEmpty) {
        return Text(
          '—',
          style: body.copyWith(color: theme.colorScheme.onSurfaceVariant),
          semanticsLabel: 'not in this translation',
        );
      }
      final showNumbers = verses.length > 1 || verses.first.number != row.label;
      return Text.rich(
        TextSpan(
          style: body,
          children: [
            for (final v in verses) ...[
              if (showNumbers)
                TextSpan(
                  text: '${v.number} ',
                  style: numberStyle,
                  semanticsLabel: 'verse ${v.number} ',
                ),
              if (place case (final book, final chapter))
                VerseSpan(
                  VerseRef(book, chapter, v.first),
                  children: [TextSpan(text: '${plainVerseText(v.text)} ')],
                )
              else
                TextSpan(text: '${plainVerseText(v.text)} '),
            ],
          ],
        ),
      );
    }

    var anchored = false;

    Widget rowWidget(CompareRow row) {
      final focused = focus != null && overlapsFocus(row.label, focus);
      final anchor = focused && !anchored;
      if (anchor) anchored = true;
      final box = DecoratedBox(
        key: anchor ? focusAnchor : null,
        decoration: BoxDecoration(
          color: focused && widget.markFocus
              ? theme.colorScheme.secondaryContainer
              : null,
          border: Border(
            top: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  row.label,
                  style: numberStyle,
                  semanticsLabel: 'verse ${row.label}',
                ),
              ),
              Expanded(child: side(row.left, row)),
              const SizedBox(width: 12),
              Expanded(child: side(row.right, row)),
            ],
          ),
        ),
      );
      if (!focused || onClearFocus == null) return box;
      // Tapping a marked row removes the mark, as "No highlight" does in
      // the one-translation view.
      return Semantics(
        onTapHint: 'remove the mark',
        child: GestureDetector(
          key: ValueKey('compare-marked-${row.label}'),
          behavior: HitTestBehavior.opaque,
          onTap: onClearFocus,
          child: box,
        ),
      );
    }

    return ClearMarkOnEmptyTap(
      onClear: onClearFocus,
      child: SingleChildScrollView(
        key: const ValueKey('compare-scroll'),
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        child: MaxWidth(
          maxWidth: compareWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const SizedBox(width: 32),
                    Expanded(child: Text(leftTitle, style: titleStyle)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(rightTitle, style: titleStyle)),
                  ],
                ),
              ),
              for (final row in rows) rowWidget(row),
              ChapterEnd(
                footer: footer,
                onPrevious: onPrevious,
                onNext: onNext,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Removes the mark on the verse the reader jumped to when they tap space
/// that holds no verse: the margins, the gaps between paragraphs or the
/// space under the chapter. Taps on a verse, a word or a button still go to
/// that verse, word or button, because the gesture nearest the tap wins.
///
/// The detector is always in the tree, with [onClear] null when there is no
/// mark, so clearing the mark never rebuilds the scroll view under it and
/// the chapter stays where it was scrolled. Screen readers use the verse's
/// "No highlight" action instead, so the detector adds no semantics.
class ClearMarkOnEmptyTap extends StatelessWidget {
  const ClearMarkOnEmptyTap({
    super.key,
    required this.onClear,
    required this.child,
  });

  final VoidCallback? onClear;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: const ValueKey('clear-mark-on-empty-tap'),
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: onClear,
    child: child,
  );
}

/// Whether the verse label [number] (such as `16` or `1-2`) covers any
/// verse from the first to the last verse of [focus].
bool overlapsFocus(String number, (int, int) focus) {
  final (first, last) = verseRange(number);
  return first > 0 && first <= focus.$2 && last >= focus.$1;
}

/// Scrolls a chapter so the widget with [focusAnchor] is near the top.
mixin _ScrollToFocus<T extends StatefulWidget> on State<T> {
  /// Put on the first verse of the focus.
  final GlobalKey focusAnchor = GlobalKey(debugLabel: 'focus verse');

  /// Scrolls the chapter.
  final ScrollController scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  /// After the next frame is laid out, jumps to the end of the chapter.
  void scrollToEndAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  /// After the next frame is laid out, scrolls to [focusAnchor] if it was
  /// built.
  void scrollToFocusAfterLayout({required double alignment}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = focusAnchor.currentContext;
      if (!mounted || target == null || !target.mounted) return;
      unawaited(Scrollable.ensureVisible(target, alignment: alignment));
    });
  }
}

/// The end of a chapter: a footer line and previous and next buttons.
class ChapterEnd extends StatelessWidget {
  const ChapterEnd({
    super.key,
    required this.footer,
    this.onPrevious,
    this.onNext,
  });

  final String footer;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          Text(
            footer,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          NoDoubleTap(
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: onPrevious,
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Previous'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onNext,
                    icon: const Icon(Icons.chevron_right),
                    iconAlignment: IconAlignment.end,
                    label: const Text('Next'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Splits [text] into words, each with the spaces after it; leading spaces
/// stay with the first word. Joined back together they give [text].
List<String> wordsWithSpaces(String text) {
  final parts = RegExp(r'\s*\S+\s*').allMatches(text).map((m) => m[0]!);
  final list = parts.toList();
  return list.isEmpty ? [text] : list;
}
